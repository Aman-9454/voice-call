import { test, before, after } from 'node:test';
import assert from 'node:assert/strict';
import { createServer } from 'node:http';
import { once } from 'node:events';
import { setTimeout as delay } from 'node:timers/promises';
import mongoose from 'mongoose';
import request from 'supertest';
import { MongoMemoryServer } from 'mongodb-memory-server';
import { createApp } from '../src/app.js';
import { createHub } from '../src/realtime/hub.js';
import { createAssistant } from '../src/assistant/index.js';
import { buildInstructions } from '../src/assistant/prompt.js';
import { openGemini } from '../src/assistant/gemini.js';
import { User } from '../src/models/User.js';
import { Call } from '../src/models/Call.js';

const env = {
  JWT_SECRET: 'test-secret-'.repeat(4),
  LIVEKIT_URL: 'ws://localhost:7880',
  LIVEKIT_API_KEY: 'devkey',
  LIVEKIT_API_SECRET: 'x'.repeat(32),
};
let mongo;
let api;
const users = {};
const started = new Map();
const stopped = [];
const hub = createHub();
const notes = new Map();
const closedRooms = [];
hub.assistant = {
  start: (call, settings, { onDone, onNotes }) => {
    started.set(call.id, onDone);
    notes.set(call.id, onNotes);
  },
  stop: (id) => stopped.push(id),
};
hub.closeRoom = (name) => closedRooms.push(name);

const as = (name) => ({ Authorization: `Bearer ${users[name].token}` });
const ring = async (from = 'a') =>
  (await api.post('/api/calls').set(as(from)).send({ email: 'b@example.com' }).expect(201)).body.call.id;
const act = async (who, id, action) =>
  (await api.post(`/api/calls/${id}/${action}`).set(as(who)).expect(200)).body.call.status;
const statusOf = async (id) => (await Call.findById(id)).status;

before(async () => {
  mongo = await MongoMemoryServer.create();
  await mongoose.connect(mongo.getUri('test'));
  await User.init();
  api = request(createApp(env, hub));
  for (const name of ['a', 'b', 'c']) {
    const res = await api
      .post('/api/auth/register')
      .send({ name, email: `${name}@example.com`, password: 'password123' })
      .expect(201);
    users[name] = res.body;
  }
});

after(async () => {
  await mongoose.disconnect();
  await mongo.stop();
});

test('declining or ringing out hands the call to the assistant', async () => {
  const declined = await ring();
  assert.equal(await act('b', declined, 'decline'), 'assistant');
  assert.ok(started.has(declined));

  const timedOut = await ring();
  await Call.updateOne({ _id: timedOut }, { ringUntil: new Date(Date.now() - 1000) });
  const seen = await api.get(`/api/calls/${timedOut}`).set(as('a')).expect(200);
  assert.equal(seen.body.call.status, 'assistant');
  assert.ok(started.has(timedOut));
  await api.post(`/api/calls/${timedOut}/answer`).set(as('b')).expect(409);
});

test('only the caller can end an assistant call, and ending it stops the assistant', async () => {
  const id = await ring();
  await act('b', id, 'decline');
  assert.equal(await act('b', id, 'end'), 'assistant');
  assert.ok(!stopped.includes(id));
  assert.equal(await act('a', id, 'end'), 'completed');
  assert.ok(stopped.includes(id));
  assert.ok(closedRooms.includes((await Call.findById(id)).roomName));
});

test('the notes of an assistant call go to the callee only', async () => {
  const id = await ring();
  await act('b', id, 'decline');
  await notes.get(id)({
    summary: 'Asha wants a call back.',
    urgency: 'high',
    actionItems: ['Call Asha'],
    transcript: [{ speaker: 'caller', text: 'Please call me.' }],
  });

  const mine = await api.get('/api/notes').set(as('b')).expect(200);
  const [note] = mine.body.notes;
  assert.equal(note.callerName, 'a');
  assert.equal(note.urgency, 'high');
  assert.deepEqual(note.transcript, [{ speaker: 'caller', text: 'Please call me.' }]);
  assert.deepEqual((await api.get('/api/notes').set(as('a')).expect(200)).body.notes, []);
  await api.get('/api/notes').expect(401);
});

test('the assistant ending the call completes it, or misses it if it never spoke', async () => {
  for (const [failed, expected] of [[false, 'completed'], [true, 'missed']]) {
    const id = await ring();
    await act('b', id, 'decline');
    await started.get(id)({ failed });
    assert.equal(await statusOf(id), expected);
  }
});

test('a caller who cancels, or an assistant switched off, means a missed call', async () => {
  const cancelled = await ring();
  assert.equal(await act('a', cancelled, 'end'), 'missed');

  await api.patch('/api/settings').set(as('b')).send({ enabled: false }).expect(200);
  const declined = await ring('c');
  assert.equal(await act('b', declined, 'decline'), 'missed');
  assert.ok(!started.has(cancelled) && !started.has(declined));
});

