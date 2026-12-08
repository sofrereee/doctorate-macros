// Usage: node tools/check-update.js
// Downloads manifest.json and every file it lists from GitHub, the way the app does, and says exactly what is wrong.
const crypto = require('crypto');
const RAW = 'https://raw.githubusercontent.com/sofrereee/doctorate-macros/main/';
const get = async p => { const r = await fetch(RAW + p + '?t=' + Date.now()); if (!r.ok) throw new Error(p + ': HTTP ' + r.status); return Buffer.from(await r.arrayBuffer()); };
(async () => {
  const m = JSON.parse((await get('manifest.json')).toString());
  console.log('Version on GitHub:', m.version, '| needs app version', m.minApp, '\n');
  let bad = 0;
  for (const [p, h] of Object.entries(m.files)) {
    try {
      const b = await get(p), got = crypto.createHash('sha256').update(b).digest('hex');
      if (got === h) console.log('OK       ', p);
      else { bad++; console.log('MISMATCH ', p, b.includes('\r\n') ? '(the GitHub copy has Windows line endings)' : '(the GitHub copy is different from what the manifest expects)'); }
    } catch (e) { bad++; console.log('PROBLEM  ', p, e.message); }
  }
  console.log(bad ? '\n' + bad + ' problem file(s). Send me a screenshot of this.' : '\nEverything matches. The update files on GitHub are fine.');
})().catch(e => console.log('Could not reach GitHub:', e.message));
