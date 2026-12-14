'use strict';
const $ = (s, r = document) => r.querySelector(s);
const el = (tag, cls, html) => { const e = document.createElement(tag); if (cls) e.className = cls; if (html != null) e.innerHTML = html; return e; };
const esc = s => String(s).replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));

const ICON = {
  dashboard: '<path d="M4 13h6V4H4zM14 20h6v-9h-6zM4 20h6v-3H4zM14 8h6V4h-6z"/>',
  macros: '<path d="M12 3l8 4.5v9L12 21l-8-4.5v-9z"/><path d="M12 12l8-4.5M12 12v9M12 12L4 7.5"/>',
  moves: '<path d="M13 3L5 14h6l-1 7 8-11h-6z"/>',
  settings: '<circle cx="12" cy="12" r="3"/><path d="M19.4 15a1.7 1.7 0 00.3 1.8l.1.1a2 2 0 11-2.8 2.8l-.1-.1a1.7 1.7 0 00-1.8-.3 1.7 1.7 0 00-1 1.5V21a2 2 0 01-4 0v-.1a1.7 1.7 0 00-1.1-1.5 1.7 1.7 0 00-1.8.3l-.1.1a2 2 0 11-2.8-2.8l.1-.1a1.7 1.7 0 00.3-1.8 1.7 1.7 0 00-1.5-1H3a2 2 0 010-4h.1a1.7 1.7 0 001.5-1.1 1.7 1.7 0 00-.3-1.8l-.1-.1a2 2 0 112.8-2.8l.1.1a1.7 1.7 0 001.8.3H9a1.7 1.7 0 001-1.5V3a2 2 0 014 0v.1a1.7 1.7 0 001 1.5 1.7 1.7 0 001.8-.3l.1-.1a2 2 0 112.8 2.8l-.1.1a1.7 1.7 0 00-.3 1.8V9a1.7 1.7 0 001.5 1H21a2 2 0 010 4h-.1a1.7 1.7 0 00-1.5 1z"/>',
  logs: '<path d="M5 4h14v16H5z"/><path d="M9 9h6M9 13h6M9 17h3"/>',
  games: '<rect x="3.5" y="3.5" width="7" height="7" rx="1.6"/><rect x="13.5" y="3.5" width="7" height="7" rx="1.6"/><rect x="3.5" y="13.5" width="7" height="7" rx="1.6"/><rect x="13.5" y="13.5" width="7" height="7" rx="1.6"/>',
  arrow: '<path d="M5 12h14M13 6l6 6-6 6"/>',
  lock: '<rect x="5" y="11" width="14" height="9" rx="2"/><path d="M8 11V8a4 4 0 018 0v3"/>'
};
const PAGES = [
  ['games', 'Games', 'Pick a game to start farming.'],
  ['dashboard', 'Dashboard', 'Hit start and watch it farm.'],
  ['macros', 'Macros', 'Pick what the macro handles for you.'],
  ['moves', 'Moves', 'Choose your bey and switch each move on or off.'],
  ['settings', 'Settings', 'Hotkey, window and engine options.'],
  ['logs', 'Logs', 'Everything the engine has done, in order.']
];

let appVersion = SCHEMA.version;
let S = defaultSettings();
let status = { online: false };
let engine = { state: 'ok', msg: '' };
let page = 'games';
let game = null, runningMacro = null;
let logs = [];
let logFilter = 'all';
let saveTimer = 0;
const gameMacros = () => game ? SCHEMA.macros.filter(m => m.game === game.id) : SCHEMA.macros;
const macro = () => gameMacros().find(m => m.id === $('#macroSel').value) || gameMacros()[0] || SCHEMA.macros[0];
const gameOf = macroId => SCHEMA.games.find(g => g.id === (SCHEMA.macros.find(m => m.id === macroId) || {}).game);
const cur = () => S[macro().id];

function toast(msg) { const t = $('#toast'); t.textContent = msg; t.classList.add('on'); clearTimeout(toast.t); toast.t = setTimeout(() => t.classList.remove('on'), 2000); }
function save() { clearTimeout(saveTimer); saveTimer = setTimeout(() => api.saveSettings(S), 350); }
const svg = n => `<svg viewBox="0 0 24 24">${ICON[n]}</svg>`;


// ---- small local store (stats, first-run flag). Always safe if storage is unavailable.
const LS = { get(k, d) { try { const v = localStorage.getItem('dm.' + k); return v == null ? d : JSON.parse(v); } catch { return d; } }, set(k, v) { try { localStorage.setItem('dm.' + k, JSON.stringify(v)); } catch {} } };
const ACCENTS = {
  ember: ['Ember', '255,45,111', '255,90,60', '255,154,60'],
  violet: ['Violet', '139,92,255', '190,80,255', '255,100,210'],
  ocean: ['Ocean', '20,120,255', '0,170,230', '0,215,200'],
  jade: ['Jade', '16,185,129', '5,160,110', '132,230,90']
};
function applyAccent(k) { const a = ACCENTS[k] || ACCENTS.ember, r = document.documentElement.style; r.setProperty('--a1', a[1]); r.setProperty('--a2', a[2]); r.setProperty('--a3', a[3]); }

