import { AccessToken, TrackSource } from 'livekit-server-sdk';

export const livekitConfigured = (env) =>
  Boolean(env.LIVEKIT_URL && env.LIVEKIT_API_KEY && env.LIVEKIT_API_SECRET);

// Lets one user join one call room, audio only
export async function joinDetails(env, user, roomName) {
  const token = new AccessToken(env.LIVEKIT_API_KEY, env.LIVEKIT_API_SECRET, {
    identity: user.id,
    name: user.name,
    ttl: '10m',
  });
  token.addGrant({
    roomJoin: true,
    room: roomName,
    canPublish: true,
    canPublishSources: [TrackSource.MICROPHONE],
    canSubscribe: true,
  });
  return { url: env.LIVEKIT_URL, token: await token.toJwt() };
}
