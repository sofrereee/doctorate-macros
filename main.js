const { app, BrowserWindow, ipcMain, dialog, shell } = require('electron');
const { spawn } = require('child_process');
const fs = require('fs');
const crypto = require('crypto');
const pkg = require('./package.json');
const path = require('path');

const DATA = path.join(app.getPath('userData'), 'engine-data');
const F = n => path.join(DATA, n);
const UPDS = path.join(app.getPath('userData'), 'updates');        // one folder per downloaded version, so an update never touches the folder the app is running from
const UPDTMP = path.join(app.getPath('userData'), 'updates.tmp');   // download staging area
const RAW = 'https://raw.githubusercontent.com/sofrereee/doctorate-macros/main/';
const VER = /^\d+\.\d+\.\d+$/;
const newer = (a, b) => { const x = a.split('.').map(Number), y = b.split('.').map(Number); for (let i = 0; i < 3; i++) if (x[i] !== y[i]) return x[i] > y[i]; return false; };
// Updated engine/ and renderer/ live in userData; they win only while newer than the files shipped with the app.
const readJson = (f, d) => { try { return JSON.parse(fs.readFileSync(f, 'utf8').replace(/^﻿/, '')); } catch { return d; } };
const bundled = (() => { const b = readJson(path.join(__dirname, 'manifest.json'), null); return b && VER.test(b.version) && newer(b.version, pkg.version) ? b.version : pkg.version; })();
function validUpdate(d) {   // the version in a downloaded update folder, or null if it is incomplete or not newer than the files shipped with the app
  const j = readJson(path.join(d, 'manifest.json'), null);
  return j && VER.test(j.version) && newer(j.version, bundled) && fs.existsSync(path.join(d, 'renderer', 'index.html')) && fs.existsSync(path.join(d, 'engine', 'DoctorateEngine.ahk')) ? j.version : null;
}
function newestUpdate() {   // newest complete downloaded update: { dir, version }; dir is null when the shipped files are the newest
  let dir = null, version = bundled;
  try { for (const n of fs.readdirSync(UPDS)) { const d = path.join(UPDS, n), v = validUpdate(d); if (v && newer(v, version)) { dir = d; version = v; } } } catch {}
  return { dir, version };
}
const startUpdate = newestUpdate();                     // decided once: this run loads these files
const ROOT = startUpdate.dir || __dirname;
const contentVersion = () => startUpdate.version;       // the version this run is actually using
const engineFile = () => path.join(ROOT, 'engine', 'DoctorateEngine.ahk');
// Housekeeping before anything is loaded: remove the old single 'update' folder and every downloaded version except the one in use.
for (const old of [path.join(app.getPath('userData'), 'update'), path.join(app.getPath('userData'), 'update.tmp'), UPDTMP]) { try { fs.rmSync(old, { recursive: true, force: true }); } catch {} }
try { for (const n of fs.readdirSync(UPDS)) { const d = path.join(UPDS, n); if (d !== ROOT) { try { fs.rmSync(d, { recursive: true, force: true }); } catch {} } } } catch {}
fs.mkdirSync(DATA, { recursive: true });

let win, proc, engine = { state: 'ok', msg: '' }, settings = null, online = false, logPos = 0, cmdN = 0, saveT;

if (!app.requestSingleInstanceLock()) app.quit();
app.on('second-instance', () => { if (win) { if (win.isMinimized()) win.restore(); win.focus(); } });

const send = (ch, v) => { if (win && !win.isDestroyed()) win.webContents.send(ch, v); };

function findAhk() {
  const saved = settings && settings.client && settings.client.ahkpath;
  const pf = [process.env.ProgramFiles, process.env['ProgramFiles(x86)'], process.env.LOCALAPPDATA && path.join(process.env.LOCALAPPDATA, 'Programs')].filter(Boolean);
  const c = [saved, path.join(__dirname, 'vendor', 'AutoHotkey64.exe'), ...pf.flatMap(p => [path.join(p, 'AutoHotkey', 'v2', 'AutoHotkey64.exe'), path.join(p, 'AutoHotkey', 'v2', 'AutoHotkey32.exe')])];
  return c.find(p => p && fs.existsSync(p));
}

function writeIni() {
  const s = settings, esc = v => String(v).replace(/[\r\n]/g, ' ');
  let o = '[client]\n';
  for (const k of ['hotkey', 'poll', 'ontop', 'dockresize', 'dockw']) o += `${k}=${esc(s.client[k])}\n`;
  for (const id in s) if (id !== 'client') { o += `[${id}]\n`; for (const k in s[id]) o += `${k}=${esc(s[id][k])}\n`; }
  fs.writeFileSync(F('MacroClient.ini'), o, 'utf8');
}

