import { Note } from '../models/Note.js';

export const toPublicNote = (note) => ({
  id: note.id,
  callerName: note.callerName,
  summary: note.summary,
  reason: note.reason,
  urgency: note.urgency,
  actionItems: note.actionItems,
  callbackTime: note.callbackTime,
  transcript: note.transcript.map(({ speaker, text }) => ({ speaker, text })),
  createdAt: note.createdAt,
});

// Keeps the notes of an assistant call for the person who missed it, and tells them
export async function saveNote(hub, call, notes) {
  const note = await Note.create({
    ...notes,
    call: call._id,
    owner: call.callee._id,
    callerName: call.caller.name,
  });
  hub.send(call.callee.id, { type: 'note', note: toPublicNote(note) });
}
