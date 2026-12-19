const express = require('express');
const wrap=fn=>(...args)=>Promise.resolve().then(()=>fn(...args)).catch(args[2]);
const http = require('http');
const { Server } = require('socket.io');
const bcrypt = require('bcryptjs');
const crypto = require('crypto');
const privacy=require('./server/privacy');
const digest=privacy.digest;
const db = require('./server/pg-compat').create();
async function start(){
await db.initialize();

const app = express();
for(const method of ['get','post','put','patch','delete']){const original=app[method].bind(app);app[method]=(path,...handlers)=>original(path,...handlers.map(fn=>fn.constructor.name==='AsyncFunction'?wrap(fn):fn));}
const server = http.createServer(app);
const io = new Server(server);
const safeSocket=(socket,fn)=>(...args)=>Promise.resolve().then(()=>fn(...args)).catch(()=>{const ack=args.at(-1);if(typeof ack==='function')ack({error:'Request failed'});else socket.disconnect(true);});

app.disable('x-powered-by');
app.use('/api', async (req, res, next)=> { res.set('Cache-Control', 'no-store'); next(); });
app.use(express.json({ limit: '5mb' }));
app.get('/api/health', async (req, res)=> res.json({ ok: true, version: require('./package.json').version }));
app.use(express.static('public'));

// Превращает BigInt в Number
function toNum(row) {
  if (!row) return row;
  const out = {};
  for (const k in row) {
    out[k] = typeof row[k] === 'bigint' ? Number(row[k]) : row[k];
  }
  return out;
}
function toNumArr(rows) { return rows.map(toNum); }

// Валидация фото (base64 data URL)
const MAX_PHOTO_LEN = 250000; // ~200 КБ base64
function validatePhoto(photo) {
  if (!photo) return { ok: true, value: '' };
  const s = String(photo).trim();
  if (s === '') return { ok: true, value: '' };
  if (!/^data:image\/(?:png|jpeg|webp|gif);base64,[A-Za-z0-9+/]+={0,2}$/i.test(s)) return { ok: false, error: 'Некорректный формат фото' };
  if (s.length > MAX_PHOTO_LEN) return { ok: false, error: 'Фото слишком большое (макс. ~200 КБ)' };
  return { ok: true, value: s };
}

// Валидация голосового (base64 data URL)
const MAX_VOICE_LEN = 700000; // ~500 КБ base64
function validateVoice(voice) {
  if (!voice) return { ok: true, value: '' };
  const s = String(voice).trim();
  if (s === '') return { ok: true, value: '' };
  if (!/^data:audio\/(?:webm|ogg|mp4|mpeg|wav|x-wav|aac|m4a|x-m4a)(?:;codecs=[a-z0-9.,-]+)?;base64,[A-Za-z0-9+/]+={0,2}$/i.test(s)) return { ok: false, error: 'Некорректный формат голосового' };
  if (s.length > MAX_VOICE_LEN) return { ok: false, error: 'Голосовое слишком большое (макс. ~500 КБ)' };
  return { ok: true, value: s };
}

// Auth middleware
async function auth(req, res, next) {
  const token = /^Bearer ([a-f0-9]{64})$/.exec(req.headers.authorization || '')?.[1];
  if (!token) return res.status(401).json({ error: 'No token' });
  const session = await db.prepare('SELECT user_id FROM sessions WHERE token = ? AND expires_at > CURRENT_TIMESTAMP').get(digest(token));
  if (!session) return res.status(401).json({ error: 'Invalid token' });
  req.userId = Number(session.user_id);
  req.token = token;
  next();
}

const moderation = await require('./server/moderation-pg')(app,db,auth);
privacy(app,db,auth,io,()=>broadcastPresence());
require('./server/identity')(app,db,auth);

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

// ============ ГРУППОВЫЕ ЧАТЫ ============

const MAX_GROUP_MEMBERS = 21;

async function isGroupMember(groupId, userId) {
  const row = await db.prepare('SELECT 1 FROM group_members WHERE group_id = ? AND user_id = ?').get(groupId, userId);
  return !!row;
}

app.post('/api/groups', auth, async (req, res)=> {
  const { name, memberIds } = req.body || {};
  const groupName = String(name || '').trim();
  if (!groupName) return res.status(400).json({ error: 'Введите название группы' });
  if (groupName.length > 40) return res.status(400).json({ error: 'Название не более 40 символов' });

  if (!Array.isArray(memberIds)) return res.status(400).json({ error: 'memberIds должен быть массивом' });

  const uniqueIds = [...new Set(
    memberIds
      .map(id => parseInt(id, 10))
      .filter(id => Number.isFinite(id) && id !== req.userId)
  )];

  if (uniqueIds.length === 0) return res.status(400).json({ error: 'Добавьте хотя бы одного участника' });
  if (uniqueIds.length + 1 > MAX_GROUP_MEMBERS) return res.status(400).json({ error: `Максимум ${MAX_GROUP_MEMBERS - 1} участников + вы` });

  const placeholders = uniqueIds.map(() => '?').join(',');
  const existing = await db.prepare(`SELECT id FROM users WHERE id IN (${placeholders})`).all(...uniqueIds);
  if (existing.length !== uniqueIds.length) return res.status(400).json({ error: 'Некоторые пользователи не найдены' });

  try {
    const groupId = await db.transaction(async()=>{
    const result = await db.prepare('INSERT INTO groups (name, creator_id) VALUES (?, ?)').run(groupName, req.userId);
    const groupId = Number(result.lastInsertRowid);

    const insertMember = await db.prepare('INSERT INTO group_members (group_id, user_id) VALUES (?, ?)');
    await insertMember.run(groupId, req.userId);
    for (const uid of uniqueIds) await insertMember.run(groupId, uid);
    return groupId;});

    for(const uid of [req.userId,...uniqueIds])io.to('user_'+uid).emit('group_sync',{groupId});
    res.json({ id: groupId, name: groupName, creatorId: req.userId, memberIds: [req.userId, ...uniqueIds] });
  } catch (e) {
    res.status(500).json({ error: 'Не удалось создать группу' });
  }
});

app.get('/api/groups', auth, async (req, res)=> {
  const groups = db.prepare(`
    SELECT 
      g.id, g.name, g.creator_id, g.created_at,
      (SELECT COUNT(*) FROM group_members WHERE group_id = g.id) AS members_count,
      (SELECT MAX(created_at) FROM group_messages WHERE group_id = g.id) AS last_message_time
    FROM groups g
    JOIN group_members gm ON gm.group_id = g.id
    WHERE gm.user_id = ?
    ORDER BY COALESCE((SELECT MAX(created_at) FROM group_messages WHERE group_id=g.id), g.created_at) DESC
  `).all(req.userId);

  res.json(toNumArr(groups).map(g => ({
    id: g.id,
    name: g.name,
    creatorId: g.creator_id,
    createdAt: g.created_at,
    membersCount: g.members_count,
    lastMessageTime: g.last_message_time
  })));
});

app.get('/api/groups/:id', auth, async (req, res)=> {
  const groupId = parseInt(req.params.id, 10);
  if (!await isGroupMember(groupId, req.userId)) return res.status(403).json({ error: 'Нет доступа' });

  const group = await db.prepare('SELECT id, name, creator_id, created_at FROM groups WHERE id = ?').get(groupId);
  if (!group) return res.status(404).json({ error: 'Группа не найдена' });

  const members = await db.prepare(`
    SELECT u.id, u.username, u.display_name
    FROM users u
    JOIN group_members gm ON gm.user_id = u.id
    WHERE gm.group_id = ?
    ORDER BY lower(u.display_name)
  `).all(groupId);

  res.json({
    id: Number(group.id),
    name: group.name,
    creatorId: Number(group.creator_id),
    createdAt: group.created_at,
    members: toNumArr(members).map(m => ({ id: m.id, username: m.username, displayName: m.display_name }))
  });
});

app.get('/api/groups/:id/messages', auth, async (req, res)=> {
  const groupId = parseInt(req.params.id, 10);
  if (!await isGroupMember(groupId, req.userId)) return res.status(403).json({ error: 'Нет доступа' });

  const msgs = await db.prepare(`
    SELECT 
      gm.id, gm.group_id, gm.sender_id, gm.text, gm.photo, gm.voice, gm.voice_duration, gm.created_at, gm.deleted_at, gm.edited_at,
      u.display_name AS sender_name
    FROM group_messages gm
    JOIN users u ON u.id = gm.sender_id
    WHERE gm.group_id = ?
    ORDER BY gm.id DESC LIMIT 200
  `).all(groupId);

  res.json(toNumArr(msgs).reverse());
});

app.patch('/api/groups/:id', auth, async (req,res)=>{
  const groupId=Number(req.params.id), name=req.body?.name;
  if(!Number.isSafeInteger(groupId)||groupId<1||typeof name!=='string'||!name.trim()||name.trim().length>40)return res.status(400).json({error:'Invalid group'});
  const g=await db.prepare('SELECT creator_id FROM groups WHERE id=?').get(groupId);
  if(!g||Number(g.creator_id)!==req.userId)return res.status(403).json({error:'No access'});
  await db.prepare('UPDATE groups SET name=? WHERE id=?').run(name.trim(),groupId);
  for(const u of await db.prepare('SELECT user_id FROM group_members WHERE group_id=?').all(groupId))io.to('user_'+u.user_id).emit('group_sync',{groupId});
  res.json({ok:true});
});

app.post('/api/groups/:id/members', auth, async (req, res)=> {
  const groupId = parseInt(req.params.id, 10);
  const { userId } = req.body || {};
  const newUserId = parseInt(userId, 10);

  const group = await db.prepare('SELECT creator_id FROM groups WHERE id = ?').get(groupId);
  if (!group) return res.status(404).json({ error: 'Группа не найдена' });
  if (Number(group.creator_id) !== req.userId) return res.status(403).json({ error: 'Только создатель может добавлять' });

  if (!Number.isFinite(newUserId)) return res.status(400).json({ error: 'Некорректный userId' });
  if (await isGroupMember(groupId, newUserId)) return res.status(400).json({ error: 'Уже в группе' });

  const user = await db.prepare('SELECT id FROM users WHERE id = ?').get(newUserId);
  if (!user) return res.status(404).json({ error: 'Пользователь не найден' });

  const count = await db.prepare('SELECT COUNT(*) AS c FROM group_members WHERE group_id = ?').get(groupId);
  if (Number(count.c) >= MAX_GROUP_MEMBERS) return res.status(400).json({ error: `Максимум ${MAX_GROUP_MEMBERS} участников` });

  await db.prepare('INSERT INTO group_members (group_id, user_id) VALUES (?, ?)').run(groupId, newUserId);
  for(const u of await db.prepare('SELECT user_id FROM group_members WHERE group_id=?').all(groupId))io.to('user_'+u.user_id).emit('group_sync',{groupId});
  res.json({ ok: true });
});

app.delete('/api/groups/:id/members/:userId', auth, async (req, res)=> {
  const groupId = parseInt(req.params.id, 10);
  const targetId = parseInt(req.params.userId, 10);

  const group = await db.prepare('SELECT creator_id FROM groups WHERE id = ?').get(groupId);
  if (!group) return res.status(404).json({ error: 'Группа не найдена' });

  const isCreator = Number(group.creator_id) === req.userId;
  const isSelf = targetId === req.userId;

  if (!isCreator && !isSelf) return res.status(403).json({ error: 'Нет прав' });
  if (!await isGroupMember(groupId, targetId)) return res.status(404).json({ error: 'Не участник' });

  if (isSelf && isCreator) return res.status(400).json({ error: 'Создатель не может выйти. Удалите группу.' });

  await db.prepare('DELETE FROM group_members WHERE group_id = ? AND user_id = ?').run(groupId, targetId);
  for(const uid of [targetId,...(await db.prepare('SELECT user_id FROM group_members WHERE group_id=?').all(groupId)).map(u=>u.user_id)])io.to('user_'+uid).emit('group_sync',{groupId});
  res.json({ ok: true });
});

app.delete('/api/groups/:id', auth, async (req, res)=> {
  const groupId = parseInt(req.params.id, 10);
  const group = await db.prepare('SELECT creator_id FROM groups WHERE id = ?').get(groupId);
  if (!group) return res.status(404).json({ error: 'Группа не найдена' });
  if (Number(group.creator_id) !== req.userId) return res.status(403).json({ error: 'Только создатель может удалить' });

  const formerMembers=await db.prepare('SELECT user_id FROM group_members WHERE group_id=?').all(groupId);
  await db.transaction(async()=>{
  await db.prepare('DELETE FROM group_messages WHERE group_id = ?').run(groupId);
  await db.prepare('DELETE FROM group_members WHERE group_id = ?').run(groupId);
  await db.prepare('DELETE FROM groups WHERE id = ?').run(groupId);
  });
  for(const u of formerMembers)io.to('user_'+u.user_id).emit('group_sync',{groupId});
  res.json({ ok: true });
});

const messaging = await require('./messaging-pg')(app, io, db, auth, validatePhoto, validateVoice, moderation);

// Socket.io
io.use((socket,next)=>{Promise.resolve().then(async()=>{
  const token = socket.handshake.auth?.token;
  if (typeof token !== 'string' || !/^[a-f0-9]{64}$/.test(token)) return next(new Error('Unauthorized'));
  const session = await db.prepare('SELECT user_id FROM sessions WHERE token = ? AND expires_at > CURRENT_TIMESTAMP').get(digest(token));
  if (!session) return next(new Error('Unauthorized'));
  socket.userId = Number(session.user_id);
  socket.data.sessionToken = token;
  next();
}).catch(()=>next(new Error('Unauthorized')));});

const onlineUsers = new Map();
let presenceQueue=Promise.resolve();
function broadcastPresence(){presenceQueue=presenceQueue.catch(()=>{}).then(async()=>{const r=await db.query('SELECT id FROM users WHERE presence_visible=true AND id=ANY($1::integer[])',[Array.from(onlineUsers.keys())]);io.emit('online',r.rows.map(x=>x.id).filter(id=>onlineUsers.has(id)));});return presenceQueue;}
const typingTimers = new Map();

io.on('connection', async (socket)=> {
  socket.join('user_' + socket.userId);
  socket.use((packet,next)=>{Promise.resolve().then(async()=>{
    if (!await db.prepare('SELECT 1 FROM sessions WHERE token = ? AND expires_at > CURRENT_TIMESTAMP').get(digest(socket.data.sessionToken))) { socket.disconnect(true); return; }
    next();
  }).catch(()=>socket.disconnect(true));});
  if (!onlineUsers.has(socket.userId)) onlineUsers.set(socket.userId, new Set());
  onlineUsers.get(socket.userId).add(socket.id);
  
  db.prepare('UPDATE users SET last_seen = CURRENT_TIMESTAMP WHERE id = ?').run(socket.userId).catch(()=>{});
  await broadcastPresence().catch(()=>{});

  const userGroups = []; // delivery uses authorized user rooms
  for (const g of userGroups) {
    socket.join('group_' + Number(g.group_id));
  }

  socket.on('join_group', safeSocket(socket,async (data)=> {
    const { groupId } = data || {};
    const gid = parseInt(groupId, 10);
    if (!Number.isFinite(gid)) return;
    if (await isGroupMember(gid, socket.userId)) socket.join('group_' + gid);
  }));

  socket.on('typing', safeSocket(socket,async (data)=> {
    const { to, isTyping } = data || {};
    if (!to) return;
    const recipient = Number(to);
    if (!Number.isSafeInteger(recipient) || !onlineUsers.has(recipient)) return;
    if(!(await db.query('SELECT presence_visible FROM users WHERE id=$1',[socket.userId])).rows[0]?.presence_visible)return;
    if(await moderation.blocked(socket.userId,recipient)||!moderation.allow('typing:'+socket.userId,120,60000))return;
    const receiverSocket = 'user_' + recipient;

    io.to(receiverSocket).emit('user_typing', { from: socket.userId, isTyping: !!isTyping });

    const key = socket.userId + ':' + to;
    if (typingTimers.has(key)) {
      clearTimeout(typingTimers.get(key));
      typingTimers.delete(key);
    }
    if (isTyping) {
      const timer = setTimeout(() => {
        io.to(receiverSocket).emit('user_typing', { from: socket.userId, isTyping: false });
        typingTimers.delete(key);
      }, 3000);
      typingTimers.set(key, timer);
    }
  }));

  // Личное сообщение
  socket.on('send_message', safeSocket(socket,async (data, callback)=> {
    const { to, text, photo, voice, voiceDuration } = data || {};
    const recipient = Number(to);
    if (!Number.isSafeInteger(recipient) || recipient < 1 || !await db.prepare('SELECT 1 FROM users WHERE id = ?').get(recipient)) return;
    if(await moderation.blocked(socket.userId,recipient)||!await moderation.canMessage(socket.userId,recipient)){if(typeof callback==='function')callback({error:'Conversation unavailable'});return;}

    if(!moderation.allow('send:'+socket.userId,60,60000))return;
    const textStr = typeof text === 'string' ? text.trim() : '';
    const pCheck = validatePhoto(photo);
    const vCheck = validateVoice(voice);
    if (!pCheck.ok || !vCheck.ok) return;
    if (!textStr && !pCheck.value && !vCheck.value) return;
    if (textStr.length > 5000) return;

    const dur = parseInt(voiceDuration, 10);
    const voiceDur = Number.isFinite(dur) && dur > 0 && dur <= 60 ? dur : 0;

    const result = await db.prepare(
      'INSERT INTO messages (sender_id, receiver_id, text, photo, voice, voice_duration) VALUES (?, ?, ?, ?, ?, ?)'
    ).run(socket.userId, recipient, textStr, pCheck.value, vCheck.value, voiceDur);

    const msg = toNum(await db.prepare('SELECT id, sender_id, receiver_id, text, photo, voice, voice_duration, created_at FROM messages WHERE id = ?').get(result.lastInsertRowid));

    if (recipient !== socket.userId) io.to('user_' + recipient).emit('new_message', msg);
    await messaging.legacy('direct', recipient, socket.userId, msg);
    if (typeof callback === 'function') callback(msg);
  }));

  // Групповое сообщение
  socket.on('send_group_message', safeSocket(socket,async (data, callback)=> {
    const { groupId, text, photo, voice, voiceDuration } = data || {};
    const gid = parseInt(groupId, 10);
    if (!Number.isFinite(gid)) return;
    if (!await isGroupMember(gid, socket.userId)) return;

    const textStr = typeof text === 'string' ? text.trim() : '';
    const pCheck = validatePhoto(photo);
    const vCheck = validateVoice(voice);
    if (!pCheck.ok || !vCheck.ok) return;
    if (!textStr && !pCheck.value && !vCheck.value) return;
    if (textStr.length > 5000) return;

    const dur = parseInt(voiceDuration, 10);
    const voiceDur = Number.isFinite(dur) && dur > 0 && dur <= 60 ? dur : 0;

    const result = await db.prepare(
      'INSERT INTO group_messages (group_id, sender_id, text, photo, voice, voice_duration) VALUES (?, ?, ?, ?, ?, ?)'
    ).run(gid, socket.userId, textStr, pCheck.value, vCheck.value, voiceDur);

    const row = await db.prepare(`
      SELECT gm.id, gm.group_id, gm.sender_id, gm.text, gm.photo, gm.voice, gm.voice_duration, gm.created_at, u.display_name AS sender_name
      FROM group_messages gm JOIN users u ON u.id = gm.sender_id
      WHERE gm.id = ?
    `).get(result.lastInsertRowid);
    const msg = toNum(row);

    const members = await db.prepare('SELECT user_id FROM group_members WHERE group_id = ? AND user_id != ?').all(gid, socket.userId);
    for (const member of members) io.to('user_' + Number(member.user_id)).emit('new_group_message', msg);
    await messaging.legacy('group', gid, socket.userId, msg);
    if (typeof callback === 'function') callback(msg);
  }));

  socket.on('disconnect', async () => {
    const connections = onlineUsers.get(socket.userId);
    connections?.delete(socket.id);
    if (connections?.size) return;
    onlineUsers.delete(socket.userId);

    for (const [key, timer] of typingTimers.entries()) {
      if (key.startsWith(socket.userId + ':')) {
        clearTimeout(timer);
        typingTimers.delete(key);
      }
    }
    
    await db.prepare('UPDATE users SET last_seen = CURRENT_TIMESTAMP WHERE id = ?').run(socket.userId);
    await broadcastPresence().catch(()=>{});
  });
});

app.use((err,req,res,next)=>{if(res.headersSent)return next(err);console.error('Request failed',err.code||err.name);res.status(err.status===400?400:500).json({error:'Request failed'});});
const PORT = process.env.PORT || 3000;
server.listen(PORT, () => {
  console.log(`SakhaChat running on http://localhost:${PORT}`);
});
}
start().catch(e=>{console.error('Startup failed',e.message);process.exit(1);});
