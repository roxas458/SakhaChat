'use strict';
const bcrypt=require('bcryptjs');const crypto=require('crypto');const {digest}=require('../security');
module.exports=function register({app,db,auth,io,moderation}){
// Register
app.post('/api/register', moderation.limit('register',10,3600000), async (req, res)=> {
  const { username, password, displayName } = req.body || {};
  if (typeof username !== 'string' || typeof password !== 'string' || typeof displayName !== 'string' || username.trim().length < 3 || username.length > 40 || !displayName.trim() || displayName.length > 40 || password.length < 8 || Buffer.byteLength(password) > 72) return res.status(400).json({ error: 'Username 3–40, display name 1–40, password at least 8 characters and at most 72 bytes' });
  try {
    const hash = await bcrypt.hash(password, 10);
    const token = crypto.randomBytes(32).toString('hex');
    const newId = await db.transaction(async()=>{
    const result = await db.prepare('INSERT INTO users (username, password, display_name) VALUES (?, ?, ?)').run(username, hash, displayName);
    const id = Number(result.lastInsertRowid);
    await db.prepare('INSERT INTO sessions (token, user_id) VALUES (?, ?)').run(digest(token), id);
    return id;});
    res.json({ token, user: { id: newId, username, displayName, bio: '', status: '', avatar: '' } });
  } catch (e) { res.status(400).json({ error: 'Username taken' }); }
});

// Login
app.post('/api/login', moderation.limit('login',20,60000), async (req, res)=> {
  const { username, password } = req.body || {};
  if (typeof username !== 'string' || typeof password !== 'string' || username.length > 40 || Buffer.byteLength(password) > 72) return res.status(401).json({ error: 'Invalid credentials' });
  const user = await db.prepare('SELECT * FROM users WHERE username = ?').get(username);
  if (!user || !await bcrypt.compare(password, user.password)) return res.status(401).json({ error: 'Invalid credentials' });
  const token = crypto.randomBytes(32).toString('hex');
  const userId = Number(user.id);
  await db.prepare('INSERT INTO sessions (token, user_id) VALUES (?, ?)').run(digest(token), userId);
  res.json({ token, user: { id: userId, username: user.username, displayName: user.display_name, bio: user.bio || '', status: user.status || '', avatar: user.avatar || '' } });
});

// Logout
app.post('/api/logout', auth, async (req, res)=> {
  await db.prepare('DELETE FROM sessions WHERE token = ? AND expires_at > CURRENT_TIMESTAMP').run(digest(req.token));
  for (const socket of io.sockets.sockets.values()) if (socket.data.sessionToken === req.token) socket.disconnect(true);
  res.json({ ok: true });
});



};
