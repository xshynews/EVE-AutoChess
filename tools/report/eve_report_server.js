// EVE 自走棋 · 诊断上报接收端（Node 版，部署到 VPS 用）
//
// 用法：  node eve_report_server.js [port]        （默认 27102）
//        PORT=27102 OUT_DIR=/var/lib/eve-reports node eve_report_server.js
//
// 职责单一：**收 POST /report 的 JSON，落盘一个文件，回 ok**。
//   · 不解析游戏数据、不做统计、不返回任何内容给客户端（避免变成可读接口）
//   · 只监听 127.0.0.1，对外由 Caddy 反代（同 /relay 的做法）
//   · 落盘目录按日期分桶：/var/lib/eve-reports/2026-11-07/141233-a1b2c3.json
//
// ── 四道闸，缺一不可 ────────────────────────────────────────────────
//  1. **体积**：超过 MAX_BODY 直接 413。游戏那边日志尾部 64KB 封顶，
//     300KB 足够，再大多半是有人在拿它当网盘。
//  2. **频率**：同一 IP 每分钟 20 条。公网上没限速的写接口，一晚上就能被塞满磁盘。
//  3. **方法**：只认 POST /report，其余一律 404（不给探测者任何信息）。
//
//  4. **存储**：达到文件数或字节配额后拒收（507），保留已有报告供归档。

const http = require('http');
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');
const { isIP } = require('net');
const { TextDecoder } = require('util');

const port = parseInt(process.argv[2] || process.env.PORT || '27102', 10);
const OUT_DIR = process.env.OUT_DIR || '/var/lib/eve-reports';
const MAX_BODY = 300 * 1024;
const RATE_PER_MIN = 20;
const MAX_FILES = positiveLimit('REPORT_MAX_FILES', 50000);
const MAX_BYTES = positiveLimit('REPORT_MAX_BYTES', 2 * 1024 * 1024 * 1024);
const utf8 = new TextDecoder('utf-8', { fatal: true });

function positiveLimit(key, fallback) {
  const n = Number(process.env[key] || fallback);
  if (!Number.isSafeInteger(n) || n < 1) throw new Error('Invalid ' + key);
  return n;
}

function clientIp(req) {
  const peer = req.socket.remoteAddress || '?';
  if (!['127.0.0.1', '::1', '::ffff:127.0.0.1'].includes(peer)) return peer;
  // Only trust the address appended by the local reverse proxy.
  const chain = String(req.headers['x-forwarded-for'] || '');
  const ip = chain.slice(chain.lastIndexOf(',') + 1).trim();
  return isIP(ip) ? ip : peer;
}

async function entries(dir) {
  try {
    return await fs.promises.readdir(dir, { withFileTypes: true });
  } catch (err) {
    if (err.code === 'ENOENT') return [];
    throw err;
  }
}

// A report or an entire day may be archived while the scan is running.
async function diskUsage(writes) {
  const usage = { files: 0, bytes: 0 };
  for (const day of await entries(OUT_DIR)) {
    if (!day.isDirectory() || !/^\d{4}-\d{2}-\d{2}$/.test(day.name)) continue;
    const dir = path.join(OUT_DIR, day.name);
    for (const entry of await entries(dir)) {
      if (!entry.isFile() || !entry.name.endsWith('.json')) continue;
      const file = path.join(dir, entry.name);
      if (writes.has(file)) continue;
      try {
        usage.bytes += (await fs.promises.stat(file)).size;
      } catch (err) {
        if (err.code === 'ENOENT') continue;
        throw err;
      }
      usage.files++;
    }
  }
  return usage;
}

let usage;
let scanWrites = null;

async function refreshUsage() {
  if (scanWrites) return;
  scanWrites = new Map();
  try {
    const next = await diskUsage(scanWrites);
    // Count concurrent saves once, even if readdir already saw them.
    next.files += scanWrites.size;
    for (const bytes of scanWrites.values()) next.bytes += bytes;
    usage = next;
  } finally {
    scanWrites = null;
  }
}

