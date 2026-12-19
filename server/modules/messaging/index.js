'use strict';
const {toNum,toNumArr}=require('../../core/rows');
module.exports=function register({app,db,auth,moderation,validatePhoto,validateVoice,messaging}){
// Список моих чатов (личные)
app.get('/api/chats', auth, async (req, res)=> {
  const chats = await db.prepare(`
    SELECT 
      u.id, u.username, u.display_name, CASE WHEN u.presence_visible THEN u.last_seen ELSE NULL END AS last_seen, CASE WHEN u.profile_visible THEN u.status ELSE '' END AS status, CASE WHEN u.profile_visible THEN u.avatar ELSE '' END AS avatar,
      MAX(m.created_at) as last_message_time
    FROM users u
    JOIN messages m ON (u.id = m.sender_id OR u.id = m.receiver_id)
    WHERE (m.sender_id = ? OR m.receiver_id = ?) AND u.id != ?
    GROUP BY u.id
    ORDER BY last_message_time DESC
  `).all(req.userId, req.userId, req.userId);

  res.json(toNumArr(chats).map(u => ({
    id: u.id,
    username: u.username,
    displayName: u.display_name,
    lastSeen: u.last_seen,
    status: u.status || '',
    avatar: u.avatar || '',
    lastMessageTime: u.last_message_time
  })));
});

// Сообщения (личные)
app.get('/api/messages/:userId', auth, async (req, res)=> {
  const otherId = parseInt(req.params.userId, 10);
  const msgs = await db.prepare(`
    SELECT id, sender_id, receiver_id, text, photo, voice, voice_duration, created_at, deleted_at, edited_at FROM messages
    WHERE (sender_id = ? AND receiver_id = ?) OR (sender_id = ? AND receiver_id = ?)
    ORDER BY id DESC LIMIT 200
  `).all(req.userId, otherId, otherId, req.userId);
  res.json(toNumArr(msgs).reverse());
});

// ============ ИЗБРАННОЕ ============

app.get('/api/saved-messages', auth, async (req, res)=> {
  const msgs = await db.prepare(`
    SELECT id, sender_id, receiver_id, text, photo, voice, voice_duration, created_at, deleted_at, edited_at FROM messages
    WHERE sender_id = ? AND receiver_id = ?
    ORDER BY id DESC LIMIT 200
  `).all(req.userId, req.userId);
  res.json(toNumArr(msgs).reverse());
});

app.post('/api/messages', auth, moderation.limit('send',60,60000), async (req, res)=> {
  const { text, photo, voice, voiceDuration } = req.body || {};
  const textStr = typeof text === 'string' ? text.trim() : '';

  const pCheck = validatePhoto(photo);
  if (!pCheck.ok) return res.status(400).json({ error: pCheck.error });
  const vCheck = validateVoice(voice);
  if (!vCheck.ok) return res.status(400).json({ error: vCheck.error });

  if (!textStr && !pCheck.value && !vCheck.value) {
    return res.status(400).json({ error: 'Пустое сообщение' });
  }
  if (textStr.length > 5000) return res.status(400).json({ error: 'Слишком длинное сообщение' });

  const dur = parseInt(voiceDuration, 10);
  const voiceDur = Number.isFinite(dur) && dur > 0 && dur <= 60 ? dur : 0;

  const result = await db.prepare(
    'INSERT INTO messages (sender_id, receiver_id, text, photo, voice, voice_duration) VALUES (?, ?, ?, ?, ?, ?)'
  ).run(req.userId, req.userId, textStr, pCheck.value, vCheck.value, voiceDur);

  const msg = toNum(await db.prepare('SELECT id, sender_id, receiver_id, text, photo, voice, voice_duration, created_at FROM messages WHERE id = ?').get(result.lastInsertRowid));
  await messaging.legacy('direct', req.userId, req.userId, msg);
  res.json(msg);
});



};
