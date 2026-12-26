import mongoose from 'mongoose';
import { loadEnv } from './config/env.js';
import { createApp } from './app.js';
import { createHub } from './realtime/hub.js';
import { attachSocket } from './realtime/socket.js';
import { resumeRingTimers } from './services/calls.js';

const env = loadEnv();
await mongoose.connect(env.MONGODB_URI);

const hub = createHub();
const server = createApp(env, hub).listen(env.PORT, (err) => {
  if (err) throw err;
  console.log(`API listening on http://localhost:${env.PORT}`);
});
attachSocket(server, env, hub);
await resumeRingTimers(hub);
