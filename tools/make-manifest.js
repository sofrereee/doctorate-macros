// Usage: node tools/make-manifest.js 0.12.1   -> writes manifest.json listing every file in engine/ and renderer/ with its SHA-256.
const fs = require('fs'), path = require('path'), crypto = require('crypto');
const v = process.argv[2];
if (!/^\d+\.\d+\.\d+$/.test(v || '')) { console.error('Give a version like 0.12.1'); process.exit(1); }
const files = {};
(function walk(d) { for (const n of fs.readdirSync(d)) { const p = path.join(d, n); if (fs.statSync(p).isDirectory()) walk(p); else files[p.split(path.sep).join('/')] = crypto.createHash('sha256').update(fs.readFileSync(p)).digest('hex'); } })('engine');
(function walk(d) { for (const n of fs.readdirSync(d)) { const p = path.join(d, n); if (fs.statSync(p).isDirectory()) walk(p); else files[p.split(path.sep).join('/')] = crypto.createHash('sha256').update(fs.readFileSync(p)).digest('hex'); } })('renderer');
fs.writeFileSync('manifest.json', JSON.stringify({ version: v, minApp: require('../package.json').version, files }, null, 2));
console.log('manifest.json written for', v, '(' + Object.keys(files).length + ' files)');
