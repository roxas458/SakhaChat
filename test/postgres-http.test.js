const {test}=require('node:test');
const assert=require('node:assert/strict');
const {spawn}=require('node:child_process');
const {randomUUID}=require('node:crypto');
test('PostgreSQL HTTP registration, messaging, blocking and logout',{skip:!process.env.TEST_DATABASE_URL,timeout:30000},async()=>{
 const base='http://127.0.0.1:39123';
 const child=spawn(process.execPath,['server-pg.js'],{env:{...process.env,DATABASE_URL:process.env.TEST_DATABASE_URL,PORT:'39123'},stdio:'inherit'});
 try{
 let ready=false;for(let i=0;i<80;i++){try{ready=(await fetch(base+'/api/health')).ok;if(ready)break;}catch{}await new Promise(r=>setTimeout(r,250));}assert.ok(ready);
 const call=async(path,method='GET',body,token)=>{const r=await fetch(base+path,{method,headers:{'Content-Type':'application/json',...(token?{Authorization:'Bearer '+token}:{})},body:body===undefined?undefined:JSON.stringify(body)});return {status:r.status,data:await r.json()};};
 const register=async()=>{const r=await call('/api/register','POST',{username:randomUUID(),password:'test-password',displayName:'Test'});assert.equal(r.status,200);return r.data;};
 const a=await register(),b=await register();const path='/api/v2/chats/direct/'+b.user.id+'/messages';
 assert.equal((await call(path,'POST',{text:'hello'},a.token)).status,201);
 assert.equal((await call(path,'GET',undefined,a.token)).data.messages.length,1);
 assert.equal((await call('/api/blocks/'+a.user.id,'PUT',{},b.token)).status,200);
 assert.equal((await call(path,'POST',{text:'blocked'},a.token)).status,403);
 assert.equal((await call('/api/logout','POST',{},a.token)).status,200);
 assert.equal((await call('/api/me','GET',undefined,a.token)).status,401);
 }finally{child.kill();}
});
