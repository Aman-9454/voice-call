import { Router } from 'express';
import { z } from 'zod';
import { AssistantSettings } from '../models/AssistantSettings.js';
import { validate } from '../middleware/validate.js';

const updateSchema = z
  .strictObject({
    enabled: z.boolean(),
    assistantName: z.string().trim().min(1).max(40),
    languages: z.array(z.string().regex(/^[a-z]{2,3}-[A-Z]{2}$/)).min(1).max(5),
    tone: z.enum(['friendly', 'formal', 'brief']),
    status: z.string().trim().max(200),
    instructions: z.string().trim().max(2000),
    answerAfterSeconds: z.number().int().min(10).max(60),
  })
  .partial();

const fields = Object.keys(updateSchema.shape);
const toPublic = (doc) => Object.fromEntries(fields.map((f) => [f, doc[f]]));
const upsert = { upsert: true, returnDocument: 'after', setDefaultsOnInsert: true };

export const settingsRoutes = Router();

settingsRoutes.get('/', async (req, res) => {
  const settings = await AssistantSettings.findOneAndUpdate({ user: req.userId }, {}, upsert);
  res.json({ settings: toPublic(settings) });
});

settingsRoutes.patch('/', validate(updateSchema), async (req, res) => {
  const settings = await AssistantSettings.findOneAndUpdate(
    { user: req.userId },
    { $set: req.body },
    upsert,
  );
  res.json({ settings: toPublic(settings) });
});