let life = Object.assign({ matches: 0, secs: 0, runs: 0 }, LS.get('life', {})), lastM = 0, lastRun = false, lastUp = 0, aqOn = LS.get('autoqueue', false);
function trackLife(s) {
  if (!s.online) return;
  const run = !!s.running;
  if (run && !lastRun) { life.runs++; lastM = 0; LS.set('life', life); }
  if (run) { const m = s.matches || 0; if (m > lastM) { life.matches += m - lastM; LS.set('life', life); } lastM = m; lastUp = s.uptime || 0; }
  if (!run && lastRun) { life.secs += lastUp; lastUp = 0; LS.set('life', life); }
  lastRun = run;
}
const hours = secs => secs < 3600 ? Math.round(secs / 60) + ' min' : (secs / 3600).toFixed(1) + ' h';
function renderChips() {
  const c = $('#chips'); if (!c) return; c.innerHTML = ''; if (!game) return;
  const checks = game.checks || [];
  const add = (cls, text, tip, fn) => { const b = el(fn ? 'button' : 'div', 'chip ' + cls, '<i></i><span>' + esc(text) + '</span>'); if (tip) b.title = tip; if (fn) b.onclick = fn; c.append(b); };
  const found = status.online && status.roblox && status.roblox !== 'missing';
  if (checks.includes('roblox')) add(found ? 'ok' : 'bad', found ? 'Roblox found' : 'Roblox not found', 'Open Roblox in windowed mode and join the game');
  if (checks.includes('autoqueue') && macro().needsAutoQueue !== false) add(aqOn ? 'ok' : 'warn', aqOn ? 'Auto Queue on' : 'Auto Queue: tap once it is on in-game', 'Turn Auto Queue on inside Bey Rivals, then tap here to confirm', () => { aqOn = !aqOn; LS.set('autoqueue', aqOn); renderChips(); });
}

// ---- shared controls
function Switch(on, onChange, disabled) {
  const b = el('button', 'switch', '<i></i>'); b.setAttribute('role', 'switch'); b.setAttribute('aria-checked', on ? 'true' : 'false'); b.disabled = !!disabled;
  b.onclick = () => { const v = b.getAttribute('aria-checked') !== 'true'; b.setAttribute('aria-checked', v); onChange(v ? 1 : 0); };
  return b;
}
function Stepper(val, o, onChange) {
  const w = el('div', 'stepper'), dn = el('button', '', '−'), up = el('button', '', '+'), inp = el('input'); inp.type = 'text'; inp.inputMode = 'numeric';
  const set = (v, fire = true) => { v = Math.min(o.max, Math.max(o.min, Math.round(+v) || o.min)); inp.value = v; if (fire) onChange(v); };
  set(val, false);
  dn.onclick = () => set(+inp.value - o.step); up.onclick = () => set(+inp.value + o.step);
  inp.onchange = () => set(inp.value);
  inp.onkeydown = e => { if (e.key === 'ArrowUp') { e.preventDefault(); up.click(); } if (e.key === 'ArrowDown') { e.preventDefault(); dn.click(); } if (e.key === 'Enter') inp.blur(); };
  dn.setAttribute('aria-label', 'Decrease'); up.setAttribute('aria-label', 'Increase');
  w.append(dn, inp, up);
  const box = el('div', 'ctl'); box.append(w); if (o.unit) box.append(el('span', 'unit', o.unit));
  return box;
}
function Row(title, hint, ctl) {
  const r = el('div', 'row'), t = el('div'); t.append(el('div', 'row-t', esc(title))); if (hint) t.append(el('div', 'row-h', esc(hint)));
  r.append(t, ctl); return r;
}
function Group(title, rows) {
  const g = el('div', 'group'); g.append(el('h3', '', esc(title)));
  const c = el('div', 'card rows'); rows.forEach(r => c.append(r)); g.append(c); return g;
}

// ---- pages
function buildNav() {
  const n = $('#nav'); n.innerHTML = '';
  const item = (id, name) => { const b = el('button', 'nav-item', svg(id) + `<span>${esc(name)}</span>`); b.dataset.p = id; b.title = name; b.onclick = () => go(id); n.append(b); };
  item('games', 'Games');
  if (game) {
    n.append(el('div', 'nav-label', `<i></i><span>${esc(game.name)}</span>`));
    item('dashboard', 'Dashboard'); item('macros', 'Macros'); if (macro().moves) item('moves', 'Moves');
  }
  n.append(el('div', 'nav-gap'));
  item('settings', 'Settings'); item('logs', 'Logs');
}
function go(id) {
  if (!game && !['games', 'settings', 'logs'].includes(id)) id = 'games';
  page = id;
  document.querySelectorAll('.nav-item').forEach(b => b.classList.toggle('on', b.dataset.p === id));
  document.querySelectorAll('.page').forEach(p => p.classList.toggle('on', p.id === 'page-' + id));
  const p = PAGES.find(x => x[0] === id); $('#pageTitle').textContent = p[1];
  $('#pageSub').innerHTML = (game && ['dashboard', 'macros', 'moves'].includes(id) ? `<b class="sub-game">${esc(game.name)}</b> · ` : '') + esc(p[2]);
  if (id === 'logs') renderLogs();
  if (id === 'games') { renderGames(); setTimeout(() => { if ($('#modal').hidden) $('#gSearch').focus(); }, 0); }
}
function openGame(id) {
  const g = SCHEMA.games.find(x => x.id === id); if (!g) return;
  game = g;
  const sel = $('#macroSel'); sel.innerHTML = ''; gameMacros().forEach(m => sel.append(new Option(m.name, m.id)));
  $('#tMatchL').textContent = macro().statLabel;
  buildNav(); renderMacros(); renderMoves(); renderChips(); applyStatus(); setRunMacro(); go('dashboard');
}
function goHome() { game = null; buildNav(); go('games'); }

