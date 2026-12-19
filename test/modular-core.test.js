const {test}=require('node:test');
const assert=require('node:assert/strict');
test('session repository uses parameter binding',async()=>{let args;const repo=require('../server/modules/auth/repository')({prepare:sql=>({get:token=>{args=[sql,token];return {user_id:1};}})});assert.equal((await repo.findSession('token')).user_id,1);assert.match(args[0],/token = \?/);assert.equal(args[1],'token');});
test('HTTP error middleware preserves payload-too-large status',()=>{let status;const res={status:n=>{status=n;return res;},json:()=>{}};require('../server/core/http-error')({status:413,name:'test'},null,res,()=>{});assert.equal(status,413);});