const buckets = new Map(); // ip -> { n, resetAt }
let total = 0;
setInterval(() => {
  const now = Date.now();
  for (const [ip, bucket] of buckets) {
    if (bucket.resetAt <= now) buckets.delete(ip);
  }
}, 60000).unref();

setInterval(async () => {
  try {
    await refreshUsage();
  } catch (err) {
    console.error('[report] quota refresh failed:', err.message);
  }
}, 15 * 60 * 1000).unref();

function rate_ok(ip) {
  const now = Date.now();
  let b = buckets.get(ip);
  if (!b || now > b.resetAt) {
    b = { n: 0, resetAt: now + 60000 };
    buckets.set(ip, b);
  }
  b.n++;
  return b.n <= RATE_PER_MIN;
}

function pad(n, w = 2) {
  return String(n).padStart(w, '0');
}

function stamp(d) {
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
}

function save(raw) {
  const now = new Date();
  const dir = path.join(OUT_DIR, stamp(now));
  fs.mkdirSync(dir, { recursive: true, mode: 0o700 });
  const name = `${pad(now.getHours())}${pad(now.getMinutes())}${pad(now.getSeconds())}`
    + `-${crypto.randomBytes(3).toString('hex')}.json`;
  const file = path.join(dir, name);
  fs.writeFileSync(file, raw, { flag: 'wx', mode: 0o600 });
  if (scanWrites) scanWrites.set(file, raw.length);
  usage.files++;
  usage.bytes += raw.length;
  return file;
}

const server = http.createServer((req, res) => {
  const ip = clientIp(req);

  if (req.method === 'GET' && req.url === '/report/health') {
    res.writeHead(200, { 'Content-Type': 'application/json' });
    res.end(JSON.stringify({ ok: true, total }));
    return;
  }

  if (req.method !== 'POST' || req.url !== '/report') {
    // 404 而不是 405：不告诉探测者「这里其实有个接口」。
    res.writeHead(404, { 'Content-Type': 'text/plain' });
    res.end('not found');
    return;
  }

  if (!rate_ok(ip)) {
    res.writeHead(429, { 'Content-Type': 'text/plain' });
    res.end('slow down');
    return;
  }

  const parts = [];
  let bytes = 0;
  req.on('data', (chunk) => {
    if (res.writableEnded) return;
    bytes += chunk.length;
    if (bytes > MAX_BODY) {
      parts.length = 0;
      res.writeHead(413, { 'Content-Type': 'text/plain', Connection: 'close' });
      res.end('too large');
      return;
    }
    parts.push(chunk);
  });

  req.on('end', () => {
    if (res.writableEnded) return;
    const body = Buffer.concat(parts, bytes);
    // 必须能解析成对象：否则就是把这儿当网盘了。
    try {
      const obj = JSON.parse(utf8.decode(body));
      if (typeof obj !== 'object' || obj === null || Array.isArray(obj)) throw new Error('not object');
    } catch (e) {
      res.writeHead(400, { 'Content-Type': 'text/plain' });
      res.end('bad json');
      return;
    }
    if (usage.files >= MAX_FILES || usage.bytes + body.length > MAX_BYTES) {
      res.writeHead(507, { 'Content-Type': 'text/plain' });
      res.end('storage full');
      return;
    }
    try {
      save(body);
      total++;
      res.writeHead(200, { 'Content-Type': 'application/json' });
      res.end('{"ok":true}');
    } catch (e) {
      console.error('[report] write failed:', e.message);
      res.writeHead(500, { 'Content-Type': 'text/plain' });
      res.end('write failed');
    }
  });
});

// Enforce the initial quota before accepting the first request.
refreshUsage().then(() => {
  server.listen(port, '127.0.0.1', () => {
    console.log(`[report] listening 127.0.0.1:${port} -> ${OUT_DIR}`);
  });
}).catch((err) => {
  console.error('[report] initial quota scan failed:', err.message);
  process.exitCode = 1;
});
