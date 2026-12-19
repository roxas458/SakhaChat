const {test}=require('node:test');
const assert=require('node:assert/strict');
test('security compatibility exports preserve implementation identity',()=>{
 for(const name of ['privacy','identity','prekeys'])assert.equal(require('../server/'+name),require('../server/modules/security/'+name));
 assert.equal(require('../server/modules/security').digest,require('../server/privacy').digest);
});