// ---- games home: alphabetical, grouped by letter, live search
let gq = '';
const ART = {
  arena: '<svg viewBox="0 0 240 120" preserveAspectRatio="xMaxYMid slice" aria-hidden="true"><g fill="none" stroke="#fff" stroke-opacity=".3" stroke-width="2"><circle cx="178" cy="60" r="84"/><circle cx="178" cy="60" r="56"/><circle cx="178" cy="60" r="28"/><path d="M90 60h176M178 -30v180"/></g><circle cx="178" cy="60" r="7" fill="#fff" fill-opacity=".6"/></svg>',
  hex: '<svg viewBox="0 0 240 120" preserveAspectRatio="xMaxYMid slice" aria-hidden="true"><g fill="none" stroke="#fff" stroke-opacity=".3" stroke-width="2"><path d="M178 6l48 28v56l-48 28-48-28V34z"/><path d="M178 30l27 16v32l-27 16-27-16V46z"/></g></svg>'
};
const sortKey = n => n.replace(/^the\s+/i, '').toLowerCase();
const letterOf = n => { const c = sortKey(n).replace(/[^a-z0-9]/g, '').charAt(0).toUpperCase(); return /[A-Z]/.test(c) ? c : '#'; };
function gameCard(g, startLetter) {
  const run = status.running && (gameOf(runningMacro || SCHEMA.macros[0].id) || {}).id === g.id;
  const n = SCHEMA.macros.filter(m => m.game === g.id).length;
  const b = el('button', 'gcard', `<div class="gart">${ART[g.art] || ART.hex}<span class="gplat">${esc(g.platform || '')}</span>${startLetter ? `<span class="gl">${startLetter}</span>` : ''}${run ? '<span class="grun"><i></i>Running</span>' : g.badge ? `<span class="gbadge">${esc(g.badge)}</span>` : ''}</div><div class="gbody"><div class="gname">${esc(g.name)}</div><div class="gtag">${esc(g.tagline || '')}</div><div class="gfoot"><span>${n} ${n === 1 ? 'macro' : 'macros'}</span><span class="gopen">Open ${svg('arrow')}</span></div></div>`);
  b.style.setProperty('--g1', g.colors[0]); b.style.setProperty('--g2', g.colors[1]); b.dataset.id = g.id;
  b.onclick = () => openGame(g.id);
  return b;
}
function renderGames() {
  const host = $('#gList'), words = gq.trim().toLowerCase().split(/\s+/).filter(Boolean);
  const all = [...SCHEMA.games].sort((a, b) => sortKey(a.name).localeCompare(sortKey(b.name), undefined, { numeric: true, sensitivity: 'base' }));
  const hit = all.filter(g => { const hay = [g.name, g.tagline, g.platform, ...(g.tags || [])].join(' ').toLowerCase(); return words.every(w => hay.includes(w)); });
  $('#gCount').textContent = words.length ? `${hit.length} of ${all.length} games` : `${all.length} ${all.length === 1 ? 'game' : 'games'} · A to Z`;
  $('#gClear').hidden = !gq; host.innerHTML = '';
  if (!hit.length) { host.append(el('div', 'gempty', `<b>No games match “${esc(gq.trim())}”.</b><span>Try the game’s name or the platform, like Roblox.</span>`)); return; }
  const grid = el('div', 'ggrid'); host.append(grid); let last = '';
  hit.forEach(g => { const L = letterOf(g.name); grid.append(gameCard(g, hit.length >= 5 && L !== last ? L : '')); last = L; });
  if (!words.length) host.append(el('div', 'gmore', 'More games are on the way.'));
}
async function setRunMacro() {   // the engine reads [run] macro= when it starts, so the hotkey runs the same macro as the button
  S.run = S.run || {}; S.run.macro = macro().id; await api.saveSettings(S);
}
function wireGames() {
  $('#macroSel').onchange = () => { $('#tMatchL').textContent = macro().statLabel; renderMacros(); renderMoves(); renderChips(); setRunMacro(); };
  const inp = $('#gSearch');
  inp.oninput = () => { gq = inp.value; renderGames(); };
  inp.onkeydown = e => {
    if (e.key === 'Escape') { inp.value = ''; gq = ''; renderGames(); }
    if (e.key === 'Enter') { const first = $('#gList .gcard'); if (first) first.click(); }
  };
  $('#gClear').onclick = () => { inp.value = ''; gq = ''; renderGames(); inp.focus(); };
  const home = () => goHome(); $('#brand').onclick = home; $('#brand').onkeydown = e => { if (e.key === 'Enter' || e.key === ' ') goHome(); };
  document.addEventListener('keydown', e => { if (e.key === '/' && page === 'games' && !/INPUT|SELECT|TEXTAREA/.test(document.activeElement.tagName) && $('#modal').hidden) { e.preventDefault(); inp.focus(); } });
}

