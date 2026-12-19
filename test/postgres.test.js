'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const {createDatabase}=require('../server/postgres');
test('PostgreSQL schema, commit and rollback',{skip:!process.env.TEST_DATABASE_URL},async()=>{
 const db=createDatabase(process.env.TEST_DATABASE_URL);
 try{
 await db.initialize();
 const name='test_'+require('node:crypto').randomUUID();
 const id=await db.transaction(async()=>{const r=await db.query('INSERT INTO users(username,password,display_name) VALUES($1,$2,$3) RETURNING id',[name,'test-only','Test']);return r.rows[0].id;});
 await assert.rejects(db.transaction(async()=>{await db.query('UPDATE users SET display_name=$1 WHERE id=$2',['rollback',id]);throw new Error('rollback');}),/rollback/);
 assert.equal((await db.query('SELECT display_name FROM users WHERE id=$1',[id])).rows[0].display_name,'Test');
 await db.query('DELETE FROM users WHERE id=$1',[id]);
 }finally{await db.close();}
});
