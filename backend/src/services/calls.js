// Call state changes. Every change is pushed to the people on the call.
import { Call } from '../models/Call.js';
import { AssistantSettings } from '../models/AssistantSettings.js';
import { saveNote } from './notes.js';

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
  if (call) {
    if (call.status === 'completed' || call.status === 'missed') {
      hub.assistant?.stop(call.id);
      // A call that was only ringing is left for the app to close, so it can show "No answer"
      if (from !== 'ringing') hub.closeRoom?.(call.roomName);
    }
    notify(hub, call);
  }
  return call;
}

// Nobody picked up. The callee's assistant takes the call if it can, otherwise it is missed.
export async function unanswered(hub, callId) {
  const ringing = hub.assistant && (await Call.findOne({ _id: callId, status: 'ringing' }));
  if (ringing) {
    const settings = await AssistantSettings.findOne({ user: ringing.callee });
    if (settings?.enabled ?? true) {
      const call = await transition(hub, callId, 'ringing', { status: 'assistant' });
      if (call) {
        hub.assistant.start(call, settings, {
          onDone: ({ failed }) =>
            transition(hub, call._id, 'assistant', {
              status: failed ? 'missed' : 'completed',
              endedAt: new Date(),
            }),
          onNotes: (notes) => saveNote(hub, call, notes),
        });
      }
      return call;
    }
  }
  return transition(hub, callId, 'ringing', { status: 'missed', endedAt: new Date() });
}

export async function expireRinging(hub) {
  const stale = await Call.find(
    { status: 'ringing', ringUntil: { $lte: new Date() } },
    { _id: 1 },
  );
  for (const { _id } of stale) await unanswered(hub, _id);
}

// Tells both sides when nobody picked up
export function scheduleExpiry(hub, call) {
  const delay = Math.max(0, call.ringUntil - Date.now()) + 50;
  setTimeout(() => expireRinging(hub).catch(console.error), delay).unref();
}

// Timers are lost on a restart, so set them again for calls still ringing
export async function resumeRingTimers(hub) {
  // An assistant conversation cannot survive a restart
  for (const { _id, roomName } of await Call.find({ status: 'assistant' })) {
    await Call.updateOne({ _id }, { status: 'completed', endedAt: new Date() });
    hub.closeRoom?.(roomName);
  }
  for (const call of await Call.find({ status: 'ringing' })) scheduleExpiry(hub, call);
}