function Choice(r, v) {   // a drop-down list of named options, saved as 1, 2, 3...
  const wrap = el('div', 'select'), s = el('select');
  r.options.forEach((name, i) => s.append(new Option(name, i + 1)));
  s.value = v[r.key]; s.onchange = () => { v[r.key] = +s.value; save(); };
  wrap.append(s); return wrap;
}

function renderMacros() {
  const m = macro(), host = $('#page-macros'), v = cur(); host.innerHTML = '';
  m.sections.forEach(sec => host.append(Group(sec.title, sec.rows.map(r =>
    Row(r.label, r.hint, r.type === 'bool' ? Switch(+v[r.key], x => { v[r.key] = x; save(); }) : r.type === 'choice' ? Choice(r, v) : Stepper(v[r.key], r, x => { v[r.key] = x; save(); }))))));
}

function renderMoves() {
  const m = macro(), mv = m.moves, host = $('#page-moves'), v = cur(); host.innerHTML = '';
  const sel = el('div', 'select'), s = el('select');
  mv.beys.forEach((b, i) => s.append(new Option(b.name, i + 1))); s.value = v[mv.beyKey];
  s.onchange = () => { v[mv.beyKey] = +s.value; save(); renderMoves(); };
  sel.append(s);
  const bey = mv.beys[(+v[mv.beyKey] || 1) - 1];
  const hud = bey.auto
    ? Row('How it picks moves', 'Presses each key that is switched on, on its own timer. It does not read the screen, so it works with any bey and whatever the moves are called.', el('span', 'pathbox', 'Timer based'))
    : Row(mv.hudLabel, mv.hudHint, Switch(+v[mv.hudKey], x => { v[mv.hudKey] = x; save(); }));
  host.append(Group('Your bey', [Row('Equipped bey', bey.auto ? 'Auto works for every bey. Choose a named bey only if you want its move names.' : 'Sets the move names below.', sel), hud]));
  const count = () => mv.slots.filter(sl => +v[sl.key + '_on']).length;
  const head = el('div', 'movehead'), cnt = el('div', 'movecount'), bulk = el('div', 'ctl');
  const all = el('button', 'btn ghost sm', 'All on'), none = el('button', 'btn ghost sm', 'All off'); none.style.marginLeft = '6px';
  const setAll = x => { mv.slots.forEach(sl => { v[sl.key + '_on'] = x; if (x && !(+v[sl.key + '_cd'] > 0)) v[sl.key + '_cd'] = sl.cd; }); save(); renderMoves(); };
  all.onclick = () => setAll(1); none.onclick = () => setAll(0);
  const upd = () => { cnt.innerHTML = `<b>${count()}</b> of ${mv.slots.length} moves on`; };
  upd(); bulk.append(all, none); head.append(cnt, bulk);
  const grid = el('div', 'slots');
  mv.slots.forEach(sl => {
    const c = el('div', 'card slot' + (+v[sl.key + '_on'] ? '' : ' off')); c.style.setProperty('--mc', sl.color);
    c.append(el('div', 'cap' + (sl.key.length > 1 ? ' wide' : ''), sl.key.toUpperCase()));
    const t = el('div'); t.append(el('div', 'slot-n', esc(bey.moves[sl.key] || 'Slot ' + sl.key.toUpperCase())), el('div', 'slot-s', 'Key: ' + (sl.key === 'space' ? 'Space' : sl.key.toUpperCase()))); c.append(t);
    c.append(Switch(+v[sl.key + '_on'], x => { v[sl.key + '_on'] = x; if (x && !(+v[sl.key + '_cd'] > 0)) v[sl.key + '_cd'] = sl.cd; save(); c.classList.toggle('off', !x); upd(); }));
    const f = el('div', 'slot-f'), hudOn = !bey.auto && +v[mv.hudKey] && (sl.key === 'r' || sl.key === 'g');
    f.append(el('span', '', hudOn ? 'Fires when the icon is ready' : bey.auto ? 'Press it every' : 'Wait between uses'));
    if (!hudOn) f.append(Stepper(v[sl.key + '_cd'], { min: 1, max: 120, step: 1, unit: 's' }, x => { v[sl.key + '_cd'] = x; save(); }));
    c.append(f); grid.append(c);
  });
  host.append(head, grid);
}

const MODKEYS = ['Control', 'Alt', 'Shift', 'Meta'];
const NAMED = { ' ': 'Space', Enter: 'Enter', Tab: 'Tab', Escape: 'Esc', Backspace: 'Backspace', Delete: 'Delete', Insert: 'Insert', Home: 'Home', End: 'End', PageUp: 'PgUp', PageDown: 'PgDn', ArrowUp: 'Up', ArrowDown: 'Down', ArrowLeft: 'Left', ArrowRight: 'Right' };
const BLOCKED = 'fqrgve'; // keys the macro itself presses
function keyToAhk(e) {
  let k = e.key; if (MODKEYS.includes(k)) return null;
  if (/^F\d{1,2}$/.test(k)) { /* ok */ } else if (NAMED[k]) k = NAMED[k]; else if (k.length === 1) k = k.toLowerCase(); else return null;
  if (k.length === 1 && BLOCKED.includes(k) && !(e.ctrlKey || e.altKey)) return { err: 'That key is used by the macro. Pick another.' };
  return (e.ctrlKey ? '^' : '') + (e.altKey ? '!' : '') + (e.shiftKey ? '+' : '') + k;
}
const pretty = h => h.replace('^', 'Ctrl+').replace('!', 'Alt+').replace('+', 'Shift+').replace(/^(Ctrl\+|Alt\+)?Shift\+(?=.)/, (m, a) => (a || '') + 'Shift+');
const showKey = h => { let s = '', r = h; if (r[0] === '^') { s += 'Ctrl+'; r = r.slice(1); } if (r[0] === '!') { s += 'Alt+'; r = r.slice(1); } if (r[0] === '+' && r.length > 1) { s += 'Shift+'; r = r.slice(1); } return s + r.toUpperCase().replace(/^([A-Z])$/, '$1'); };

