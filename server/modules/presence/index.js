'use strict';
const {digest}=require('../security');const registerMessageHandlers=require('../messaging/socket');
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
  void broadcastPresence().catch(()=>{});

  const userGroups = []; // delivery uses authorized user rooms
  for (const g of userGroups) {
    socket.join('group_' + Number(g.group_id));
  }

  socket.on('join_group', safeSocket(socket,async (data)=> {
    const { groupId } = data || {};
    if (typeof groupId !== 'number' && typeof groupId !== 'string') return;
    if (typeof groupId === 'string' && !/^[1-9]\d*$/.test(groupId)) return;
    const gid = Number(groupId);
    if (!Number.isSafeInteger(gid) || gid <= 0) return;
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

    const key = socket.userId + ':' + recipient;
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

  registerMessageHandlers({socket,io,db,moderation,messaging,isGroupMember,validatePhoto,validateVoice,safeSocket});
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
    
    await db.prepare('UPDATE users SET last_seen = CURRENT_TIMESTAMP WHERE id = ?').run(socket.userId).catch(()=>{});
    await broadcastPresence().catch(()=>{});
  });
});


return {broadcastPresence};
};
