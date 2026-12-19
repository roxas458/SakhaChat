'use strict';
const bcrypt=require('bcryptjs');const {digest}=require('../security');const {toNumArr}=require('../../core/rows');
module.exports=function register({app,db,auth,io,validatePhoto}){
// Свой профиль
app.get('/api/me', auth, async (req, res)=> {
  const user = await db.prepare('SELECT id, username, display_name, bio, status, avatar, created_at FROM users WHERE id = ?').get(req.userId);
  if (!user) return res.status(404).json({ error: 'Not found' });
  res.json({ id: Number(user.id), username: user.username, displayName: user.display_name, bio: user.bio || '', status: user.status || '', avatar: user.avatar || '', createdAt: user.created_at });
});

// Профиль другого пользователя
app.get('/api/user/:id', auth, async (req, res)=> {
  const otherId = parseInt(req.params.id, 10);
  const user = await db.prepare('SELECT id, username, display_name, bio, status, avatar, created_at, profile_visible FROM users WHERE id = ?').get(otherId);
  if (!user) return res.status(404).json({ error: 'Not found' });

  if(!user.profile_visible && otherId!==req.userId)return res.json({id:user.id,username:user.username,displayName:user.display_name,bio:'',status:'',avatar:'',createdAt:null,firstMessageAt:null});
  const firstMsg = await db.prepare(`
    SELECT created_at FROM messages 
    WHERE (sender_id = ? AND receiver_id = ?) OR (sender_id = ? AND receiver_id = ?)
    ORDER BY created_at ASC LIMIT 1
  `).get(req.userId, otherId, otherId, req.userId);

  res.json({
    id: Number(user.id),
    username: user.username,
    displayName: user.display_name,
    bio: user.bio || '',
    status: user.status || '',
    avatar: user.avatar || '',
    createdAt: user.created_at,
    firstMessageAt: firstMsg ? firstMsg.created_at : null
  });
});

// Обновление профиля
app.post('/api/profile', auth, async (req, res)=> {
  const { displayName, bio, status, avatar, currentPassword, newPassword } = req.body || {};
  if (displayName !== undefined) {
    const name = String(displayName).trim();
    if (name.length < 1 || name.length > 40) return res.status(400).json({ error: 'Имя от 1 до 40 символов' });
    await db.prepare('UPDATE users SET display_name = ? WHERE id = ?').run(name, req.userId);
  }
  if (bio !== undefined) {
    const bioText = String(bio).trim();
    if (bioText.length > 150) return res.status(400).json({ error: 'Описание не более 150 символов' });
    await db.prepare('UPDATE users SET bio = ? WHERE id = ?').run(bioText, req.userId);
  }
  if (status !== undefined) {
    const statusText = String(status).trim();
    if (statusText.length > 30) return res.status(400).json({ error: 'Статус не более 30 символов' });
    await db.prepare('UPDATE users SET status = ? WHERE id = ?').run(statusText, req.userId);
  }
  if (avatar !== undefined) {
    const avatarStr = String(avatar).trim();
    if (avatarStr === '') {
      await db.prepare('UPDATE users SET avatar = \'\' WHERE id = ?').run(req.userId);
    } else {
      if (!validatePhoto(avatarStr).ok) return res.status(400).json({ error: 'Некорректный формат аватара' });
      if (avatarStr.length > 70000) return res.status(400).json({ error: 'Аватар слишком большой (макс. ~50 КБ)' });
      await db.prepare('UPDATE users SET avatar = ? WHERE id = ?').run(avatarStr, req.userId);
    }
  }
  if (newPassword) {
    if (!currentPassword) return res.status(400).json({ error: 'Введите текущий пароль' });
    if (typeof newPassword !== 'string' || typeof currentPassword !== 'string' || newPassword.length < 8 || Buffer.byteLength(newPassword) > 72) return res.status(400).json({ error: 'Новый пароль: от 8 символов, максимум 72 байта' });
    const user = await db.prepare('SELECT password FROM users WHERE id = ?').get(req.userId);
    if (!await bcrypt.compare(currentPassword, user.password)) return res.status(400).json({ error: 'Текущий пароль неверен' });
    const hash = await bcrypt.hash(newPassword, 10);
    await db.prepare('UPDATE users SET password = ? WHERE id = ?').run(hash, req.userId);
    await db.prepare('DELETE FROM sessions WHERE user_id = ? AND token != ?').run(req.userId, digest(req.token));
    for (const socket of io.sockets.sockets.values()) if (socket.userId === req.userId && socket.data.sessionToken !== req.token) socket.disconnect(true);
  }
  const updated = await db.prepare('SELECT id, username, display_name, bio, status, avatar, created_at FROM users WHERE id = ?').get(req.userId);
  res.json({ id: Number(updated.id), username: updated.username, displayName: updated.display_name, bio: updated.bio || '', status: updated.status || '', avatar: updated.avatar || '', createdAt: updated.created_at });
});

// Поиск
app.get('/api/users', auth, async (req, res)=> {
  const q = typeof req.query.q === 'string' ? req.query.q.toLowerCase().trim() : '';
  if (!q || q.length < 3) return res.json([]);
  const users = await db.prepare('SELECT id, username, display_name FROM users WHERE LOWER(username) = ? AND id != ? LIMIT 1').all(q, req.userId);
  res.json(toNumArr(users).map(u => ({ id: u.id, username: u.username, displayName: u.display_name })));
});



};
