const {digest}=require('../security');
module.exports=db=>{
const sessions=require('./repository')(db);
async function auth(req, res, next) {
  const token = /^Bearer ([a-f0-9]{64})$/.exec(req.headers.authorization || '')?.[1];
  if (!token) return res.status(401).json({ error: 'No token' });
  let session;
  try {
    session = await sessions.findSession(digest(token));
  } catch (error) {
    return next(error);
  }
  if (!session) return res.status(401).json({ error: 'Invalid token' });
  req.userId = Number(session.user_id);
  req.token = token;
  next();
}


return auth;
};
