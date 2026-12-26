import jwt from 'jsonwebtoken';

export function signToken(userId, secret) {
  return jwt.sign({}, secret, { subject: userId, expiresIn: '7d', algorithm: 'HS256' });
}

// Returns the token's claims, or null if the header is missing or invalid
export function verifyToken(header, secret) {
  const [scheme, token] = (header ?? '').split(' ');
  if (scheme !== 'Bearer' || !token) return null;
  try {
    return jwt.verify(token, secret, { algorithms: ['HS256'] });
  } catch {
    return null;
  }
}

export function requireAuth(secret) {
  return (req, res, next) => {
    const header = req.get('authorization');
    const claims = verifyToken(header, secret);
    if (!claims) {
      return res.status(401).json({ error: header ? 'Invalid or expired token' : 'Login required' });
    }
    req.userId = claims.sub;
    next();
  };
}
