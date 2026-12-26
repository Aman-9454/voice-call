import { Router } from 'express';
import { User } from '../models/User.js';

export const userRoutes = Router();

userRoutes.get('/me', async (req, res) => {
  const user = await User.findById(req.userId);
  if (!user) return res.status(404).json({ error: 'User not found' });
  res.json({ user: user.toPublic() });
});
