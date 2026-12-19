'use strict';
module.exports=function moderation(app,db,auth){
 db.exec(`CREATE TABLE IF NOT EXISTS user_blocks (owner_id INTEGER NOT NULL REFERENCES users(id), target_id INTEGER NOT NULL REFERENCES users(id), PRIMARY KEY(owner_id,target_id), CHECK(owner_id<>target_id));
 CREATE TABLE IF NOT EXISTS reports (id INTEGER PRIMARY KEY AUTOINCREMENT, reporter_id INTEGER NOT NULL REFERENCES users(id), target_id INTEGER NOT NULL REFERENCES users(id), reason TEXT NOT NULL, created_at TEXT DEFAULT CURRENT_TIMESTAMP, CHECK(reporter_id<>target_id));`);
 const valid=v=>Number.isSafeInteger(Number(v))&&Number(v)>0;
 const exists=v=>valid(v)&&db.prepare('SELECT 1 FROM users WHERE id=?').get(Number(v));
 const blocked=(a,b)=>!!db.prepare('SELECT 1 FROM user_blocks WHERE (owner_id=? AND target_id=?) OR (owner_id=? AND target_id=?)').get(a,b,b,a);
 const buckets=new Map();
 function allow(key,limit,windowMs){const now=Date.now();let b=buckets.get(key);if(!b||b.until<=now){if(buckets.size>=50000)return false;b={count:0,until:now+windowMs};buckets.set(key,b);}return ++b.count<=limit;}
 const timer=setInterval(()=>{for(const [k,b] of buckets)if(b.until<=Date.now())buckets.delete(k);},60000);timer.unref();
 const limit=(scope,max,ms)=> (req,res,next)=>allow(scope+':'+(req.userId??req.ip),max,ms)?next():res.status(429).json({error:'Too many requests'});
 app.get('/api/blocks',auth,(req,res)=>res.json(db.prepare('SELECT target_id FROM user_blocks WHERE owner_id=?').all(req.userId)));
 app.put('/api/blocks/:id',auth,limit('blocks',30,60000),(req,res)=>{const target=Number(req.params.id);if(!exists(target)||target===req.userId)return res.status(400).json({error:'Invalid target'});db.prepare('INSERT INTO user_blocks(owner_id,target_id) VALUES(?,?) ON CONFLICT DO NOTHING').run(req.userId,target);res.json({ok:true});});
 app.delete('/api/blocks/:id',auth,(req,res)=>{if(!valid(req.params.id))return res.status(400).json({error:'Invalid target'});db.prepare('DELETE FROM user_blocks WHERE owner_id=? AND target_id=?').run(req.userId,Number(req.params.id));res.json({ok:true});});
 app.post('/api/reports',auth,limit('reports',5,3600000),(req,res)=>{const target=Number(req.body?.targetId),reason=req.body?.reason;if(!exists(target)||target===req.userId||typeof reason!=='string'||!reason.trim()||reason.length>1000)return res.status(400).json({error:'Invalid report'});db.prepare('INSERT INTO reports(reporter_id,target_id,reason) VALUES(?,?,?)').run(req.userId,target,reason.trim());res.status(201).json({ok:true});});
 return {blocked,allow,limit};
};
