const express = require('express');
const wrap=fn=>(...args)=>Promise.resolve().then(()=>fn(...args)).catch(args[2]);
const http = require('http');
const { Server } = require('socket.io');
const {registerSecurity}=require('./server/modules/security');
const db = require('./server/pg-compat').create();
async function start(){
await db.initialize();

const app = express();
for(const method of ['get','post','put','patch','delete']){const original=app[method].bind(app);app[method]=(path,...handlers)=>original(path,...handlers.map(fn=>fn.constructor.name==='AsyncFunction'?wrap(fn):fn));}
const server = http.createServer(app);
const io = new Server(server);

app.disable('x-powered-by');
app.use('/api', async (req, res, next)=> { res.set('Cache-Control', 'no-store'); next(); });
app.use(express.json({ limit: '5mb' }));
app.get('/api/health', async (req, res)=> res.json({ ok: true, version: require('./package.json').version }));
app.use(express.static('public'));

const {validatePhoto,validateVoice}=require('./server/modules/media');
const auth=require('./server/modules/auth/middleware')(db);
const moderation=await require('./server/moderation-pg')(app,db,auth);
const messaging=await require('./messaging-pg')(app,io,db,auth,validatePhoto,validateVoice,moderation);
require('./server/modules/auth')({app,db,auth,io,moderation});
require('./server/modules/accounts')({app,db,auth,io,validatePhoto});
require('./server/modules/messaging')({app,db,auth,moderation,validatePhoto,validateVoice,messaging});
const {isGroupMember}=require('./server/modules/groups')({app,db,auth,io});
const {broadcastPresence}=require('./server/modules/presence')({io,db,moderation,messaging,isGroupMember,validatePhoto,validateVoice});
registerSecurity({app,db,auth,io,refreshPresence:broadcastPresence});
app.use((err,req,res,next)=>{if(res.headersSent)return next(err);console.error('Request failed',err.code||err.name);res.status(err.status===400?400:500).json({error:'Request failed'});});
const PORT = process.env.PORT || 3000;
server.listen(PORT, () => {
  console.log(`SakhaChat running on http://localhost:${PORT}`);
});
}
start().catch(e=>{console.error('Startup failed',e.message);process.exit(1);});
