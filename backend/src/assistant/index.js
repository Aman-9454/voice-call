// The callee's assistant: joins a call nobody picked up, talks to the caller and takes notes
import { setTimeout as delay } from 'node:timers/promises';
import { livekitConfigured } from '../services/livekit.js';
import { openGemini } from './gemini.js';
import { buildInstructions } from './prompt.js';
import { joinCallRoom } from './room.js';
import { summarise } from './summary.js';

export const assistantAvailable = (env) => Boolean(env.GOOGLE_API_KEY) && livekitConfigured(env);

export function createAssistant(
  env,
  {
    joinRoom = joinCallRoom,
    openModel = openGemini,
    writeSummary = summarise,
    maxMs = 3 * 60_000,
    goodbyeMs = 1500,
  } = {},
) {
  const sessions = new Map();

  async function takeNotes(call, lines) {
    const caller = call.caller.name;
    if (!lines.some((line) => line.speaker === 'caller')) {
      return { summary: `${caller} did not leave a message.` };
    }
    try {
      return await writeSummary(env, { lines, caller, callee: call.callee.name });
    } catch (error) {
      console.error(`Could not summarise a call: ${error.message}`);
      return { summary: 'Could not summarise this call. The conversation is below.' };
    }
  }

  // onDone runs when the assistant ends the call itself, not when stop() does.
  // onNotes runs after either, if the assistant got to speak.
  function start(call, settings, { onDone, onNotes }) {
    let room;
    let model;
    let spoke = false;
    let closed = false;
    let hangUps = 0;
    const transcript = [];

    const writeDown = async () => {
      const lines = transcript
        .map(({ speaker, text }) => ({ speaker, text: text.trim() }))
        .filter((line) => line.text);
      await onNotes({ ...(await takeNotes(call, lines)), transcript: lines });
    };
    const close = () => {
      if (closed) return false;
      closed = true;
      clearTimeout(limit);
      sessions.delete(call.id);
      model?.close();
      room?.close().catch(console.error);
      if (spoke) writeDown().catch(console.error);
      return true;
    };
    const finish = (error) => {
      if (closed) return;
      if (error) console.error(`Assistant stopped: ${error.message ?? error}`);
      close();
      Promise.resolve(onDone({ failed: !spoke })).catch(console.error);
    };
    // Lets the goodbye be heard before leaving. An interruption calls it off.
    const hangUp = async () => {
      const mine = ++hangUps;
      await delay(goodbyeMs);
      if (closed) return;
      await room.drain();
      if (mine === hangUps) finish();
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
        onInterrupted: () => {
          hangUps += 1;
          room.stopPlaying();
        },
        onTranscript: (speaker, text) => {
          const last = transcript.at(-1);
          if (last?.speaker === speaker) last.text += text;
          else transcript.push({ speaker, text });
        },
        onHangUp: () => hangUp().catch(finish),
        onClose: (reason) => finish(new Error(reason || 'Gemini ended the session')),
      });
      if (closed) return model.close();
      await room.callerListening();
      if (!closed) model.say('(The caller is on the line. Greet them now.)');
    })().catch(finish);
  }

  return { start, stop: (callId) => sessions.get(callId)?.() };
}
