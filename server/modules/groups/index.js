'use strict';
const {toNumArr}=require('../../core/rows');
module.exports=function register({app,db,auth,io}){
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
  const groups = await db.prepare(`
    SELECT 
      g.id, g.name, g.creator_id, g.created_at,
      (SELECT COUNT(*)::int FROM group_members WHERE group_id = g.id) AS members_count,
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


return {isGroupMember};
};
