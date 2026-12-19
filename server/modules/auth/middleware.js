const {digest}=require('../security');
module.exports=db=>{
async function auth(req, res, next) {
  const token = /^Bearer ([a-f0-9]{64})$/.exec(req.headers.authorization || '')?.[1];
  if (!token) return res.status(401).json({ error: 'No token' });
  const session = await db.prepare('SELECT user_id FROM sessions WHERE token = ? AND expires_at > CURRENT_TIMESTAMP').get(digest(token));
  if (!session) return res.status(401).json({ error: 'Invalid token' });
  req.userId = Number(session.user_id);
  req.token = token;
  next();
}


return auth;
};
