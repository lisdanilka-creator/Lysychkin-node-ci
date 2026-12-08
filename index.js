'use strict';

const http = require('node:http');
const fs = require('node:fs');
const path = require('node:path');

function createServer({ revision = process.env.APP_REVISION || 'local' } = {}) {
  const page = fs.readFileSync(path.join(__dirname, 'dist', 'index.html'));
  return http.createServer((request, response) => {
    response.setHeader('X-Content-Type-Options', 'nosniff');
    if (request.method !== 'GET' && request.method !== 'HEAD') {
      response.writeHead(405, { Allow: 'GET, HEAD' });
      response.end();
      return;
    }
    const pathname = request.url.split('?')[0];
    let body;
    if (pathname === '/' || pathname === '/index.html') {
      response.setHeader('Content-Type', 'text/html; charset=utf-8');
      body = page;
    } else if (pathname === '/health') {
      response.setHeader('Content-Type', 'application/json; charset=utf-8');
      response.setHeader('Cache-Control', 'no-store');
      body = JSON.stringify({ status: 'ok', revision });
    } else {
      response.writeHead(404, { 'Content-Type': 'text/plain; charset=utf-8' });
      response.end(request.method === 'HEAD' ? undefined : 'Not found\n');
      return;
    }
    response.setHeader('Content-Length', Buffer.byteLength(body));
    response.writeHead(200);
    response.end(request.method === 'HEAD' ? undefined : body);
  });
}

if (require.main === module) {
  const port = Number(process.env.PORT || 3000);
  if (!Number.isInteger(port) || port < 1 || port > 65535) {
    throw new Error('PORT must be an integer between 1 and 65535');
  }
  const server = createServer();
  server.listen(port, '0.0.0.0', () => console.log(`Listening on port ${port}`));
  const shutdown = () => {
    server.close(() => process.exit(0));
    setTimeout(() => process.exit(1), 8000).unref();
  };
  process.on('SIGTERM', shutdown);
  process.on('SIGINT', shutdown);
}

module.exports = { createServer };