function sendCmd(c) {
  const t = F(`cmd.${Date.now()}.${String(cmdN++).padStart(4, '0')}.tmp`);
  fs.writeFileSync(t, c); fs.renameSync(t, t.replace(/\.tmp$/, '.txt')); // engine only reads *.txt, so it never sees a half-written command
}

function startEngine() {
  stopEngine();
  const ahk = findAhk();
  if (!ahk) { engine = { state: 'missing', msg: '' }; send('engine', engine); return; }
  try { fs.unlinkSync(F('status.json')); } catch {}
  proc = spawn(ahk, [engineFile(), DATA, String(process.pid)], { windowsHide: true, stdio: 'ignore' });
  engine = { state: 'ok', msg: 'Starting the engine…' }; send('engine', engine);
  proc.on('error', e => { engine = { state: 'missing', msg: e.message }; send('engine', engine); });
  proc.on('exit', code => { proc = null; if (!quitting) { engine = { state: 'ok', msg: code ? `The engine stopped (code ${code}). Check Logs, then restart it.` : 'The engine stopped.' }; send('engine', engine); } });
}
let quitting = false;
function stopEngine() { if (proc) { const p = proc; proc = null; try { p.kill(); } catch {} } }

// status.json is written by the engine every 500 ms. An old file means the engine is gone.
setInterval(() => {
  let st = { online: false };
  try {
    if (Date.now() - fs.statSync(F('status.json')).mtimeMs < 3000) { const j = readJson(F('status.json'), null); if (j) st = j; }
  } catch {}
  if (st.online && !online) { engine = { state: 'ok', msg: '' }; send('engine', engine); }
  online = !!st.online; send('status', st);
  try { // tail the log
    const sz = fs.statSync(F('engine.log')).size;
    if (sz < logPos) logPos = 0;
    if (sz > logPos) { const fd = fs.openSync(F('engine.log'), 'r'), b = Buffer.alloc(sz - logPos); fs.readSync(fd, b, 0, b.length, logPos); fs.closeSync(fd); logPos = sz; b.toString('utf8').replace(/^﻿/, '').split(/\r?\n/).filter(Boolean).forEach(l => send('log', l)); }
  } catch {}
}, 500);

const readLogs = () => { try { const t = fs.readFileSync(F('engine.log'), 'utf8'); logPos = Buffer.byteLength(t); return t.replace(/^﻿/, '').split(/\r?\n/).filter(Boolean).slice(-500); } catch { return []; } };


const sleep = ms => new Promise(r => setTimeout(r, ms));
async function retry(fn, tries = 6) { let last; for (let i = 0; i < tries; i++) { try { return fn(); } catch (e) { last = e; await sleep(250 * (i + 1)); } } throw last; }
let pending = null; // manifest of the newer version found by the last check
const getFile = (p, ms) => fetch(RAW + p + '?t=' + Date.now(), { signal: AbortSignal.timeout(ms) }).then(r => { if (!r.ok) throw new Error(`${p}: HTTP ${r.status}`); return r; });

// Step 1: only look. Nothing is downloaded until the person clicks "Update now".
async function checkUpdate() {
  try {
    const m = await (await getFile('manifest.json', 10000)).json();
    if (!VER.test(m.version) || !m.files || typeof m.files !== 'object') throw new Error('Bad manifest');
    if (m.minApp && newer(m.minApp, pkg.version)) return { state: 'needs-app', version: m.version };
    const have = newestUpdate().version;   // includes an update that is downloaded and waiting for a restart
    if (!newer(m.version, have)) { pending = null; return { state: 'current', version: have }; }
    if (!m.files['engine/DoctorateEngine.ahk'] || !m.files['renderer/index.html']) throw new Error('Manifest is missing core files');
    pending = m;
    return { state: 'available', version: m.version };
  } catch (e) { return { state: 'error', msg: e.message }; }
}

