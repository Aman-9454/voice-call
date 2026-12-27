import express from 'express';
import helmet from 'helmet';
import { authRoutes } from './api/auth.js';
import { userRoutes } from './api/users.js';
import { settingsRoutes } from './api/settings.js';
import { callRoutes } from './api/calls.js';
import { noteRoutes } from './api/notes.js';
import { closeRoom, livekitConfigured } from './services/livekit.js';
import { requireAuth } from './middleware/auth.js';
import { createHub } from './realtime/hub.js';
import { assistantAvailable, createAssistant } from './assistant/index.js';

export function createApp(env, hub = createHub()) {
  if (assistantAvailable(env)) hub.assistant ??= createAssistant(env);
  if (livekitConfigured(env)) {
    hub.closeRoom ??= (roomName) =>
      closeRoom(env, roomName).catch((error) => {
        // Already gone is the usual case: rooms close once everyone has left
        if (error.status !== 404) console.error(`Could not close a call room: ${error.message}`);
      });
  }

  const app = express();
  app.use(helmet());
  app.use(express.json({ limit: '32kb' }));

  app.get('/health', (req, res) => res.json({ ok: true }));
  app.use('/api/auth', authRoutes(env));
  app.use('/api/users', requireAuth(env.JWT_SECRET), userRoutes);
  app.use('/api/settings', requireAuth(env.JWT_SECRET), settingsRoutes);

  app.use('/api/calls', requireAuth(env.JWT_SECRET), callRoutes(env, hub));
  app.use('/api/notes', requireAuth(env.JWT_SECRET), noteRoutes);

  app.use((req, res) => res.status(404).json({ error: 'Not found' }));
  app.use((err, req, res, next) => {
    const status = err.status ?? 500;
    if (status >= 500) console.error(err);
    res.status(status).json({ error: status >= 500 ? 'Server error' : 'Bad request' });
  });
  return app;
}
