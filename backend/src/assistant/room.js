// The assistant's seat in the LiveKit room: hears the caller and speaks back
import { setTimeout as delay } from 'node:timers/promises';
import { AccessToken, TrackSource } from 'livekit-server-sdk';

const INPUT_RATE = 16_000;
const OUTPUT_RATE = 24_000;
const FRAME = OUTPUT_RATE / 50; // 20 ms

export async function joinCallRoom(env, call, { onCallerAudio, onCallerLeft, waitMs = 10_000 }) {
  // Loaded on first use: it is a native library, so a problem with it cannot stop the server
  const rtc = await import('@livekit/rtc-node');

  const token = new AccessToken(env.LIVEKIT_API_KEY, env.LIVEKIT_API_SECRET, {
    identity: `assistant-${call.id}`,
    name: `${call.callee.name}'s assistant`,
    ttl: '10m',
  });
  token.addGrant({
    roomJoin: true,
    room: call.roomName,
    canPublish: true,
    canPublishSources: [TrackSource.MICROPHONE],
    canSubscribe: true,
  });

  const room = new rtc.Room();
  const source = new rtc.AudioSource(OUTPUT_RATE, 1);
  const listening = Promise.withResolvers();
  const readers = [];
  const isCaller = (participant) => participant.identity === call.caller.id;

  async function hear(track) {
    const reader = new rtc.AudioStream(track, {
      sampleRate: INPUT_RATE,
      numChannels: 1,
      frameSizeMs: 40,
    }).getReader();
    readers.push(reader);
    for (;;) {
      const { done, value } = await reader.read();
      if (done) return;
      const { buffer, byteOffset, byteLength } = value.data;
      onCallerAudio(Buffer.from(buffer, byteOffset, byteLength));
    }
  }

  room
    .on(rtc.RoomEvent.TrackSubscribed, (track, publication, participant) => {
      if (isCaller(participant) && track.kind === rtc.TrackKind.KIND_AUDIO) {
        hear(track).catch(console.error);
      }
    })
    .on(rtc.RoomEvent.LocalTrackSubscribed, () => listening.resolve())
    .on(rtc.RoomEvent.ParticipantDisconnected, (participant) => {
      if (isCaller(participant)) onCallerLeft();
    })
    .on(rtc.RoomEvent.Disconnected, () => onCallerLeft());

  await room.connect(env.LIVEKIT_URL, await token.toJwt(), { autoSubscribe: true });
  await room.localParticipant.publishTrack(
    rtc.LocalAudioTrack.createAudioTrack('assistant', source),
    new rtc.TrackPublishOptions({ source: rtc.TrackSource.SOURCE_MICROPHONE }),
  );

  // Speech arrives faster than it plays, so frames wait in line
  let queue = Promise.resolve();
  let turn = 0;

  return {
    // Resolves once the caller can hear us, so the greeting is not cut off
    async callerListening() {
      await Promise.race([listening.promise, delay(waitMs, null, { ref: false })]);
      if (![...room.remoteParticipants.values()].some(isCaller)) {
        throw new Error('The caller is not in the room');
      }
    },
    play(pcm) {
      const mine = turn;
      const samples = new Int16Array(pcm.length / 2);
      Buffer.from(samples.buffer).set(pcm);
      queue = queue
        .then(async () => {
          for (let at = 0; at < samples.length && mine === turn; at += FRAME) {
            const part = samples.slice(at, at + FRAME);
            await source.captureFrame(new rtc.AudioFrame(part, OUTPUT_RATE, 1, part.length));
          }
        })
        .catch(console.error);
    },
    // The caller started talking: drop what has not been said yet
    stopPlaying() {
      turn += 1;
      source.clearQueue();
    },
    // Resolves once everything queued has been heard
    async drain() {
      await queue;
      await source.waitForPlayout();
    },
    async close() {
      turn += 1;
      source.clearQueue();
      // Leave first, so that nothing below can keep us in the room
      await room.disconnect();
      await Promise.allSettled(readers.map((reader) => reader.cancel()));
      await queue;
      await source.close();
    },
  };
}
