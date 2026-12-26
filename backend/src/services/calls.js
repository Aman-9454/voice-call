// Call state changes. Every change is pushed to the people on the call.
import { Call } from '../models/Call.js';

export const toPublic = (call) => ({
  id: call.id,
  status: call.status,
  caller: { id: call.caller.id, name: call.caller.name },
  callee: { id: call.callee.id, name: call.callee.name },
  createdAt: call.createdAt,
});

export const populate = (query) => query.populate('caller', 'name').populate('callee', 'name');

export const callMessage = (call) => ({ type: 'call', call: toPublic(call) });

export function notify(hub, call) {
  // Only the person being called needs to hear that it is ringing
  if (call.status !== 'ringing') hub.send(call.caller.id, callMessage(call));
  hub.send(call.callee.id, callMessage(call));
}

// Moves a call between states only if it is still in the expected one
export async function transition(hub, callId, from, update) {
  const call = await populate(
    Call.findOneAndUpdate({ _id: callId, status: from }, update, { returnDocument: 'after' }),
  );
  if (call) notify(hub, call);
  return call;
}

export async function expireRinging(hub) {
  const stale = await Call.find(
    { status: 'ringing', ringUntil: { $lte: new Date() } },
    { _id: 1 },
  );
  for (const { _id } of stale) {
    await transition(hub, _id, 'ringing', { status: 'missed', endedAt: new Date() });
  }
}

// Tells both sides when nobody picked up
export function scheduleExpiry(hub, call) {
  const delay = Math.max(0, call.ringUntil - Date.now()) + 50;
  setTimeout(() => expireRinging(hub).catch(console.error), delay).unref();
}

// Timers are lost on a restart, so set them again for calls still ringing
export async function resumeRingTimers(hub) {
  for (const call of await Call.find({ status: 'ringing' })) scheduleExpiry(hub, call);
}