const call = { id: 'x', roomName: 'r', caller: { id: 'a', name: 'Asha' }, callee: { id: 'b', name: 'Ravi' } };

function fakes() {
  const log = [];
  const room = {
    callerListening: async () => {},
    play: () => log.push('play'),
    stopPlaying: () => log.push('interrupted'),
    drain: async () => {},
    close: async () => log.push('room closed'),
  };
  const handlers = {};
  return {
    log,
    handlers,
    joinRoom: async (e, c, events) => (Object.assign(handlers, events), room),
    openModel: async (e, events) => {
      Object.assign(handlers, events);
      return {
        sendAudio: () => log.push('heard'),
        say: () => log.push('greet'),
        close: () => log.push('model closed'),
      };
    },
  };
}

test('a session greets, passes audio both ways and ends when the caller leaves', async () => {
  const { log, handlers, ...parts } = fakes();
  const done = [];
  const written = [];
  createAssistant(env, { ...parts, writeSummary: async () => ({ summary: 'short' }) }).start(call, null, {
    onDone: (result) => done.push(result),
    onNotes: (result) => written.push(result),
  });
  await delay(10);
  handlers.onAudio(Buffer.alloc(4));
  handlers.onCallerAudio(Buffer.alloc(4));
  handlers.onTranscript('caller', 'Please call ');
  handlers.onTranscript('caller', 'me.');
  handlers.onInterrupted();
  handlers.onCallerLeft();
  handlers.onClose('closed by us');
  assert.deepEqual(log, ['greet', 'play', 'heard', 'interrupted', 'model closed', 'room closed']);
  assert.deepEqual(done, [{ failed: false }]);
  await delay(10);
  assert.deepEqual(written, [{ summary: 'short', transcript: [{ speaker: 'caller', text: 'Please call me.' }] }]);
});

test('a session hangs up after goodbye, unless the caller interrupts', async () => {
  const { log, handlers, ...parts } = fakes();
  const done = [];
  const written = [];
  createAssistant(env, { ...parts, goodbyeMs: 20 }).start(call, null, {
    onDone: (result) => done.push(result),
    onNotes: (result) => written.push(result),
  });
  await delay(10);
  handlers.onAudio(Buffer.alloc(4));
  handlers.onHangUp();
  handlers.onInterrupted();
  await delay(60);
  assert.equal(done.length, 0);

  handlers.onHangUp();
  await delay(60);
  assert.deepEqual(done, [{ failed: false }]);
  assert.ok(log.includes('room closed'));
  assert.equal(written[0].summary, 'Asha did not leave a message.');
});

test('a session reports failure, obeys the time limit and can be stopped', async () => {
  const done = [];
  const broken = { ...fakes(), openModel: async () => Promise.reject(new Error('bad key')) };
  const handlers = { onDone: (result) => done.push(result), onNotes: () => assert.fail('nothing to note') };
  createAssistant(env, broken).start(call, null, handlers);
  await delay(10);
  assert.deepEqual(done, [{ failed: true }]);
  assert.deepEqual(broken.log, ['room closed']);

  const slow = fakes();
  createAssistant(env, { ...slow, maxMs: 20 }).start(call, null, handlers);
  await delay(60);
  assert.equal(done.length, 2);

  const stoppedEarly = fakes();
  const assistant = createAssistant(env, stoppedEarly);
  assistant.start(call, null, { ...handlers, onDone: () => assert.fail('stop() must not report back') });
  assistant.stop(call.id);
  await delay(10);
  assert.deepEqual(stoppedEarly.log, ['room closed']);
});

test('the instructions carry the callee settings and say it is an AI', () => {
  const text = buildInstructions(
    { assistantName: 'Riya', languages: ['en-IN'], tone: 'formal', status: 'In a meeting', instructions: 'Ask for a number.' },
    call,
  );
  for (const part of ['You are Riya', 'Ravi', 'Asha', 'AI assistant', 'In a meeting', 'Ask for a number.', 'English', 'formal']) {
    assert.ok(text.includes(part), part);
  }
  assert.ok(!text.includes('Hindi'));
});

test('a refused Gemini connection is an error, not a crash', async () => {
  const server = createServer().listen(0);
  server.on('upgrade', (req, socket) => socket.end('HTTP/1.1 404 Not Found\r\n\r\n'));
  await once(server, 'listening');
  const reasons = [];
  await assert.rejects(
    openGemini(
      { GOOGLE_API_KEY: 'test', GEMINI_MODEL: 'm' },
      { instructions: '', onClose: (r) => reasons.push(r), baseUrl: `http://127.0.0.1:${server.address().port}` },
    ),
    /Gemini closed the connection/,
  );
  assert.ok(reasons.length > 0);
  server.close();
});
