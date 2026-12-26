import { randomUUID } from 'node:crypto';
import { Router } from 'express';
import { rateLimit } from 'express-rate-limit';
import mongoose from 'mongoose';
import { z } from 'zod';
import { Call } from '../models/Call.js';
import { User } from '../models/User.js';
import { AssistantSettings } from '../models/AssistantSettings.js';
import { joinDetails, livekitConfigured } from '../services/livekit.js';
import { validate } from '../middleware/validate.js';

const startSchema = z.strictObject({ email: z.string().trim().toLowerCase().pipe(z.email()) });
const ACTIVE = ['ringing', 'answered'];

const toPublic = (call) => ({
  id: call.id,
  status: call.status,
  caller: { id: call.caller.id, name: call.caller.name },
  callee: { id: call.callee.id, name: call.callee.name },
  createdAt: call.createdAt,
});

const populate = (query) => query.populate('caller', 'name').populate('callee', 'name');

// A call nobody picked up becomes "missed" the next time anyone looks at it
const expireRinging = () =>
  Call.updateMany({ status: 'ringing', ringUntil: { $lte: new Date() } }, { status: 'missed' });

export function callRoutes(env) {
  const router = Router();

  router.use((req, res, next) => {
    if (livekitConfigured(env)) return next();
    res.status(503).json({ error: 'Calling is not set up on the server yet' });
  });

  const startLimit = rateLimit({ windowMs: 60 * 1000, limit: 10, keyGenerator: (req) => req.userId });

  router.post('/', startLimit, validate(startSchema), async (req, res) => {
    const [caller, callee] = await Promise.all([
      User.findById(req.userId),
      User.findOne({ email: req.body.email }),
    ]);
    if (!caller) return res.status(401).json({ error: 'Login required' });
    if (!callee) return res.status(404).json({ error: 'No user with that email' });
    if (callee.id === caller.id) return res.status(400).json({ error: 'You cannot call yourself' });

    const settings = await AssistantSettings.findOne({ user: callee._id });
    const ringSeconds = settings?.answerAfterSeconds ?? 25;
    const call = await Call.create({
      caller: caller._id,
      callee: callee._id,
      roomName: `call-${randomUUID()}`,
      ringUntil: new Date(Date.now() + ringSeconds * 1000),
    });
    await call.populate([
      { path: 'caller', select: 'name' },
      { path: 'callee', select: 'name' },
    ]);
    res.status(201).json({ call: toPublic(call), livekit: await joinDetails(env, caller, call.roomName) });
  });

  router.get('/incoming', async (req, res) => {
    await expireRinging();
    const call = await populate(
      Call.findOne({ callee: req.userId, status: 'ringing' }).sort({ createdAt: -1 }),
    );
    res.json({ call: call ? toPublic(call) : null });
  });

  // Every /:id route is limited to the two people on the call
  router.param('id', async (req, res, next, id) => {
    const mine = [{ caller: req.userId }, { callee: req.userId }];
    await expireRinging();
    const call = mongoose.isValidObjectId(id)
      ? await populate(Call.findOne({ _id: id, $or: mine }))
      : null;
    if (!call) return res.status(404).json({ error: 'Call not found' });
    req.call = call;
    next();
  });

  const calleeOnly = (req, res, next) => {
    if (req.call.callee.id === req.userId) return next();
    res.status(403).json({ error: 'Only the person being called can do that' });
  };

  // Moves a call between states only if it is still in the expected one
  const transition = (call, from, update) =>
    populate(Call.findOneAndUpdate({ _id: call._id, status: from }, update, { returnDocument: 'after' }));

  router.get('/:id', (req, res) => res.json({ call: toPublic(req.call) }));

  router.post('/:id/answer', calleeOnly, async (req, res) => {
    const call = await transition(req.call, 'ringing', { status: 'answered', answeredAt: new Date() });
    if (!call) return res.status(409).json({ error: 'This call is no longer ringing' });
    res.json({ call: toPublic(call), livekit: await joinDetails(env, call.callee, call.roomName) });
  });

  router.post('/:id/decline', calleeOnly, async (req, res) => {
    const call = await transition(req.call, 'ringing', { status: 'missed', endedAt: new Date() });
    if (!call) return res.status(409).json({ error: 'This call is no longer ringing' });
    res.json({ call: toPublic(call) });
  });

  router.post('/:id/end', async (req, res) => {
    let { call } = req;
    if (ACTIVE.includes(call.status)) {
      const endedAt = new Date();
      call =
        (await transition(call, 'answered', { status: 'completed', endedAt })) ??
        (await transition(call, 'ringing', { status: 'missed', endedAt })) ??
        call;
    }
    res.json({ call: toPublic(call) });
  });

  return router;
}
