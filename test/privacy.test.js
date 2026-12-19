const {test}=require('node:test');
const assert=require('node:assert/strict');
const {digest}=require('../server/privacy');
test('session token digest is deterministic and does not store raw token',()=>{const token=require('node:crypto').randomBytes(32).toString('hex');assert.match(digest(token),/^[a-f0-9]{64}$/);assert.notEqual(digest(token),token);assert.equal(digest(token),digest(token));assert.notEqual(digest(token),digest(token+'x'));});