function renderSettings() {
  const host = $('#page-settings'), c = S.client; host.innerHTML = '';
  const kb = el('button', 'keybtn', esc(showKey(c.hotkey)));
  kb.onclick = () => {
    kb.classList.add('rec'); kb.textContent = 'Press a key…';
    const done = () => { kb.classList.remove('rec'); kb.textContent = showKey(c.hotkey); document.removeEventListener('keydown', h, true); kb.removeEventListener('blur', done); };
    const h = e => {
      e.preventDefault(); e.stopPropagation();
      if (e.key === 'Escape') return done();
      const r = keyToAhk(e); if (!r) return;
      if (r.err) return toast(r.err);
      c.hotkey = r; done(); $('#hotkeyChip').textContent = showKey(r); save(); toast('Hotkey set to ' + showKey(r));
    };
    document.addEventListener('keydown', h, true); kb.addEventListener('blur', done);
  };
  const poll = el('div', 'range'), rg = el('input'), out = el('output', '', c.poll + ' ms');
  rg.type = 'range'; rg.min = 150; rg.max = 1000; rg.step = 50; rg.value = c.poll;
  rg.oninput = () => { c.poll = +rg.value; out.textContent = c.poll + ' ms'; save(); };
  poll.append(rg, out);
  host.append(Group('Client', [
    Row('Start / stop hotkey', 'Works while Roblox is focused. Click, then press the new key.', kb),
    Row('Always on top', 'Keep this window above other windows.', Switch(+c.ontop, x => { c.ontop = x; api.setOnTop(!!x); save(); })),
    Row('Shrink this window when docking', 'Squeezes the app into a slim strip so Roblox can be as big as possible.', Switch(+c.dockresize, x => { c.dockresize = x; save(); renderSettings(); })),
    ...(+c.dockresize ? [Row('Width when docked', 'Pixels. Smaller gives Roblox more room. Applies the next time you dock.', Stepper(c.dockw, { min: 380, max: 700, step: 20, unit: 'px' }, x => { c.dockw = x; save(); }))] : []),
    Row('Screen check speed', 'Lower is quicker to react, higher uses less CPU.', poll)
  ]));
  const path = el('div', 'ctl'), pb = el('span', 'pathbox', esc(c.ahkpath || 'Auto-detect')), br = el('button', 'btn ghost sm', 'Browse'), rs = el('button', 'btn ghost sm', 'Restart');
  br.style.marginLeft = '8px'; rs.style.marginLeft = '6px';
  br.onclick = async () => { const p = await api.browseAhk(); if (p) { c.ahkpath = p; save(); renderSettings(); toast('AutoHotkey path saved. Restart the engine.'); } };
  rs.onclick = async () => { await api.restartEngine(); toast('Restarting engine…'); };
  path.append(pb, br, rs);
  const sw = el('div', 'swatches');
  Object.entries(ACCENTS).forEach(([k, a]) => { const b = el('button', 'swatch' + ((c.accent || 'ember') === k ? ' on' : '')); b.style.background = `linear-gradient(135deg, rgb(${a[1]}), rgb(${a[3]}))`; b.title = a[0]; b.setAttribute('aria-label', a[0] + ' accent'); b.onclick = () => { c.accent = k; applyAccent(k); save(); renderSettings(); }; sw.append(b); });
  host.append(Group('Look', [Row('Accent colour', 'Changes the buttons, switches and highlights.', sw)]));
  const upd = el('div', 'ctl'), uv = el('span', 'pathbox', 'v' + appVersion), ub = el('button', 'btn ghost sm', 'Check now'); ub.style.marginLeft = '8px';
  ub.onclick = () => runUpdate();
  upd.append(uv, ub);
  host.append(Group('Updates', [Row('Version', 'Checks the Doctorate Macros repository. We also check when the app opens.', upd)]));
  host.append(Group('Engine', [Row('AutoHotkey v2 location', 'The engine runs on AutoHotkey v2 (64-bit). A copy is bundled with the installer.', path)]));
  const confirmBtn = (label, doIt) => { const b = el('button', 'btn ghost sm', label); let t = 0; b.onclick = () => { if (!t) { b.textContent = 'Click again to confirm'; b.classList.add('danger'); t = setTimeout(() => { t = 0; b.textContent = label; b.classList.remove('danger'); }, 3500); } else { clearTimeout(t); t = 0; doIt(); } }; return b; };
  const od = el('button', 'btn ghost sm', 'Open data folder'); od.onclick = () => api.openData ? api.openData() : toast('Update the app to use this');
  const dataCtl = el('div', 'ctl'); dataCtl.append(od);
  const rs2 = confirmBtn('Reset stats', () => { life = { matches: 0, secs: 0, runs: 0 }; LS.set('life', life); applyStatus(); toast('Lifetime stats cleared'); });
  const rd = confirmBtn('Reset settings', () => { const keep = S.client.ahkpath; S = defaultSettings(); S.client.ahkpath = keep; api.saveSettings(S); applyAccent('ember'); $('#hotkeyChip').textContent = showKey(S.client.hotkey); renderMacros(); renderMoves(); renderSettings(); toast('Settings are back to defaults'); });
  rs2.style.marginLeft = '8px'; rd.style.marginLeft = '8px'; dataCtl.append(rs2, rd);
  host.append(Group('Your data', [Row('Files and resets', 'Settings and logs live in the data folder. Stats are kept on this PC only.', dataCtl)]));
}

