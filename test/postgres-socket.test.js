const {test}=require('node:test');
const assert=require('node:assert/strict');
const {spawn}=require('node:child_process');
const {io}=require('socket.io-client');
const {randomUUID}=require('node:crypto');
test('PostgreSQL socket delivery and idempotent REST sends',{skip:!process.env.TEST_DATABASE_URL,timeout:30000},async()=>{
 const origin='http://127.0.0.1:39124';
 const child=spawn(process.execPath,['server-pg.js'],{env:{...process.env,DATABASE_URL:process.env.TEST_DATABASE_URL,PORT:'39124'},stdio:'inherit'});
 let socket;
 try{
 let ready=false;for(let i=0;i<80;i++){try{ready=(await fetch(origin+'/api/health')).ok;if(ready)break;}catch{}await new Promise(r=>setTimeout(r,250));}assert.ok(ready);
 const call=async(path,body,token)=>{const r=await fetch(origin+path,{method:'POST',headers:{'Content-Type':'application/json',...(token?{Authorization:'Bearer '+token}:{})},body:JSON.stringify(body)});return {status:r.status,data:await r.json()};};
 const reg=async()=>{const r=await call('/api/register',{username:randomUUID(),password:'test-password',displayName:'Test'});assert.equal(r.status,200);return r.data;};
 const a=await reg(),b=await reg();
 socket=io(origin,{auth:{token:b.token},transports:['websocket'],reconnection:false});
 await new Promise((resolve,reject)=>{socket.once('connect',resolve);socket.once('connect_error',reject);});
 const event=new Promise(resolve=>socket.once('message_sync',resolve));
 const path='/api/v2/chats/direct/'+b.user.id+'/messages',body={text:'socket test',clientId:randomUUID()};
 const first=await call(path,body,a.token);assert.equal(first.status,201);assert.equal((await event).id,first.data.id);
 const second=await call(path,body,a.token);assert.equal(second.status,200);assert.equal(second.data.id,first.data.id);
 }finally{socket?.disconnect();child.kill();}
});
