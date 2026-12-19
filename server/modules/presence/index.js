'use strict';
const {digest}=require('../security');const {toNum}=require('../../core/rows');
const safeSocket=(socket,fn)=>(...args)=>Promise.resolve().then(()=>fn(...args)).catch(()=>{const ack=args.at(-1);if(typeof ack==='function')ack({error:'Request failed'});else socket.disconnect(true);});
module.exports=function register({io,db,moderation,messaging,isGroupMember,validatePhoto,validateVoice}){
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


return {broadcastPresence};
};
