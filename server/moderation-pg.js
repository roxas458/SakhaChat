'use strict';
module.exports=async function moderation(app,db,auth){

 const valid=v=>Number.isSafeInteger(Number(v))&&Number(v)>0;
 const exists=async v=>valid(v)&&await db.prepare('SELECT 1 FROM users WHERE id=?').get(Number(v));
 const blocked=async (a,b)=>!!await db.prepare('SELECT 1 FROM user_blocks WHERE (owner_id=? AND target_id=?) OR (owner_id=? AND target_id=?)').get(a,b,b,a);
 const buckets=new Map();
 function allow(key,limit,windowMs){const now=Date.now();let b=buckets.get(key);if(!b||b.until<=now){if(buckets.size>=50000)return false;b={count:0,until:now+windowMs};buckets.set(key,b);}return ++b.count<=limit;}
 const timer=setInterval(()=>{for(const [k,b] of buckets)if(b.until<=Date.now())buckets.delete(k);},60000);timer.unref();
 const limit=(scope,max,ms)=> (req,res,next)=>allow(scope+':'+(req.userId??req.ip),max,ms)?next():res.status(429).json({error:'Too many requests'});
 app.get('/api/blocks',auth,async (req,res)=>res.json(await db.prepare('SELECT b.target_id,u.display_name,u.username FROM user_blocks b JOIN users u ON u.id=b.target_id WHERE b.owner_id=?').all(req.userId)));
 app.put('/api/blocks/:id',auth,limit('blocks',30,60000),async (req,res)=>{const target=Number(req.params.id);if(!await exists(target)||target===req.userId)return res.status(400).json({error:'Invalid target'});await db.prepare('INSERT INTO user_blocks(owner_id,target_id) VALUES(?,?) ON CONFLICT DO NOTHING').run(req.userId,target);res.json({ok:true});});
 app.delete('/api/blocks/:id',auth,async (req,res)=>{if(!valid(req.params.id))return res.status(400).json({error:'Invalid target'});await db.prepare('DELETE FROM user_blocks WHERE owner_id=? AND target_id=?').run(req.userId,Number(req.params.id));res.json({ok:true});});
 app.post('/api/reports',auth,limit('reports',5,3600000),async (req,res)=>{const target=Number(req.body?.targetId),reason=req.body?.reason;if(!await exists(target)||target===req.userId||typeof reason!=='string'||!reason.trim()||reason.length>1000)return res.status(400).json({error:'Invalid report'});await db.prepare('INSERT INTO reports(reporter_id,target_id,reason) VALUES(?,?,?)').run(req.userId,target,reason.trim());res.status(201).json({ok:true});});
 const canMessage=async(a,b)=>{if(a===b)return true;const r=await db.query('SELECT allow_new_messages OR EXISTS(SELECT 1 FROM messages WHERE sender_id=$1 AND receiver_id=$2 AND deleted_at IS NULL) AS allowed FROM users WHERE id=$1',[b,a]);return r.rows[0]?.allowed===true;};
 return {blocked,allow,limit,canMessage};
};
