import { test, before, after } from 'node:test';
import assert from 'node:assert/strict';
import mongoose from 'mongoose';
import request from 'supertest';
import { MongoMemoryServer } from 'mongodb-memory-server';
import { createApp } from '../src/app.js';
import { User } from '../src/models/User.js';

let mongo;
let api;
const account = { name: 'User B', email: 'b@example.com', password: 'correct-horse' };

before(async () => {
  mongo = await MongoMemoryServer.create();
  await mongoose.connect(mongo.getUri('test'));
  await User.init();
  api = request(createApp({ JWT_SECRET: 'test-secret-'.repeat(4) }));
});

after(async () => {
  await mongoose.disconnect();
  await mongo.stop();
});

const register = (body) => api.post('/api/auth/register').send(body);
const bearer = (token) => ({ Authorization: `Bearer ${token}` });

test('register, then read profile and default settings', async () => {
  const res = await register(account).expect(201);
  assert.equal(res.body.user.passwordHash, undefined);
  await api.get('/api/users/me').set(bearer(res.body.token)).expect(200);
  const { body } = await api.get('/api/settings').set(bearer(res.body.token)).expect(200);
  assert.equal(body.settings.answerAfterSeconds, 25);
  assert.equal(body.settings.assistantName, 'Assistant');
});

test('duplicate email is rejected, even with different case', async () => {
  await register({ ...account, email: 'B@Example.com' }).expect(409);
});

test('login accepts the right password only', async () => {
  const { email, password } = account;
  await api.post('/api/auth/login').send({ email, password }).expect(200);
  await api.post('/api/auth/login').send({ email, password: 'nope' }).expect(401);
  await api.post('/api/auth/login').send({ email: { $ne: null }, password }).expect(400);
});

test('settings update applies only to the signed-in user', async () => {
  const b = await api.post('/api/auth/login').send({ email: account.email, password: account.password });
  const a = await register({ ...account, name: 'User A', email: 'a@example.com' }).expect(201);
  const { body } = await api
    .patch('/api/settings')
    .set(bearer(b.body.token))
    .send({ assistantName: 'Maya', status: 'In a meeting' })
    .expect(200);
  assert.equal(body.settings.assistantName, 'Maya');
  const other = await api.get('/api/settings').set(bearer(a.body.token)).expect(200);
  assert.equal(other.body.settings.assistantName, 'Assistant');
});

test('bad input and missing or bad tokens are rejected', async () => {
  const { body } = await api.post('/api/auth/login').send({ email: account.email, password: account.password });
  await api.patch('/api/settings').set(bearer(body.token)).send({ user: 'someone-else' }).expect(400);
  await api.patch('/api/settings').set(bearer(body.token)).send({ answerAfterSeconds: 1 }).expect(400);
  await api.get('/api/settings').expect(401);
  await api.get('/api/settings').set(bearer('garbage')).expect(401);
  await register({ ...account, email: 'c@example.com', password: 'short' }).expect(400);
  await api.post('/api/auth/login').set('Content-Type', 'application/json').send('{bad').expect(400);
});
