// The callee's assistant: joins a call nobody picked up and talks to the caller
import { livekitConfigured } from '../services/livekit.js';
import { openGemini } from './gemini.js';
import { buildInstructions } from './prompt.js';
import { joinCallRoom } from './room.js';

export const assistantAvailable = (env) => Boolean(env.GOOGLE_API_KEY) && livekitConfigured(env);

export function createAssistant(
  env,
  { joinRoom = joinCallRoom, openModel = openGemini, maxMs = 3 * 60_000, onTranscript } = {},
) {
  const sessions = new Map();

  // onDone runs when the assistant ends the call itself, not when stop() does
  function start(call, settings, onDone) {
    let room;
    let model;
    let spoke = false;
    let closed = false;

    const close = () => {
      if (closed) return false;
      closed = true;
      clearTimeout(limit);
      sessions.delete(call.id);
      model?.close();
      room?.close().catch(console.error);
      return true;
    };
    const finish = (error) => {
      if (closed) return;
      if (error) console.error(`Assistant stopped: ${error.message ?? error}`);
      close();
      Promise.resolve(onDone({ failed: !spoke })).catch(console.error);
    };

    // Also protects the free quota from a call nobody hangs up
    const limit = setTimeout(finish, maxMs);
    limit.unref();
    sessions.set(call.id, close);

    (async () => {
      room = await joinRoom(env, call, {
        onCallerAudio: (pcm) => model?.sendAudio(pcm),
        onCallerLeft: () => finish(),
      });
      if (closed) return room.close();
      model = await openModel(env, {
        instructions: buildInstructions(settings, call),
        onAudio: (pcm) => {
          spoke = true;
          room.play(pcm);
        },
        onInterrupted: () => room.stopPlaying(),
        onTranscript,
        onClose: (reason) => finish(new Error(reason || 'Gemini ended the session')),
      });
      if (closed) return model.close();
      await room.callerListening();
      if (!closed) model.say('(The caller is on the line. Greet them now.)');
    })().catch(finish);
  }

  return { start, stop: (callId) => sessions.get(callId)?.() };
}
