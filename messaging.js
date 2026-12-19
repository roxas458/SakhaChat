// Advanced messaging API. Legacy routes remain available.
module.exports = function registerMessaging(app, io, db, auth, validatePhoto, validateVoice, moderation) {
  const tables = { direct: 'messages', group: 'group_messages' };
  const id = v => typeof v === 'number' || typeof v === 'string' ? (/^[1-9][0-9]*$/.test(String(v)) && Number.isSafeInteger(Number(v)) ? Number(v) : null) : null;
  const fail = (status, message) => Object.assign(new Error(message), { status });
  const emojis = ['👍','❤️','😂','🔥','😮','😢','🎉','👎'];
  for (const table of Object.values(tables)) {
    const cols = new Set(db.prepare('PRAGMA table_info('+table+')').all().map(c=>c.name));
    for (const [name, type] of Object.entries({reply_to:'INTEGER',forwarded:'INTEGER NOT NULL DEFAULT 0',edited_at:'TEXT',deleted_at:'TEXT',pinned:'INTEGER NOT NULL DEFAULT 0'})) {
      if (!cols.has(name)) db.exec('ALTER TABLE '+table+' ADD COLUMN '+name+' '+type);
    }
  }
  db.exec(`
    CREATE INDEX IF NOT EXISTS idx_direct_cursor ON messages(sender_id,receiver_id,id);
    CREATE INDEX IF NOT EXISTS idx_group_cursor ON group_messages(group_id,id);
    CREATE TABLE IF NOT EXISTS message_reactions (
      kind TEXT NOT NULL, message_id INTEGER NOT NULL, user_id INTEGER NOT NULL REFERENCES users(id), emoji TEXT NOT NULL,
      PRIMARY KEY(kind,message_id,user_id)
    );
    CREATE TABLE IF NOT EXISTS message_receipts (
      kind TEXT NOT NULL, message_id INTEGER NOT NULL, user_id INTEGER NOT NULL REFERENCES users(id),
      delivered_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP, read_at TEXT,
      PRIMARY KEY(kind,message_id,user_id)
    );
    CREATE TRIGGER IF NOT EXISTS cleanup_direct_metadata AFTER DELETE ON messages BEGIN
      DELETE FROM message_reactions WHERE kind='direct' AND message_id=OLD.id;
      DELETE FROM message_receipts WHERE kind='direct' AND message_id=OLD.id;
    END;
    CREATE TRIGGER IF NOT EXISTS cleanup_group_metadata AFTER DELETE ON group_messages BEGIN
      DELETE FROM message_reactions WHERE kind='group' AND message_id=OLD.id;
      DELETE FROM message_receipts WHERE kind='group' AND message_id=OLD.id;
    END;
  `);
  function context(kind, target, user) {
    if (!Object.hasOwn(tables, kind) || !id(target)) throw fail(400,'Invalid conversation');
    target = id(target);
    if (kind === 'group') {
      const group = db.prepare('SELECT g.creator_id FROM groups g JOIN group_members m ON m.group_id=g.id WHERE g.id=? AND m.user_id=?').get(target,user);
      if (!group) throw fail(403,'Conversation unavailable');
      return { kind,target,user,table:tables[kind],where:'group_id=?',args:[target],canPin: Number(group.creator_id)===user };
    }
    if (!db.prepare('SELECT 1 FROM users WHERE id=?').get(target)) throw fail(404,'Conversation unavailable');
    return { kind,target,user,table:tables[kind],where:'((sender_id=? AND receiver_id=?) OR (sender_id=? AND receiver_id=?))',args:[user,target,target,user],canPin:true };
  }
  function recipients(c) {
    return c.kind==='group' ? db.prepare('SELECT user_id FROM group_members WHERE group_id=?').all(c.target).map(x=>Number(x.user_id)) : [...new Set([c.user,c.target])];
  }
  function get(c, messageId) {
    if (!id(messageId)) throw fail(400,'Invalid message');
    const m=db.prepare('SELECT * FROM '+c.table+' WHERE id=? AND '+c.where).get(id(messageId),...c.args);
    if (!m) throw fail(404,'Message unavailable');
    return m;
  }
  function view(c,m) {
    // Reply references never return content from outside the current conversation.
    let reply=null;
    if(m.reply_to && !m.deleted_at) {
      try {const x=get(c,m.reply_to);if(!x.deleted_at)reply={id:x.id,text:x.text.slice(0,200),sender_id:x.sender_id};} catch {}
    }
    const reactions=m.deleted_at?[]:db.prepare('SELECT emoji, COUNT(*) AS count, MAX(user_id=?) AS mine FROM message_reactions WHERE kind=? AND message_id=? GROUP BY emoji').all(c.user,c.kind,m.id);
    // Only the author sees individual receipt information; removed group members are excluded.
    const receipts=Number(m.sender_id)===c.user && !m.deleted_at ? db.prepare('SELECT user_id,delivered_at,read_at FROM message_receipts WHERE kind=? AND message_id=?').all(c.kind,m.id).filter(x=>recipients(c).includes(Number(x.user_id))) : [];
    const { delivered, is_read, ...safe }=m;
    return {...safe,reply,reactions,receipts,sender_name:db.prepare('SELECT display_name FROM users WHERE id=?').get(m.sender_id)?.display_name||''};
  }
  function notify(c,m,event='changed',legacy=false) {
    for(const user of recipients(c)) {
      const target=c.kind==='group'?c.target:(user===c.user?c.target:c.user);
      io.to('user_'+user).emit('message_sync',{kind:c.kind,target,id:m.id,event});
      if(legacy && user!==c.user) io.to('user_'+user).emit(c.kind==='group'?'new_group_message':'new_message', {...m,sender_name:db.prepare('SELECT display_name FROM users WHERE id=?').get(m.sender_id)?.display_name||''});
    }
  }
  function route(fn) {return (req,res,next)=>{try {fn(req,res,context(req.params.kind,req.params.target,req.userId));}catch(e){if(e.status)return res.status(e.status).json({error:e.message});next(e);}};}
  const path='/api/v2/chats/:kind/:target/messages';
  app.get(path,auth,route((req,res,c)=>{
    const limit=req.query.limit===undefined?40:id(req.query.limit);
    const before=req.query.before===undefined?null:id(req.query.before);
    const q=req.query.q===undefined?'':req.query.q;
    if(!limit||limit>100||(req.query.before!==undefined&&!before)||typeof q!=='string'||q.length>200)throw fail(400,'Invalid query');
    const clauses=[c.where], args=[...c.args];
    if(before){clauses.push('id<?');args.push(before);}
    if(q){clauses.push('deleted_at IS NULL AND instr(lower(text),lower(?))>0');args.push(q);}
    if(req.query.pinned==='1')clauses.push('pinned=1 AND deleted_at IS NULL');
    const rows=db.prepare('SELECT * FROM '+c.table+' WHERE '+clauses.join(' AND ')+' ORDER BY id DESC LIMIT ?').all(...args,limit+1);
    const hasMore=rows.length>limit; if(hasMore)rows.pop();
    res.json({messages:rows.reverse().map(m=>view(c,m)),hasMore});
  }));
  app.post(path,auth,moderation.limit('send',60,60000),route((req,res,c)=>{
    if(c.kind==='direct'&&moderation.blocked(c.user,c.target))throw fail(403,'Conversation unavailable');
    const b=req.body||{};
    let text=typeof b.text==='string'?b.text.trim():'', photo=b.photo, voice=b.voice, duration=b.voiceDuration, forwarded=0;
    if(b.forward){
      const source=context(b.forward.kind,b.forward.target,c.user), original=get(source,b.forward.id);
      if(original.deleted_at)throw fail(404,'Message unavailable');
      ({text,photo,voice,voice_duration:duration}=original);forwarded=1;
    }
    const p=validatePhoto(photo),v=validateVoice(voice);
    if(!p.ok||!v.ok||text.length>5000||(!text&&!p.value&&!v.value))throw fail(400,'Invalid message');
    let reply=null;
    if(b.replyTo!==undefined&&b.replyTo!==null){const x=get(c,b.replyTo);if(x.deleted_at)throw fail(400,'Reply unavailable');reply=x.id;}
    const dur=Number.isInteger(Number(duration))&&Number(duration)>0&&Number(duration)<=60?Number(duration):0;
    const cols=c.kind==='group'?'group_id,sender_id':'receiver_id,sender_id';
    const result=db.prepare('INSERT INTO '+c.table+' ('+cols+',text,photo,voice,voice_duration,reply_to,forwarded) VALUES (?,?,?,?,?,?,?,?)').run(c.target,c.user,text,p.value,v.value,dur,reply,forwarded);
    const m=get(c,Number(result.lastInsertRowid));notify(c,m,'created',true);res.status(201).json(view(c,m));
  }));
  app.patch(path+'/:mid',auth,route((req,res,c)=>{
    const m=get(c,req.params.mid),text=req.body?.text;
    if(Number(m.sender_id)!==c.user)throw fail(403,'Only author may edit');
    if(m.deleted_at||typeof text!=='string'||text.trim().length>5000||(!text.trim()&&!m.photo&&!m.voice))throw fail(400,'Invalid edit');
    db.prepare('UPDATE '+c.table+' SET text=?,edited_at=CURRENT_TIMESTAMP WHERE id=?').run(text.trim(),m.id);
    const x=get(c,m.id);notify(c,x);res.json(view(c,x));
  }));
  app.delete(path+'/:mid',auth,route((req,res,c)=>{
    const m=get(c,req.params.mid);
    if(Number(m.sender_id)!==c.user)throw fail(403,'Only author may delete');
    db.prepare("UPDATE "+c.table+" SET text='',photo='',voice='',voice_duration=0,reply_to=NULL,deleted_at=CURRENT_TIMESTAMP,pinned=0 WHERE id=? AND deleted_at IS NULL").run(m.id);
    db.prepare('DELETE FROM message_reactions WHERE kind=? AND message_id=?').run(c.kind,m.id);
    db.prepare('DELETE FROM message_receipts WHERE kind=? AND message_id=?').run(c.kind,m.id);
    notify(c,m,'deleted');res.json({ok:true});
  }));
  app.put(path+'/:mid/reaction',auth,route((req,res,c)=>{
    const m=get(c,req.params.mid), emoji=req.body?.emoji;
    if(m.deleted_at||!(emoji===null||emojis.includes(emoji)))throw fail(400,'Invalid reaction');
    if(emoji===null)db.prepare('DELETE FROM message_reactions WHERE kind=? AND message_id=? AND user_id=?').run(c.kind,m.id,c.user);
    else db.prepare('INSERT INTO message_reactions(kind,message_id,user_id,emoji) VALUES(?,?,?,?) ON CONFLICT(kind,message_id,user_id) DO UPDATE SET emoji=excluded.emoji').run(c.kind,m.id,c.user,emoji);
    notify(c,m);res.json(view(c,m));
  }));
  app.put(path+'/:mid/pin',auth,route((req,res,c)=>{
    const m=get(c,req.params.mid);
    if(!c.canPin)throw fail(403,'Only group creator may pin');
    if(m.deleted_at||typeof req.body?.pinned!=='boolean')throw fail(400,'Invalid pin');
    db.prepare('UPDATE '+c.table+' SET pinned=? WHERE id=?').run(req.body.pinned?1:0,m.id);
    const x=get(c,m.id);notify(c,x);res.json(view(c,x));
  }));
  app.put(path+'/:mid/receipt',auth,route((req,res,c)=>{
    const m=get(c,req.params.mid),read=req.body?.read;
    if(m.deleted_at||Number(m.sender_id)===c.user||typeof read!=='boolean')throw fail(400,'Invalid receipt');
    const prior=db.prepare('SELECT read_at FROM message_receipts WHERE kind=? AND message_id=? AND user_id=?').get(c.kind,m.id,c.user);
    if(!prior||(read&&!prior.read_at)){
      db.prepare('INSERT INTO message_receipts(kind,message_id,user_id,read_at) VALUES(?,?,?,CASE WHEN ?=1 THEN CURRENT_TIMESTAMP END) ON CONFLICT(kind,message_id,user_id) DO UPDATE SET read_at=COALESCE(message_receipts.read_at,excluded.read_at)').run(c.kind,m.id,c.user,read?1:0);
      // Do not broadcast receipts back to every recipient.
      io.to('user_'+m.sender_id).emit('message_sync',{kind:c.kind,target:c.kind==='group'?c.target:c.user,id:m.id,event:'receipt'});
    }
    res.json({ok:true});
  }));
  return { legacy(kind,target,user,m) {notify(context(kind,target,user),m,'created');} };
};
