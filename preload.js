const { contextBridge, ipcRenderer } = require('electron');
const on = ch => cb => ipcRenderer.on(ch, (_e, v) => cb(v));
contextBridge.exposeInMainWorld('api', {
  getSettings: () => ipcRenderer.invoke('settings:get'),
  saveSettings: s => ipcRenderer.invoke('settings:save', s),
  start: id => ipcRenderer.invoke('cmd', 'start', id),
  stop: () => ipcRenderer.invoke('cmd', 'stop'),
  dock: () => ipcRenderer.invoke('cmd', 'dock'),
  detect: () => ipcRenderer.invoke('detect'),
  getLogs: () => ipcRenderer.invoke('logs:get'),
  clearLogs: () => ipcRenderer.invoke('logs:clear'),
  openData: () => ipcRenderer.invoke('data:open'),
  openLog: () => ipcRenderer.invoke('logs:open'),
  engineInfo: () => ipcRenderer.invoke('engine:info'),
  restartEngine: () => ipcRenderer.invoke('engine:restart'),
  browseAhk: () => ipcRenderer.invoke('ahk:browse'),
  setOnTop: v => ipcRenderer.invoke('ontop', !!v),
  win: a => ipcRenderer.send('win', a),
  appInfo: () => ipcRenderer.invoke('app:info'),
  checkUpdate: () => ipcRenderer.invoke('update:check'),
  downloadUpdate: () => ipcRenderer.invoke('update:download'),
  applyUpdate: () => ipcRenderer.invoke('update:apply'),
  onUpdate: on('update'),
  onStatus: on('status'), onLog: on('log'), onEngine: on('engine')
});
