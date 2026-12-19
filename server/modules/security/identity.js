'use strict';
const crypto=require('node:crypto');
const uuid=x=>typeof x==='string'&&/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/.test(x);
const validKey=x=>typeof x==='string'&&/^[A-Za-z0-9+/]{43}=$/.test(x)&&Buffer.from(x,'base64').length===32;
function verify(signing,exchange,signature){
 if(!validKey(signing)||!validKey(exchange)||typeof signature!=='string'||!/^[A-Za-z0-9+/]{86}==$/.test(signature))return false;
 try{return crypto.verify(null,Buffer.concat([Buffer.from('SakhaChat device v1\0'),Buffer.from(exchange,'base64')]),crypto.createPublicKey({key:Buffer.concat([Buffer.from('302a300506032b6570032100','hex'),Buffer.from(signing,'base64')]),format:'der',type:'spki'}),Buffer.from(signature,'base64'));}catch{return false;}
}
module.exports=function identity(app,db,auth){
 app.post('/api/devices',auth,async(req,res)=>{
  const {signingKey,exchangeKey,signature}=req.body||{};
  if(!verify(signingKey,exchangeKey,signature))return res.status(400).json({error:'Invalid key proof'});
  const r=await db.query('INSERT INTO crypto_devices(user_id,signing_key,exchange_key,signature) VALUES($1,$2,$3,$4) ON CONFLICT(user_id,signing_key) DO NOTHING RETURNING id',[req.userId,signingKey,exchangeKey,signature]);
  if(!r.rowCount){const old=await db.query('SELECT id,exchange_key,revoked_at FROM crypto_devices WHERE user_id=$1 AND signing_key=$2',[req.userId,signingKey]);if(old.rows[0]?.revoked_at||old.rows[0]?.exchange_key!==exchangeKey)return res.status(409).json({error:'Device unavailable'});return res.json({id:old.rows[0].id});}
  res.status(201).json({id:r.rows[0].id});
 });
 app.get('/api/devices/:userId',auth,async(req,res)=>{
  const id=Number(req.params.userId);if(!Number.isSafeInteger(id)||id<1||id>2147483647)return res.status(400).json({error:'Invalid user'});
  const r=await db.query('SELECT id,signing_key,exchange_key,signature,created_at,confirmed_at FROM crypto_devices WHERE user_id=$1 AND revoked_at IS NULL AND (confirmed_at IS NOT NULL OR user_id=$2) ORDER BY id',[id,req.userId]);res.json(r.rows);
 });
 app.post('/api/devices/:id/confirm',auth,async(req,res)=>{
  if(!uuid(req.params.id))return res.status(400).json({error:'Invalid device'});
  const password=req.body?.password;if(typeof password!=='string'||Buffer.byteLength(password)>72)return res.status(400).json({error:'Invalid password'});
  const user=await db.query('SELECT password FROM users WHERE id=$1',[req.userId]);
  if(!user.rows[0]||!await require('bcryptjs').compare(password,user.rows[0].password))return res.status(403).json({error:'Confirmation failed'});
  const result=await db.query('UPDATE crypto_devices SET confirmed_at=COALESCE(confirmed_at,now()) WHERE id=$1 AND user_id=$2 AND revoked_at IS NULL',[req.params.id,req.userId]);res.status(result.rowCount?200:404).json({ok:!!result.rowCount});
 });
 app.delete('/api/devices/:id',auth,async(req,res)=>{
  if(!/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/.test(req.params.id))return res.status(400).json({error:'Invalid device'});
  const r=await db.query('UPDATE crypto_devices SET revoked_at=now() WHERE id=$1 AND user_id=$2 AND revoked_at IS NULL',[req.params.id,req.userId]);res.status(r.rowCount?200:404).json({ok:!!r.rowCount});
 });
};
module.exports.verify=verify;
