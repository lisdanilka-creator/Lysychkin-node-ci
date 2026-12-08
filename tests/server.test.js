'use strict';

require('../build.js');
const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const { once } = require('node:events');
const { createServer } = require('../index.js');

let server;
let baseUrl;
before(async () => {
  server = createServer({ revision: 'test-commit' });
  server.listen(0, '127.0.0.1');
  await once(server, 'listening');
  baseUrl = `http://127.0.0.1:${server.address().port}`;
});
after(() => new Promise((resolve) => server.close(resolve)));

test('serves the built Ukrainian home page', async () => {
  const response = await fetch(baseUrl);
  assert.equal(response.status, 200);
  assert.match(response.headers.get('content-type'), /text\/html; charset=utf-8/);
  assert.match(await response.text(), /Hello CI/);
});

test('health endpoint identifies the deployed revision', async () => {
  const response = await fetch(`${baseUrl}/health`);
  assert.equal(response.status, 200);
  assert.deepEqual(await response.json(), { status: 'ok', revision: 'test-commit' });
  assert.equal(response.headers.get('cache-control'), 'no-store');
});

test('query strings do not break health checks', async () => {
  const response = await fetch(`${baseUrl}/health?probe=1`);
  assert.equal(response.status, 200);
  assert.equal((await response.json()).status, 'ok');
});

test('HEAD has the same content length without a response body', async () => {
  const response = await fetch(baseUrl, { method: 'HEAD' });
  assert.equal(response.status, 200);
  assert.ok(Number(response.headers.get('content-length')) > 0);
  assert.equal(await response.text(), '');
});

test('unknown and traversal paths return 404', async () => {
  for (const pathname of ['/missing', '/package.json', '/%2e%2e/.git/config']) {
    const response = await fetch(`${baseUrl}${pathname}`);
    assert.equal(response.status, 404);
  }
});

test('rejects unsupported HTTP methods', async () => {
  const response = await fetch(`${baseUrl}/health`, { method: 'POST', body: 'test' });
  assert.equal(response.status, 405);
  assert.equal(response.headers.get('allow'), 'GET, HEAD');
});
