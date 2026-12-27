import { z } from 'zod';

const optional = (s) => z.preprocess((v) => (v === '' ? undefined : v), s.optional());

const schema = z.object({
  PORT: z.coerce.number().int().positive().default(3000),
  MONGODB_URI: z.string().startsWith('mongodb'),
  JWT_SECRET: z.string().min(32, 'JWT_SECRET must be at least 32 characters'),
  // Without these three, login and settings work but calls return 503
  LIVEKIT_URL: optional(z.string().regex(/^wss?:\/\//, 'must start with ws:// or wss://')),
  LIVEKIT_API_KEY: optional(z.string()),
  LIVEKIT_API_SECRET: optional(z.string()),
  // With a key, the assistant answers calls nobody picks up
  GOOGLE_API_KEY: optional(z.string()),
  GEMINI_MODEL: z.preprocess((v) => (v === '' ? undefined : v), z.string().default('gemini-3.8-live')),
  GEMINI_NOTES_MODEL: z.preprocess(
    (v) => (v === '' ? undefined : v),
    z.string().default('gemini-flash-lite-latest'),
  ),
});

export function loadEnv(source = process.env) {
  const parsed = schema.safeParse(source);
  if (!parsed.success) {
    const problems = parsed.error.issues.map((i) => `${i.path.join('.')}: ${i.message}`);
    throw new Error(`Invalid configuration\n  ${problems.join('\n  ')}`);
  }
  return parsed.data;
}
