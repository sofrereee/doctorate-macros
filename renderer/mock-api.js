// Demo bridge so the UI can be opened in a plain browser. Electron's preload defines window.api first, so this is skipped there.
if (!window.api) {
  const q = new URLSearchParams(location.search).get('demo') || 'idle';
  const sub = { status: [], log: [], engine: [], update: [] };
  const now = () => new Date().toTimeString().slice(0, 8);
  const lines = [
    '00:17:32  Docked Roblox beside the client (1068x600)',
    '00:17:35  Focus: Roblox activated',
    '00:17:35  Started: Bey Rivals: NPC farm',
    '00:17:36  Screen: hub',
    '00:17:36  First tick (hub): pressed F to enter the arena',
    '00:17:44  Launch: pressed Q as the ring closed (1 so far)',
    '00:17:52  Battle started: holding F',
    '00:17:55  Used R: Shield Shoot',
    '00:18:03  Clash dial found (14 points to watch)',
    '00:18:04  Clash: pressed Q on the green (1 so far)',
    '00:18:31  Victory screen: clicked Continue',
    '00:18:34  Match finished (1 so far)'
  ];
  let t0 = Date.now() - 754000;
  const running = q === 'running' || q === 'paused';
  window.api = {
    getSettings: async () => null,
    saveSettings: async () => true,
    start: async () => true, stop: async () => true, dock: async () => true,
    detect: async () => ({ screen: 'hub', hub: ['2CB523', '33B91F'], battle: ['1A2B3C', '5A1010'], victory: ['4D6F2A', '3C5B1D'], r: 5, g: 0, clash: 0 }),
    getLogs: async () => (q === 'idle' ? [] : lines),
    clearLogs: async () => true,
    openLog: async () => true,
    openData: async () => true,
    engineInfo: async () => ({ state: q === 'missing' ? 'missing' : 'ok', msg: '' }),
    restartEngine: async () => true,
    browseAhk: async () => null,
    setOnTop: async () => true,
    win: () => {},
    appInfo: async () => ({ version: '0.14.0' }),
    checkUpdate: async () => { await new Promise(r => setTimeout(r, 1100)); const m = new URLSearchParams(location.search).get('upd'); return m === 'ready' || m === 'available' || m === 'dlfail' ? { state: 'available', version: '0.13.2' } : m === 'error' ? { state: 'error', msg: 'Could not reach GitHub' } : { state: 'current', version: '0.14.0' }; },
    downloadUpdate: async () => { await new Promise(r => setTimeout(r, 1500)); if (new URLSearchParams(location.search).get('upd') === 'dlfail') return { state: 'error', msg: 'EPERM: operation not permitted, rename' }; return { state: 'ready', version: '0.13.2' }; },
    applyUpdate: async () => { location.reload(); },
    onUpdate: cb => sub.update.push(cb),
    onStatus: cb => sub.status.push(cb),
    onLog: cb => sub.log.push(cb),
    onEngine: cb => sub.engine.push(cb)
  };
  setInterval(() => {
    const st = q === 'offline' || q === 'missing'
      ? { online: false }
      : { online: true, running, paused: q === 'paused', screen: running ? 'battle' : 'hub', roblox: q === 'paused' ? 'beside' : running ? 'front' : 'beside', matches: running ? 3 : 0, uptime: running ? Math.floor((Date.now() - t0) / 1000) : 0 };
    sub.status.forEach(f => f(st));
  }, 500);
}
