// Usage: node tools/make-manifest.js 0.12.1   -> writes manifest.json listing every file in engine/ and renderer/ with its SHA-256.
const fs = require('fs'), path = require('path'), crypto = require('crypto');
const v = process.argv[2];
if (!/^\d+\.\d+\.\d+$/.test(v || '')) { console.error('Give a version like 0.12.1'); process.exit(1); }
const files = {};
// Git on Windows can turn line endings into CRLF, which changes a file's checksum between this PC and GitHub. Writing every text file with plain LF first keeps them identical everywhere.
const TEXT = /\.(js|html|css|ahk|json|svg|md|txt)$/;
const toLF = p => { const b = fs.readFileSync(p); if (TEXT.test(p) && b.includes('\r\n')) fs.writeFileSync(p, b.toString('utf8').replace(/\r\n/g, '\n')); };
// Only real source files are updatable. Runtime files the engine writes while running (logs, status, ini, command files) must never be listed: they change constantly and would fail the checksum.
const ok = (p) => p.startsWith('engine/') ? p.endsWith('.ahk') : !/\.(log|tmp|bak)$/.test(p);
(function walk(d) { for (const n of fs.readdirSync(d)) { const p = path.join(d, n); if (fs.statSync(p).isDirectory()) walk(p); else { const k = p.split(path.sep).join('/'); if (ok(k)) { toLF(p); files[k] = crypto.createHash('sha256').update(fs.readFileSync(p)).digest('hex'); } } } })('engine');
(function walk(d) { for (const n of fs.readdirSync(d)) { const p = path.join(d, n); if (fs.statSync(p).isDirectory()) walk(p); else { const k = p.split(path.sep).join('/'); if (ok(k)) { toLF(p); files[k] = crypto.createHash('sha256').update(fs.readFileSync(p)).digest('hex'); } } } })('renderer');
fs.writeFileSync('manifest.json', JSON.stringify({ version: v, minApp: require('../package.json').minApp || require('../package.json').version, files }, null, 2));
console.log('manifest.json written for', v, '(' + Object.keys(files).length + ' files)');
