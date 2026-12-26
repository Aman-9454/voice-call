import { test, before, after } from 'node:test';
import assert from 'node:assert/strict';
import http from 'node:http';
import mongoose from 'mongoose';
import request from 'supertest';
import WebSocket from 'ws';
import { MongoMemoryServer } from 'mongodb-memory-server';
import { createApp } from '../src/app.js';
import { createHub } from '../src/realtime/hub.js';
import { attachSocket } from '../src/realtime/socket.js';
import { AssistantSettings } from '../src/models/AssistantSettings.js';
import { User } from '../src/models/User.js';

const env = {
  JWT_SECRET: 'test-secret-'.repeat(4),
  LIVEKIT_URL: 'ws://localhost:7880',
  LIVEKIT_API_KEY: 'devkey',
  LIVEKIT_API_SECRET: 'x'.repeat(32),
};
let mongo;
let server;
let api;
const users = {};
const sockets = [];

const as = (name) => ({ Authorization: `Bearer ${users[name].token}` });
const start = async (from, to) =>
  (await api.post('/api/calls').set(as(from)).send({ email: `${to}@example.com` }).expect(201)).body.call.id;
const act = (who, id, action) => api.post(`/api/calls/${id}/${action}`).set(as(who)).expect(200);

// A device listening for events. `next()` waits for the next one.
async function listen(name) {
  const socket = new WebSocket(`ws://localhost:${server.address().port}/ws`, { headers: as(name) });
  sockets.push(socket);
  const queue = [];
  const waiting = [];
  socket.on('message', (data) => {
    const message = JSON.parse(data);
    if (waiting.length) waiting.shift()(message);
    else queue.push(message);
  });
  await new Promise((resolve, reject) => socket.once('open', resolve).once('error', reject));
  const next = (ms = 4000) =>
    new Promise((resolve, reject) => {
      if (queue.length) return resolve(queue.shift());
      const timer = setTimeout(() => reject(new Error(`no event for ${name}`)), ms);
      waiting.push((m) => {
        clearTimeout(timer);
        resolve(m);
      });
    });
  return { socket, next, queue };
}

const status = async (device) => (await device.next()).call.status;

before(async () => {
  mongo = await MongoMemoryServer.create();
  await mongoose.connect(mongo.getUri('test'));
  await User.init();
  const hub = createHub();
  server = http.createServer(createApp(env, hub));
  attachSocket(server, env, hub);
  await new Promise((resolve) => server.listen(0, resolve));
  api = request(server);
  for (const name of ['a', 'b', 'c']) {
    const res = await api
      .post('/api/auth/register')
      .send({ name, email: `${name}@example.com`, password: 'password123' })
      .expect(201);
    users[name] = res.body;
  }
});

after(async () => {
  for (const socket of sockets) socket.terminate();
  await new Promise((resolve) => server.close(resolve));
  await mongoose.disconnect();
  await mongo.stop();
});

test('both sides hear each change, and outsiders hear nothing', async () => {
  const [a, b, c] = [await listen('a'), await listen('b'), await listen('c')];
  const id = await start('a', 'b');
  const ringing = await b.next();
  assert.equal(ringing.type, 'call');
  assert.equal(ringing.call.id, id);
  assert.equal(ringing.call.caller.name, 'a');

  await act('b', id, 'answer');
  assert.equal(await status(a), 'answered');
  assert.equal(await status(b), 'answered');
  await act('a', id, 'end');
  assert.equal(await status(a), 'completed');
  assert.equal(await status(b), 'completed');
  assert.equal(c.queue.length, 0);
});

test('cancel and decline reach the other side', async () => {
  const [a, b] = [await listen('a'), await listen('b')];
  const cancelled = await start('a', 'b');
  assert.equal(await status(b), 'ringing');
  await act('a', cancelled, 'end');
  assert.equal(await status(b), 'missed');
  assert.equal(await status(a), 'missed');

  const declined = await start('a', 'b');
  assert.equal(await status(b), 'ringing');
  await act('b', declined, 'decline');
  assert.equal(await status(a), 'missed');
});

test('a device connecting mid-ring is told, and nobody answering ends the call', async () => {
  await AssistantSettings.updateOne({ user: users.b.user.id }, { answerAfterSeconds: 1 });
  const a = await listen('a');
  const id = await start('a', 'b');
  const b = await listen('b');
  assert.equal((await b.next()).call.id, id);
  assert.equal(await status(a), 'missed');
  assert.equal(await status(b), 'missed');
});

test('a connection without a valid login is refused', async () => {
  const url = `ws://localhost:${server.address().port}`;
  const refused = (path, headers) =>
    new Promise((resolve, reject) => {
      const socket = new WebSocket(url + path, { headers });
      socket.on('open', () => reject(new Error('connected')));
      socket.on('error', (err) => resolve(err.message));
    });
  assert.match(await refused('/ws', {}), /401/);
  assert.match(await refused('/ws', { Authorization: 'Bearer nonsense' }), /401/);
  assert.match(await refused('/other', as('a')), /401/);
});
