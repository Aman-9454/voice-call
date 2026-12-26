// Keeps track of who is connected. A user can have several devices.
// This lives in memory, so it assumes a single server instance.
export function createHub() {
  const users = new Map();

  return {
    add(userId, socket) {
      const sockets = users.get(userId) ?? new Set();
      users.set(userId, sockets.add(socket));
      return () => {
        sockets.delete(socket);
        if (sockets.size === 0) users.delete(userId);
      };
    },
    send(userId, message) {
      for (const socket of users.get(userId) ?? []) {
        if (socket.readyState === socket.OPEN) socket.send(JSON.stringify(message));
      }
    },
  };
}
