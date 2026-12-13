const { test } = require('node:test');
const assert = require('node:assert/strict');
const { spawn } = require('node:child_process');
const { mkdtemp, rm } = require('node:fs/promises');
const { tmpdir } = require('node:os');
const { join } = require('node:path');
const net = require('node:net');
const { once } = require('node:events');

test('HTTP smoke: health, auth, saved messages, group isolation and logout', async t => {
  const temp = await mkdtemp(join(tmpdir(), 'sakhachat-'));
  const listener = net.createServer();
  listener.listen(0, '127.0.0.1');
  await once(listener, 'listening');
  const port = listener.address().port;
  await new Promise(resolve => listener.close(resolve));
  const child = spawn(process.execPath, ['--experimental-sqlite', 'server.js'], {
    env: { ...process.env, PORT: String(port), DATABASE_PATH: join(temp, 'test.db') },
    stdio: 'ignore'
  });
  const exited = new Promise(resolve => child.once('close', resolve));
  t.after(async () => { child.kill(); await exited; await rm(temp, { recursive: true, force: true }); });
  const origin = 'http://127.0.0.1:' + port;
  const call = (path, method = 'GET', body, token) => fetch(origin + path, {
    method,
    headers: { ...(body !== undefined ? { 'Content-Type': 'application/json' } : {}), ...(token ? { Authorization: 'Bearer ' + token } : {}) },
    ...(body !== undefined ? { body: JSON.stringify(body) } : {})
  });
  let ready = false;
  for (let i = 0; i < 80; i++) {
    try { if ((await call('/api/health')).ok) { ready = true; break; } } catch {}
    await new Promise(resolve => setTimeout(resolve, 100));
  }
  assert.ok(ready, 'server started');
  assert.equal((await call('/api/me')).status, 401);
  assert.equal((await call('/api/register', 'POST', {username:'weak',password:'1234',displayName:'Weak'})).status, 400);
  const register = async name => {
    const response = await call('/api/register', 'POST', {username:name,password:'test-password-123',displayName:name});
    assert.equal(response.status, 200);
    return response.json();
  };
  const alice = await register('alice');
  const bob = await register('bob');
  const outsider = await register('outsider');
  assert.equal((await call('/api/messages', 'POST', {text:'test'}, alice.token)).status, 200);
  const saved = await (await call('/api/saved-messages', 'GET', undefined, alice.token)).json();
  assert.equal(saved[0].text, 'test');
  const g = await call('/api/groups', 'POST', {name:'Test',memberIds:[bob.user.id]}, alice.token);
  assert.equal(g.status, 200);
  const group = await g.json();
  assert.equal((await call('/api/groups/' + group.id + '/messages', 'GET', undefined, bob.token)).status, 200);
  assert.equal((await call('/api/groups/' + group.id + '/messages', 'GET', undefined, outsider.token)).status, 403);
  assert.equal((await call('/api/logout', 'POST', {}, alice.token)).status, 200);
  assert.equal((await call('/api/me', 'GET', undefined, alice.token)).status, 401);
});
