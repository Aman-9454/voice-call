import mongoose from 'mongoose';
import { loadEnv } from './config/env.js';
import { createApp } from './app.js';

const env = loadEnv();
await mongoose.connect(env.MONGODB_URI);
createApp(env).listen(env.PORT, (err) => {
  if (err) throw err;
  console.log(`API listening on http://localhost:${env.PORT}`);
});