// ---- logs
const kind = l => /error|failed|could not|not found/i.test(l) ? 'bad' : /Battle started|Used [RGVE]/.test(l) ? 'move' : /Match finished|Launch:|Clash:|clicked Continue/i.test(l) ? 'ok' : /Started|Stopped|Docked|Focus/.test(l) ? 'accent' : 'info';
const split = l => { const m = /^(\d\d:\d\d:\d\d)\s+(.*)$/.exec(l); return m ? [m[1], m[2]] : ['', l]; };
function evRow(l) { const [t, m] = split(l); const li = el('li', 'ev ' + kind(l)); li.innerHTML = `<time>${esc(t)}</time><i></i><span title="${esc(m)}">${esc(m)}</span>`; return li; }
function renderFeed() {
  const f = $('#feed'); f.innerHTML = '';
  const last = logs.slice(-40).reverse(); if (!last.length) { f.append(el('li', 'empty', 'Quiet so far. Hit Start macro and it shows up here.')); return; }
  last.forEach(l => f.append(evRow(l)));
}
function renderLogs() {
  const host = $('#page-logs'); host.innerHTML = '';
  const bar = el('div', 'logbar'), seg = el('div', 'seg');
  [['all', 'All'], ['move', 'Moves'], ['ok', 'Events'], ['bad', 'Errors']].forEach(([k, n]) => { const b = el('button', logFilter === k ? 'on' : '', n); b.onclick = () => { logFilter = k; renderLogs(); }; seg.append(b); });
  const acts = el('div', 'ctl'), cp = el('button', 'btn ghost sm', 'Copy all'), op = el('button', 'btn ghost sm', 'Open file'), cl = el('button', 'btn ghost sm', 'Clear');
  op.style.marginLeft = '8px'; cl.style.marginLeft = '8px';
  cp.onclick = async () => { try { await navigator.clipboard.writeText(logs.join('\n')); toast('Log copied. Paste it to share.'); } catch { toast('Could not copy. Use Open file instead.'); } }; op.onclick = () => api.openLog(); cl.onclick = async () => { await api.clearLogs(); logs = []; renderLogs(); renderFeed(); };
  acts.append(cp, op, cl); bar.append(seg, acts);
  const box = el('div', 'card logbox'), ul = el('ul', 'log-list');
  const shown = logs.filter(l => logFilter === 'all' || kind(l) === logFilter);
  if (!shown.length) ul.append(el('li', 'empty', 'No log lines.')); else shown.forEach(l => ul.append(evRow(l)));
  box.append(ul); host.append(bar, box); ul.scrollTop = ul.scrollHeight;
}

// ---- status
const fmt = s => `${Math.floor(s / 3600)}:${String(Math.floor(s % 3600 / 60)).padStart(2, '0')}:${String(s % 60).padStart(2, '0')}`;
const SCREENS = { hub: ['Hub', 'Waiting to queue'], battle: ['Battle', 'Defending with F'], victory: ['Victory', 'On the results screen'], playmenu: ['Play menu', 'Choosing a mode'], challenges: ['Challenges', 'Picking a boss'], splash: ['Start screen', 'Pressing a key to continue'], vs: ['Versus card', 'Match starting'], winner: ['Winner screen', 'Skipping to the results'], other: ['Other', 'Cutscene or prompt'] };
function applyStatus() {
  const s = status, on = s.online, run = on && s.running && !s.paused;
  const b = $('#badge'); b.className = 'badge ' + (!on ? 'off' : s.paused ? 'paused' : s.running ? 'running' : '');
  b.lastChild.textContent = !on ? 'Engine offline' : s.paused ? 'Paused' : s.running ? 'Running' : 'Idle';
  const sc = on && s.screen ? s.screen : null, info = SCREENS[sc];
  $('#tScreen').innerHTML = `<i class="sdot ${sc || ''}"></i><span>${info ? info[0] : '-'}</span>`;
  $('#tScreenSub').textContent = !on ? 'Engine not running' : s.roblox === 'missing' ? 'Can’t see Roblox' : info ? info[1] : 'Can’t see Roblox';
  const mm = on ? s.matches || 0 : 0, up = on ? s.uptime || 0 : 0;
  $('#tMatch').textContent = mm;
  $('#tMatchSub').textContent = run && up >= 90 && mm > 0 ? `~${Math.round(mm / up * 3600)}/hr · ${life.matches} total` : `${life.matches} all-time`;
  $('#tUp').textContent = fmt(up);
  $('#tUpSub').textContent = (run ? 'running' : on && s.paused ? 'paused' : 'stopped') + (life.secs + (run ? up : 0) > 0 ? ' · ' + hours(life.secs + (run ? up : 0)) + ' total' : '');
  trackLife(s); renderChips();
  const r = $('#btnRun'); r.textContent = s.running ? 'Stop macro' : 'Start macro'; r.className = 'btn big ' + (s.running ? 'stop' : 'primary'); r.disabled = !on;
  $('#btnDock').disabled = !on; $('#btnTest').disabled = !on;
  applyBanner();
}
function applyBanner() {
  const bn = $('#banner'), t = $('#bannerText'), btn = $('#bannerBtn');
  if (engine.state === 'missing') { bn.hidden = false; bn.className = 'banner bad'; t.textContent = 'AutoHotkey v2 is missing. Install it, or point us to AutoHotkey64.exe.'; btn.textContent = 'Browse'; btn.onclick = async () => { const p = await api.browseAhk(); if (p) { S.client.ahkpath = p; save(); await api.restartEngine(); } }; }
  else if (!status.online) { bn.hidden = false; bn.className = 'banner'; t.textContent = engine.msg || 'The engine is not responding.'; btn.textContent = 'Restart engine'; btn.onclick = () => api.restartEngine(); }
  else bn.hidden = true;
  const chip = $('#engineChip'); chip.className = 'engine-chip ' + (status.online ? 'ok' : 'bad'); chip.lastChild.textContent = status.online ? 'Engine ready' : 'Engine offline';
}

