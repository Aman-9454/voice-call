import { Router } from 'express';
import bcrypt from 'bcryptjs';
import { rateLimit } from 'express-rate-limit';
import { z } from 'zod';
import { User } from '../models/User.js';
import { AssistantSettings } from '../models/AssistantSettings.js';
import { signToken } from '../middleware/auth.js';
import { validate } from '../middleware/validate.js';

const email = z.string().trim().toLowerCase().pipe(z.email());
// bcrypt only reads the first 72 bytes of a password
const password = z
  .string()
  .min(8)
  .refine((p) => Buffer.byteLength(p) <= 72, 'Password is too long');

const registerSchema = z.strictObject({ name: z.string().trim().min(1).max(60), email, password });
const loginSchema = z.strictObject({ email, password: z.string().min(1).max(200) });

export function authRoutes({ JWT_SECRET }) {
  const router = Router();
  router.use(rateLimit({ windowMs: 15 * 60 * 1000, limit: 30 }));

  router.post('/register', validate(registerSchema), async (req, res) => {
    const { name, email, password } = req.body;
    const passwordHash = await bcrypt.hash(password, 12);
    let user;
    try {
      user = await User.create({ name, email, passwordHash });
    } catch (err) {
      if (err.code === 11000) return res.status(409).json({ error: 'Email already registered' });
      throw err;
    }
    await AssistantSettings.create({ user: user._id });
    res.status(201).json({ token: signToken(user.id, JWT_SECRET), user: user.toPublic() });
  });

  router.post('/login', validate(loginSchema), async (req, res) => {
    const user = await User.findOne({ email: req.body.email }).select('+passwordHash');
    if (!user || !(await bcrypt.compare(req.body.password, user.passwordHash))) {
      return res.status(401).json({ error: 'Wrong email or password' });
    }
    res.json({ token: signToken(user.id, JWT_SECRET), user: user.toPublic() });
  });

  return router;
}
