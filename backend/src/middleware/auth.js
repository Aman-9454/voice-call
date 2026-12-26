import jwt from 'jsonwebtoken';

export function signToken(userId, secret) {
  return jwt.sign({}, secret, { subject: userId, expiresIn: '7d', algorithm: 'HS256' });
}

export function requireAuth(secret) {
  return (req, res, next) => {
    const [scheme, token] = (req.get('authorization') ?? '').split(' ');
    if (scheme !== 'Bearer' || !token) return res.status(401).json({ error: 'Login required' });
    try {
      req.userId = jwt.verify(token, secret, { algorithms: ['HS256'] }).sub;
    } catch {
      return res.status(401).json({ error: 'Invalid or expired token' });
    }
    next();
  };
}
