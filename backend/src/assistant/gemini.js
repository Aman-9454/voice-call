// One live voice conversation with Gemini. Takes 16 kHz audio and returns 24 kHz.
import { GoogleGenAI, Modality } from '@google/genai';

const SETUP_MS = 10_000;

const hangUpTool = {
  name: 'end_call',
  description: 'Hangs up. Use only after saying goodbye, when the caller has nothing more to add.',
};

export async function openGemini(env, { instructions, onAudio, onInterrupted, onTranscript, onHangUp, onClose, baseUrl }) {
  // The live service is not on the SDK's default API version
  const ai = new GoogleGenAI({ apiKey: env.GOOGLE_API_KEY, httpOptions: { apiVersion: 'v1beta', baseUrl } });
  const ready = Promise.withResolvers();

  const closed = (reason) => {
    ready.reject(new Error(`Gemini closed the connection: ${reason}`));
    onClose(reason);
  };

  const tooSlow = setTimeout(
    () => ready.reject(new Error('Gemini did not answer in time')),
    SETUP_MS,
  );
  const connecting = ai.live.connect({
    model: env.GEMINI_MODEL,
    config: {
      responseModalities: [Modality.AUDIO],
      systemInstruction: instructions,
      // The words said are what the notes are written from
      inputAudioTranscription: {},
      outputAudioTranscription: {},
      tools: [{ functionDeclarations: [hangUpTool] }],
    },
    callbacks: {
      onmessage: ({ setupComplete, serverContent, toolCall }) => {
        if (setupComplete) ready.resolve();
        if (toolCall?.functionCalls?.some((call) => call.name === hangUpTool.name)) onHangUp?.();
        if (!serverContent) return;
        if (serverContent.interrupted) onInterrupted();
        for (const part of serverContent.modelTurn?.parts ?? []) {
          if (part.inlineData?.data) onAudio(Buffer.from(part.inlineData.data, 'base64'));
        }
        const heard = serverContent.inputTranscription?.text;
        const said = serverContent.outputTranscription?.text;
        if (heard) onTranscript?.('caller', heard);
        if (said) onTranscript?.('assistant', said);
      },
      onerror: (error) => closed(error.message),
      onclose: (event) => closed(event.reason),
    },
  });
  // A refused connection only shows up in the callbacks, and connect() never settles
  const [session] = await Promise.all([connecting, ready.promise]).finally(() => clearTimeout(tooSlow));

  return {
    sendAudio: (pcm) =>
      session.sendRealtimeInput({
        audio: { data: pcm.toString('base64'), mimeType: 'audio/pcm;rate=16000' },
      }),
    say: (text) => session.sendRealtimeInput({ text }),
    close: () => session.close(),
  };
}
