import { Router } from 'express';
import { Note } from '../models/Note.js';
import { toPublicNote } from '../services/notes.js';

export const noteRoutes = Router();

// Only ever the signed-in user's own notes, newest first
noteRoutes.get('/', async (req, res) => {
  const notes = await Note.find({ owner: req.userId }).sort({ createdAt: -1 }).limit(50);
  res.json({ notes: notes.map(toPublicNote) });
});
