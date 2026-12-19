'use strict';
const {toNum}=require('../../core/rows');
module.exports=function registerMessageHandlers({socket,io,db,moderation,messaging,isGroupMember,validatePhoto,validateVoice,safeSocket}){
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


};
