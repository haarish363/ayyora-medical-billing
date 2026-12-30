'use strict';

// Local development API server. It runs the exact same Netlify function
// handler from netlify/functions/api.js on a plain Node HTTP server, so the
// phone/desktop app can talk to it without deploying anything.
//
// Usage:
//   node scripts/local-api.js
//
// Then run the app with:
//   flutter run -d windows --dart-define=API_BASE_URL=http://127.0.0.1:8899/api
// or on a USB phone after `adb reverse tcp:8899 tcp:8899`:
//   flutter run -d V2401 --dart-define=API_BASE_URL=http://127.0.0.1:8899/api
// or over Wi-Fi using the LAN URL printed below.

const fs = require('fs');
const http = require('http');
const os = require('os');
const path = require('path');

const envPath = path.join(__dirname, '..', '.env');
if (fs.existsSync(envPath)) {
  for (const line of fs.readFileSync(envPath, 'utf8').split(/\r?\n/)) {
    const trimmed = line.trim();
    if (!trimmed || trimmed.startsWith('#')) continue;
    const eq = trimmed.indexOf('=');
    if (eq <= 0) continue;
    const key = trimmed.slice(0, eq).trim();
    let value = trimmed.slice(eq + 1).trim();
    if (
      (value.startsWith('"') && value.endsWith('"')) ||
      (value.startsWith("'") && value.endsWith("'"))
    ) {
      value = value.slice(1, -1);
    }
    if (!(key in process.env)) process.env[key] = value;
  }
}

const { handler } = require('../netlify/functions/api.js');
const PORT = Number(process.env.PORT) || 8899;

const server = http.createServer(async (req, res) => {
  const chunks = [];
  for await (const chunk of req) chunks.push(chunk);
  const body = Buffer.concat(chunks).toString('utf8');
  const url = new URL(req.url, 'http://localhost');
  const event = {
    httpMethod: req.method,
    path: url.pathname,
    headers: req.headers,
    queryStringParameters: Object.fromEntries(url.searchParams.entries()),
    body: body || null,
    isBase64Encoded: false,
  };
  try {
    const result = await handler(event, {});
    res.statusCode = result.statusCode;
    for (const [key, value] of Object.entries(result.headers || {})) {
      res.setHeader(key, value);
    }
    res.end(result.body || '');
  } catch (error) {
    res.statusCode = 500;
    res.setHeader('content-type', 'application/json');
    res.end(JSON.stringify({ error: error.message }));
  }
});

server.listen(PORT, '0.0.0.0', () => {
  console.log(`Ayyora API running on port ${PORT}`);
  console.log(`  On this PC:  http://127.0.0.1:${PORT}/api/health`);
  for (const list of Object.values(os.networkInterfaces())) {
    for (const net of list || []) {
      if (net.family === 'IPv4' && !net.internal) {
        console.log(`  From phone:  http://${net.address}:${PORT}/api`);
      }
    }
  }
  console.log(
    `  USB phone:   adb reverse tcp:${PORT} tcp:${PORT}  then use http://127.0.0.1:${PORT}/api`,
  );
});