// ---- updates: check first, then ask. Nothing downloads until "Update now".
let updState = 'idle', updVersion = '', dlFailed = false;
const UPD_SUB = { idle: 'Find new versions', checking: 'Contacting the server', current: 'No new updates', available: 'Click to update now', downloading: 'Downloading…', error: 'Click to try again', app: 'Needs a fresh download' };
function setUpd(state, text, version) {
  updState = state; if (version) updVersion = version; const b = $('#updBtnSide'); if (!b) return;
  b.className = 'upd ' + state; b.disabled = state === 'checking' || state === 'downloading';
  b.querySelector('b').textContent = text;
  b.querySelector('small').textContent = state === 'available' ? 'Version ' + updVersion + ' found' : UPD_SUB[state];
  const bn = $('#updBanner'); bn.classList.remove('bad'); bn.hidden = state !== 'available' && state !== 'downloading';
  $('#updText').innerHTML = state === 'downloading' ? 'Downloading version ' + esc(updVersion) + '…' : '<b>Update available!</b> Version ' + esc(updVersion) + ' was found. Update now?';
  $('#updBtn').disabled = state === 'downloading'; $('#updLater').hidden = state === 'downloading';
}
function foundUpdate(v) { setUpd('available', 'Update available!', v); }
async function installUpdate() {
  if (updState !== 'available' && !(updState === 'error' && dlFailed)) return;
  dlFailed = false; $('#updBtn').textContent = 'Update now';
  setUpd('downloading', 'Updating…');
  let r; try { r = await api.downloadUpdate(); } catch (e) { r = { state: 'error', msg: e.message }; }
  if (r.state === 'ready') { toast('Update installed. Restarting…'); setTimeout(() => api.applyUpdate(), 600); }
  else {
    dlFailed = true; setUpd('error', 'Update failed'); toast('Update failed. See the message at the top.');
    $('#updBanner').hidden = false; $('#updBanner').classList.add('bad'); $('#updText').innerHTML = '<b>Update failed.</b> ' + esc(r.msg || 'Unknown error') + ' (also saved in update.log in the data folder)'; $('#updBtn').textContent = 'Try again'; $('#updBtn').disabled = false; $('#updLater').hidden = false;
  }
}
async function runUpdate() {
  if (updState === 'available' || (updState === 'error' && dlFailed)) return installUpdate();
  if (updState === 'checking' || updState === 'downloading') return;
  setUpd('checking', 'Checking…');
  let r; try { r = await api.checkUpdate(); } catch (e) { r = { state: 'error', msg: e.message }; }
  if (r.state === 'available') { foundUpdate(r.version); toast('Update available! Version ' + r.version); }
  else if (r.state === 'current') { setUpd('current', 'Latest Version'); toast('Latest Version (v' + r.version + ')'); }
  else if (r.state === 'needs-app') { setUpd('app', 'New app needed'); toast('Version ' + r.version + ' needs a fresh app download'); }
  else { setUpd('error', 'Check failed'); toast('Update check failed: ' + (r.msg || 'no connection')); }
}

