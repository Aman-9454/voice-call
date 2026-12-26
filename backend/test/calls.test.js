import { test, before, after } from 'node:test';
import assert from 'node:assert/strict';
import mongoose from 'mongoose';
import request from 'supertest';
import { MongoMemoryServer } from 'mongodb-memory-server';
import { createApp } from '../src/app.js';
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

const as = (name) => ({ Authorization: `Bearer ${users[name].token}` });
const start = (from, to) => api.post('/api/calls').set(as(from)).send({ email: `${to}@example.com` });
const act = (who, id, action) => api.post(`/api/calls/${id}/${action}`).set(as(who));
const claims = (jwt) => JSON.parse(Buffer.from(jwt.split('.')[1], 'base64url'));

before(async () => {
  mongo = await MongoMemoryServer.create();
  await mongoose.connect(mongo.getUri('test'));
  await User.init();
  api = request(createApp(env));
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

test('A calls B, B answers, both get a token for the same room, then it ends', async () => {
  const started = await start('a', 'b').expect(201);
  const { id } = started.body.call;
  const incoming = await api.get('/api/calls/incoming').set(as('b')).expect(200);
  assert.equal(incoming.body.call.id, id);
  assert.equal(incoming.body.call.caller.name, 'a');

  const answered = await act('b', id, 'answer').expect(200);
  const [fromA, fromB] = [started, answered].map((r) => claims(r.body.livekit.token));
  assert.equal(fromA.video.room, fromB.video.room);
  assert.equal(fromB.sub, users.b.user.id);

  await act('b', id, 'answer').expect(409);
  const ended = await act('a', id, 'end').expect(200);
  assert.equal(ended.body.call.status, 'completed');
});

test('declining, cancelling and ringing out all end as missed', async () => {
  const declined = (await start('a', 'b').expect(201)).body.call.id;
  assert.equal((await act('b', declined, 'decline').expect(200)).body.call.status, 'missed');

  const cancelled = (await start('a', 'b').expect(201)).body.call.id;
  assert.equal((await act('a', cancelled, 'end').expect(200)).body.call.status, 'missed');
  await act('b', cancelled, 'answer').expect(409);

  const stale = (await start('a', 'b').expect(201)).body.call.id;
  await Call.updateOne({ _id: stale }, { ringUntil: new Date(Date.now() - 1000) });
  await act('b', stale, 'answer').expect(409);
  const incoming = await api.get('/api/calls/incoming').set(as('b')).expect(200);
  assert.equal(incoming.body.call, null);
  const seen = await api.get(`/api/calls/${stale}`).set(as('a')).expect(200);
  assert.equal(seen.body.call.status, 'missed');
});

test('outsiders cannot touch a call, and the caller cannot answer it', async () => {
  const { id } = (await start('a', 'b').expect(201)).body.call;
  await api.get(`/api/calls/${id}`).set(as('c')).expect(404);
  await act('c', id, 'answer').expect(404);
  await act('c', id, 'end').expect(404);
  await act('a', id, 'answer').expect(403);
  await api.get('/api/calls/not-an-id').set(as('a')).expect(404);
});

test('bad targets are rejected, and calls are off without LiveKit', async () => {
  await start('a', 'nobody').expect(404);
  await start('a', 'a').expect(400);
  const bare = request(createApp({ JWT_SECRET: env.JWT_SECRET }));
  await bare.get('/api/calls/incoming').set(as('a')).expect(503);
});

test('both sides hanging up at once are each told the call is completed', async () => {
  const { id } = (await start('c', 'b').expect(201)).body.call;
  await act('b', id, 'answer').expect(200);
  const both = await Promise.all([act('c', id, 'end').expect(200), act('b', id, 'end').expect(200)]);
  assert.deepEqual(both.map((r) => r.body.call.status), ['completed', 'completed']);
});
