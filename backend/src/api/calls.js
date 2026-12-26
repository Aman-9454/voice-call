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
import {
  expireRinging,
  notify,
  populate,
  scheduleExpiry,
  toPublic,
  transition,
  unanswered,
} from '../services/calls.js';

const startSchema = z.strictObject({ email: z.string().trim().toLowerCase().pipe(z.email()) });
const ACTIVE = ['ringing', 'answered', 'assistant'];

export function callRoutes(env, hub) {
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
    notify(hub, call);
    scheduleExpiry(hub, call);
    res.status(201).json({ call: toPublic(call), livekit: await joinDetails(env, caller, call.roomName) });
  });

  router.get('/incoming', async (req, res) => {
    await expireRinging(hub);
    const call = await populate(
      Call.findOne({ callee: req.userId, status: 'ringing' }).sort({ createdAt: -1 }),
    );
    res.json({ call: call ? toPublic(call) : null });
  });

  // Every /:id route is limited to the two people on the call
  router.param('id', async (req, res, next, id) => {
    const mine = [{ caller: req.userId }, { callee: req.userId }];
    await expireRinging(hub);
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

  router.get('/:id', (req, res) => res.json({ call: toPublic(req.call) }));

  router.post('/:id/answer', calleeOnly, async (req, res) => {
    const call = await transition(hub, req.call._id, 'ringing', { status: 'answered', answeredAt: new Date() });
    if (!call) return res.status(409).json({ error: 'This call is no longer ringing' });
    res.json({ call: toPublic(call), livekit: await joinDetails(env, call.callee, call.roomName) });
  });

  router.post('/:id/decline', calleeOnly, async (req, res) => {
    const call = await unanswered(hub, req.call._id);
    if (!call) return res.status(409).json({ error: 'This call is no longer ringing' });
    res.json({ call: toPublic(call) });
  });

  router.post('/:id/end', async (req, res) => {
    let { call } = req;
    if (ACTIVE.includes(call.status)) {
      const endedAt = new Date();
      // While the assistant has the call, only the caller is on it
      const endAssistant = () =>
        req.call.caller.id === req.userId
          ? transition(hub, call._id, 'assistant', { status: 'completed', endedAt })
          : null;
      call =
        (await transition(hub, call._id, 'answered', { status: 'completed', endedAt })) ??
        (await transition(hub, call._id, 'ringing', { status: 'missed', endedAt })) ??
        (await endAssistant()) ??
        // The other side got there first, so the copy loaded above is out of date
        (await populate(Call.findById(call._id)));
    }
    res.json({ call: toPublic(call) });
  });

  return router;
}
