const crypto=require('node:crypto');
function verifyPrekey(signing,id,key,signature){
 if(!/^[a-f0-9-]{36}$/.test(id)||typeof key!=='string'||!/^[A-Za-z0-9+/]{43}=$/.test(key)||typeof signature!=='string'||!/^[A-Za-z0-9+/]{86}==$/.test(signature))return false;
 try{return crypto.verify(null,Buffer.concat([Buffer.from('SakhaChat experimental prekey v1\0'+id+'\0'),Buffer.from(key,'base64')]),crypto.createPublicKey({key:Buffer.concat([Buffer.from('302a300506032b6570032100','hex'),Buffer.from(signing,'base64')]),format:'der',type:'spki'}),Buffer.from(signature,'base64'));}catch{return false;}
}
async function claim(db,device){
 return db.transaction(async()=>{
 const r=await db.query('SELECT id FROM crypto_devices WHERE id=$1 AND confirmed_at IS NOT NULL AND revoked_at IS NULL FOR UPDATE',[device]);
 if(!r.rowCount)return null;
 const result=await db.query('UPDATE crypto_prekeys SET consumed_at=now() WHERE id=(SELECT id FROM crypto_prekeys WHERE device_id=$1 AND consumed_at IS NULL ORDER BY id LIMIT 1 FOR UPDATE SKIP LOCKED) RETURNING id,public_key,signature',[device]);
 return result.rows[0]||null;
 });
}
module.exports={verifyPrekey,claim};