async function runDetect() {
  const d = await api.detect(), sw = h => h ? `<span class="sw" style="background:#${esc(h)}"></span>#${esc(h)}` : '-';
  $('#modalTitle').textContent = 'Detection test';
  $('#modalBody').innerHTML = `<dl class="kv"><dt>Screen</dt><dd>${esc(d.screen || 'unknown')}</dd><dt>Hub pixels</dt><dd>${(d.hub || []).map(sw).join(' ') || '-'}</dd><dt>Battle pixels</dt><dd>${(d.battle || []).map(sw).join(' ') || '-'}</dd><dt>Victory pixels</dt><dd>${(d.victory || []).map(sw).join(' ') || '-'}</dd><dt>R ready points</dt><dd>${d.r ?? '-'} / 9</dd><dt>G ready points</dt><dd>${d.g ?? '-'} / 9</dd></dl>${d.win ? `<div class="detectx"><b>Challenge screens</b><dl class="kv"><dt>Window</dt><dd>${esc(d.win)}</dd><dt>Top tabs</dt><dd>${(d.tabs || []).length} found, at ${(d.tabs || []).join(', ') || '-'}</dd><dt>Lit tab</dt><dd>${d.tablit || 0} (6 = Evolve, -1 = none stands out, 0 = not this screen)</dd><dt>Boss tabs</dt><dd>${(d.boss || []).map(sw).join(' ')}</dd><dt>Boss lit</dt><dd>${d.bosslit || 0} (1 to 5)</dd><dt>Play menu</dt><dd>${(d.menu || []).map(sw).join(' ')}, purple button at ${d.playy || 'not found'}</dd><dt>Fight button</dt><dd>${esc(d.fight || 'none')}</dd></dl></div>` : ''}`;
  $('#modal').hidden = false; $('#modalOk').focus();
}

async function init() {
  buildNav(); appVersion = (await api.appInfo()).version; $('#ver').textContent = 'Doctorate Macros v' + appVersion;
  const m0 = SCHEMA.macros; const sel = $('#macroSel'); wireGames();
  const saved = await api.getSettings(), d = defaultSettings();
  if (saved) for (const k in d) S[k] = Object.assign({}, d[k], saved[k]);
  { const b = S[m0[0].id]; if (!b.moves13) { b.moves13 = 1; m0[0].moves.slots.forEach(sl => { if (sl.key === 'v' || sl.key === 'e') { b[sl.key + '_on'] = 1; if (!(+b[sl.key + '_cd'] > 0)) b[sl.key + '_cd'] = sl.cd; } }); api.saveSettings(S); } }
  { const b = S[m0[0].id]; if (!b.auto15) { b.auto15 = 1; b[m0[0].moves.beyKey] = m0[0].moves.defaultBey || 1; m0[0].moves.slots.forEach(sl => { if (!('' + b[sl.key + '_on'] in { 0: 1, 1: 1 })) b[sl.key + '_on'] = sl.on; if ((sl.key === 'v' || sl.key === 'e') && (+b[sl.key + '_cd'] === 20 || +b[sl.key + '_cd'] === 30)) b[sl.key + '_cd'] = sl.cd; if (b[sl.key + '_cd'] == null) b[sl.key + '_cd'] = sl.cd; }); api.saveSettings(S); } }
  applyAccent(S.client.accent || 'ember');
  $('#hotkeyChip').textContent = showKey(S.client.hotkey);
  $('#tMatchL').textContent = m0[0].statLabel;
  logs = await api.getLogs() || [];
  renderMacros(); renderMoves(); renderSettings(); renderFeed(); go('games'); applyStatus();
  engine = await api.engineInfo(); applyBanner();
  api.onStatus(s => { const was = status.running; status = s; applyStatus(); if (page === 'games' && was !== s.running) renderGames(); });
  api.onLog(l => { logs.push(l); if (logs.length > 500) logs.shift(); renderFeed(); if (page === 'logs') renderLogs(); });
  api.onUpdate(u => { if (updState === 'idle' || updState === 'current') foundUpdate(u.version); });
  $('#updBtnSide').onclick = runUpdate; setUpd('idle', 'Check updates');
  $('#updLater').onclick = () => { $('#updBanner').hidden = true; };
  $('#updBtn').onclick = installUpdate;
  api.onEngine(e => { engine = e; applyBanner(); });
  $('#btnRun').onclick = async () => { if (status.running) return api.stop(); if ((game.checks || []).includes('autoqueue') && macro().needsAutoQueue !== false && !aqOn) toast('Heads up: turn on Auto Queue in Roblox for hands-free farming'); runningMacro = macro().id; await setRunMacro(); api.start(runningMacro); };
  $('#btnDock').onclick = async () => { await api.dock(); toast('Docking Roblox'); };
  $('#btnTest').onclick = runDetect;
  $('#feedAll').onclick = () => go('logs');
  $('#modalOk').onclick = () => { $('#modal').hidden = true; };
  $('#modal').onclick = e => { if (e.target.id === 'modal') $('#modal').hidden = true; };
  document.addEventListener('keydown', e => { if (e.key === 'Escape') $('#modal').hidden = true; });
  $('#winMin').onclick = () => api.win('min'); $('#winMax').onclick = () => api.win('max'); $('#winClose').onclick = () => api.win('close');
}
init().then(() => {
  if (LS.get('welcomed', false)) return;
  $('#modalTitle').textContent = 'Welcome to Doctorate Macros';
  $('#modalBody').innerHTML = '<div class="welcome"><div><b>1</b><span>Pick your game on the home screen. Use the search bar once the list grows.</span></div><div><b>2</b><span>Open Roblox in <em>windowed</em> mode and get into the game. For Bey Rivals, turn <em>Auto Queue</em> on too.</span></div><div><b>3</b><span>Press <em>Start macro</em>, or use your hotkey. The app docks Roblox beside itself and takes it from there.</span></div></div>';
  $('#modalOk').textContent = 'Got it'; $('#modal').hidden = false; $('#modalOk').focus(); LS.set('welcomed', true);
  const prev = $('#modalOk').onclick; $('#modalOk').onclick = () => { $('#modalOk').textContent = 'Close'; $('#modalOk').onclick = prev; prev(); };
});
