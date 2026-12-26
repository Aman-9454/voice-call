import { WebSocketServer } from 'ws';
import { verifyToken } from '../middleware/auth.js';
import { Call } from '../models/Call.js';
import { callMessage, expireRinging, populate } from '../services/calls.js';

// Serves call events at /ws. The app only listens: actions go through the REST API.
export function attachSocket(server, env, hub, { heartbeatMs = 30_000 } = {}) {
  const wss = new WebSocketServer({ noServer: true, maxPayload: 1024 });

  async function connected(socket, { sub: userId, exp }) {
    const remove = hub.add(userId, socket);
    // Do not keep a connection open longer than its login lasts
    const expiry = setTimeout(() => socket.close(4001, 'Login expired'), exp * 1000 - Date.now());
    expiry.unref();
    socket.isAlive = true;
    socket.on('pong', () => (socket.isAlive = true));
    socket.on('error', () => {});
    socket.on('close', () => {
      clearTimeout(expiry);
      remove();
    });

    // A call may have started while this device was not connected
    await expireRinging(hub);
    const call = await populate(
      Call.findOne({ callee: userId, status: 'ringing' }).sort({ createdAt: -1 }),
    );
    if (call) socket.send(JSON.stringify(callMessage(call)));
  }

  server.on('upgrade', (req, rawSocket, head) => {
    rawSocket.on('error', () => rawSocket.destroy());
    const isSocketPath = new URL(req.url, 'http://localhost').pathname === '/ws';
    const claims = isSocketPath && verifyToken(req.headers.authorization, env.JWT_SECRET);
    if (!claims) {
      return rawSocket.end('HTTP/1.1 401 Unauthorized\r\nConnection: close\r\n\r\n');
    }
    wss.handleUpgrade(req, rawSocket, head, (socket) => {
      connected(socket, claims).catch(console.error);
    });
  });

  // Drops connections that stopped answering, and keeps proxies from closing idle ones
  const heartbeat = setInterval(() => {
    for (const socket of wss.clients) {
      if (!socket.isAlive) socket.terminate();
      else {
        socket.isAlive = false;
        socket.ping();
      }
    }
  }, heartbeatMs);
  heartbeat.unref();
  server.on('close', () => clearInterval(heartbeat));

  return wss;
}
