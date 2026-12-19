const {test}=require('node:test');
const assert=require('node:assert/strict');
const crypto=require('node:crypto');
const {verifyPrekey}=require('../server/prekeys');
test('prekey proof binds identifier and key',()=>{const {publicKey,privateKey}=crypto.generateKeyPairSync('ed25519');const signing=publicKey.export({format:'der',type:'spki'}).subarray(-32).toString('base64');const id=crypto.randomUUID(),key=crypto.randomBytes(32);const sig=crypto.sign(null,Buffer.concat([Buffer.from('SakhaChat experimental prekey v1\0'+id+'\0'),key]),privateKey).toString('base64');assert.equal(verifyPrekey(signing,id,key.toString('base64'),sig),true);assert.equal(verifyPrekey(signing,crypto.randomUUID(),key.toString('base64'),sig),false);});
