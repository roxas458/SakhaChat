'use strict';
const crypto=require('node:crypto');
const digest=token=>crypto.createHash('sha256').update(token).digest('hex');
module.exports=function privacy(app,db,auth,io,refreshPresence){
 app.get('/api/sessions',auth,async(req,res)=>{
  const rows=await db.query('SELECT session_id,created_at,expires_at,token FROM sessions WHERE user_id=$1 AND expires_at>now() ORDER BY created_at DESC',[req.userId]);
  res.json(rows.rows.map(x=>({id:x.session_id,createdAt:x.created_at,expiresAt:x.expires_at,current:x.token===digest(req.token)})));
 });
 app.delete('/api/sessions/:id',auth,async(req,res)=>{
  if(!/^[a-f0-9-]{36}$/.test(req.params.id))return res.status(400).json({error:'Invalid session'});
  const result=await db.query('DELETE FROM sessions WHERE user_id=$1 AND session_id=$2 RETURNING token',[req.userId,req.params.id]);
  if(!result.rowCount)return res.status(404).json({error:'Session unavailable'});
  for(const socket of io.sockets.sockets.values())if(digest(socket.data.sessionToken||'')===result.rows[0].token)socket.disconnect(true);
  res.json({ok:true});
 });
 app.get('/api/privacy',auth,async(req,res)=>{const r=await db.query('SELECT profile_visible,allow_new_messages,presence_visible FROM users WHERE id=$1',[req.userId]);res.json(r.rows[0]);});
 app.put('/api/privacy',auth,async(req,res)=>{
  const {profile_visible,allow_new_messages,presence_visible}=req.body||{};
  if(typeof profile_visible!=='boolean'||typeof allow_new_messages!=='boolean'||(presence_visible!==undefined&&typeof presence_visible!=='boolean'))return res.status(400).json({error:'Invalid privacy settings'});
  await db.query('UPDATE users SET profile_visible=$1,allow_new_messages=$2,presence_visible=COALESCE($3,presence_visible) WHERE id=$4',[profile_visible,allow_new_messages,presence_visible??null,req.userId]);res.json({ok:true});
 });
};
module.exports.digest=digest;
