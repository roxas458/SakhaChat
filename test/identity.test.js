const {test}=require('node:test');
const assert=require('node:assert/strict');
const crypto=require('node:crypto');
const {verify}=require('../server/identity');
test('device key proof rejects tampering',()=>{const {publicKey,privateKey}=crypto.generateKeyPairSync('ed25519');const signing=publicKey.export({format:'der',type:'spki'}).subarray(-32).toString('base64');const exchange=crypto.randomBytes(32);const signature=crypto.sign(null,Buffer.concat([Buffer.from('SakhaChat device v1\0'),exchange]),privateKey).toString('base64');assert.equal(verify(signing,exchange.toString('base64'),signature),true);assert.equal(verify(signing,crypto.randomBytes(32).toString('base64'),signature),false);});
