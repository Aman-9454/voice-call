// Runs the API against a temporary in-memory MongoDB. Data is lost on exit.
import crypto from 'node:crypto';
import { MongoMemoryServer } from 'mongodb-memory-server';

const mongo = await MongoMemoryServer.create();
process.env.MONGODB_URI = mongo.getUri('voice_call');
process.env.JWT_SECRET ||= crypto.randomBytes(48).toString('hex');
await import('../src/server.js');
