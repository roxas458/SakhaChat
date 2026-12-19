'use strict';
const {Pool}=require('pg');
const {AsyncLocalStorage}=require('node:async_hooks');
const fs=require('node:fs/promises');
const path=require('node:path');
function createDatabase(connectionString=process.env.DATABASE_URL){
 if(!connectionString)throw new Error('DATABASE_URL is required');
 const pool=new Pool({connectionString,max:10,connectionTimeoutMillis:5000,idleTimeoutMillis:30000});
 const context=new AsyncLocalStorage();
 pool.on('error',()=>console.error('Idle PostgreSQL connection failed'));
 const query=(sql,args=[]) => (context.getStore()||pool).query(sql,args);
 async function transaction(fn){
  if(context.getStore())throw new Error('Nested transaction unsupported');
  const client=await pool.connect();
  try{await client.query('BEGIN');const value=await context.run(client,fn);await client.query('COMMIT');return value;}
  catch(e){await client.query('ROLLBACK');throw e;}finally{client.release();}
 }
 async function initialize(){const sql=await fs.readFile(path.join(__dirname,'../db/postgres/001_initial.sql'),'utf8');const client=await pool.connect();try{await client.query('SELECT pg_advisory_lock(19370617)');await client.query(sql);}catch(e){await client.query('ROLLBACK');throw e;}finally{try{await client.query('SELECT pg_advisory_unlock(19370617)');}finally{client.release();}}}
 return {query,transaction,initialize,close:()=>pool.end()};
}
module.exports={createDatabase};