// Step 2: download and verify every file, then swap the update folder in.
async function downloadUpdate() {
  const tmp = UPDTMP;
  try {
    if (!pending) { const r = await checkUpdate(); if (r.state !== 'available') return r; }
    const m = pending;
    fs.rmSync(tmp, { recursive: true, force: true });
    for (const [p, h] of Object.entries(m.files)) {
      if (!/^(engine|renderer)\/[A-Za-z0-9_.\/-]+$/.test(p) || p.includes('..') || !/^[a-f0-9]{64}$/.test(h)) throw new Error('Rejected file entry: ' + p);
      const buf = Buffer.from(await (await getFile(p, 30000)).arrayBuffer());
      if (crypto.createHash('sha256').update(buf).digest('hex') !== h) throw new Error('Checksum mismatch: ' + p);
      const dest = path.join(tmp, p); fs.mkdirSync(path.dirname(dest), { recursive: true }); fs.writeFileSync(dest, buf);
    }
    fs.writeFileSync(path.join(tmp, 'manifest.json'), JSON.stringify(m));
    // The new version goes into its own folder; the folder the app is running from is never touched. Copy with retries because Windows (Defender, indexing) can lock fresh files for a moment.
    const dest = path.join(UPDS, m.version);
    fs.mkdirSync(UPDS, { recursive: true });
    await retry(() => { fs.rmSync(dest, { recursive: true, force: true }); fs.cpSync(tmp, dest, { recursive: true }); });
    try { fs.rmSync(tmp, { recursive: true, force: true }); } catch {}
    if (!fs.existsSync(path.join(dest, 'renderer', 'index.html'))) throw new Error('Update folder is incomplete after copying');
    pending = null;
    return { state: 'ready', version: m.version };
  } catch (e) {
    try { fs.rmSync(tmp, { recursive: true, force: true }); } catch {}
    try { fs.appendFileSync(F('update.log'), new Date().toISOString() + '  ' + (e.stack || e) + '\n'); } catch {}
    return { state: 'error', msg: (e.code ? e.code + ': ' : '') + e.message };
  }
}
ipcMain.handle('app:info', () => ({ version: contentVersion() }));
ipcMain.handle('update:check', () => checkUpdate());
ipcMain.handle('update:download', () => downloadUpdate());
ipcMain.handle('update:apply', () => { app.relaunch(); app.exit(0); }); // the engine exits by itself when this process is gone

ipcMain.handle('settings:get', () => settings);
ipcMain.handle('settings:save', (_e, s) => { settings = s; clearTimeout(saveT); fs.writeFileSync(F('settings.json'), JSON.stringify(s, null, 2)); writeIni(); if (proc) sendCmd('reload'); return true; });
ipcMain.handle('cmd', (_e, c) => { if (['start', 'stop', 'dock'].includes(c)) sendCmd(c); return true; });
ipcMain.handle('detect', async () => {
  try { fs.unlinkSync(F('detect.json')); } catch {}
  sendCmd('detect');
  for (let i = 0; i < 20; i++) { await new Promise(r => setTimeout(r, 150)); const j = readJson(F('detect.json'), null); if (j) return j; }
  return { screen: 'no reply from the engine' };
});
ipcMain.handle('logs:get', readLogs);
ipcMain.handle('logs:clear', () => { try { fs.writeFileSync(F('engine.log'), ''); logPos = 0; } catch {} return true; });
ipcMain.handle('data:open', () => shell.openPath(DATA));
ipcMain.handle('logs:open', () => shell.openPath(F('engine.log')));
ipcMain.handle('engine:info', () => engine);
ipcMain.handle('engine:restart', () => { startEngine(); return true; });
ipcMain.handle('ahk:browse', async () => { const r = await dialog.showOpenDialog(win, { title: 'Select AutoHotkey64.exe (v2)', filters: [{ name: 'AutoHotkey', extensions: ['exe'] }], properties: ['openFile'] }); return r.canceled ? null : r.filePaths[0]; });
ipcMain.handle('ontop', (_e, v) => { if (win) win.setAlwaysOnTop(v); return true; });
ipcMain.on('win', (_e, a) => { if (!win) return; if (a === 'min') win.minimize(); else if (a === 'max') win.isMaximized() ? win.unmaximize() : win.maximize(); else if (a === 'close') win.close(); });

app.whenReady().then(() => {
  settings = readJson(F('settings.json'), null);
  win = new BrowserWindow({
    width: 500, height: 640, minWidth: 380, minHeight: 520, frame: false, backgroundColor: '#0a0a0d', title: 'Doctorate Macros', show: false,
    webPreferences: { preload: path.join(__dirname, 'preload.js'), contextIsolation: true, nodeIntegration: false, sandbox: true }
  });
  win.setMenuBarVisibility(false);
  win.webContents.setWindowOpenHandler(() => ({ action: 'deny' }));
  win.webContents.on('will-navigate', e => e.preventDefault());
  win.once('ready-to-show', () => { win.show(); if (settings && settings.client && settings.client.ontop) win.setAlwaysOnTop(true); });
  win.loadFile(path.join(ROOT, 'renderer', 'index.html'));
  setTimeout(() => checkUpdate().then(r => { if (r.state === 'available') send('update', r); }), 3000);
  if (settings) writeIni();
  startEngine();
});
app.on('before-quit', () => { quitting = true; try { sendCmd('stop'); } catch {} }); // the engine releases F and exits by itself once this process is gone
app.on('window-all-closed', () => app.quit());
