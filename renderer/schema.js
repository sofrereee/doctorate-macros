// Single description of every setting. The pages are drawn from this, and the INI keys match the engine.
const SCHEMA = {
  version: 'v0.17 beta',
  // ADD A GAME: one entry here, plus its macro(s) below with game: '<same id>'. The home screen sorts, groups and searches automatically.
  games: [
    { id: 'bey-rivals', name: 'Bey Rivals', platform: 'Roblox', badge: 'Beta', tagline: 'Farm NPC matches and level up while you are away.', tags: ['beyblade', 'npc', 'farm', 'level', 'auto queue'], colors: ['#ff2d6f', '#6d3df5'], art: 'arena', checks: ['roblox', 'autoqueue'] }
  ],
  macros: [{
    id: 'bey',
    game: 'bey-rivals',
    name: 'Bey Rivals: NPC farm',
    statLabel: 'Matches played',
    sections: [
      { title: 'What it does', rows: [
        { key: 'skipvictory', label: 'Skip the victory screen', hint: 'Clicks Continue for you so the next match starts sooner.', type: 'bool', def: 1 },
        { key: 'autofocus', label: 'Keep Roblox in front', hint: 'If Roblox loses focus, pull it back every few seconds.', type: 'bool', def: 1 },
        { key: 'launch', label: 'Nail the launch ring', hint: 'Watches the ring and presses Q the moment it turns yellow.', type: 'bool', def: 1 },
        { key: 'clash', label: 'Win Clash minigames', hint: 'Spots the green zone and presses Q as the needle crosses it.', type: 'bool', def: 1 }
      ]},
      { title: 'Timing', rows: [
        { key: 'qtap', label: 'Q tap speed', hint: 'Time between Q taps on the aim and get-set prompts.', type: 'int', unit: 'ms', def: 700, min: 100, max: 5000, step: 50 },
        { key: 'hubstuck', label: 'Retry F when stuck on the hub', hint: 'How long to wait on the hub before pressing F again.', type: 'int', unit: 's', def: 45, min: 5, max: 300, step: 5 }
      ]}
    ],
    moves: {
      beyKey: 'beyname',
      hudKey: 'hudmoves',
      hudLabel: 'Use a move only when it is ready',
      hudHint: 'Reads the blue ready symbol on the R and G icons. V and E use their cooldown timer.',
      beys: [
        { name: 'Whirl Wyvern', auto: false, moves: { r: 'Shield Shoot', g: 'Shield Crash', v: 'Wyrm Guard', e: 'Iron Spirit', space: 'Xtreme Dash' } },
        { name: 'Auto (any bey, any move names)', auto: true, moves: { r: 'Move on R', g: 'Move on G', v: 'Move on V', e: 'Move on E', space: 'Xtreme Dash' } }
      ],
      defaultBey: 2,
      slots: [
        { key: 'r', on: 1, cd: 8, color: '#ff4d5e' },
        { key: 'g', on: 1, cd: 10, color: '#ffb02e' },
        { key: 'v', on: 1, cd: 6, color: '#a66bff' },
        { key: 'e', on: 1, cd: 6, color: '#27d3f5' },
        { key: 'space', on: 0, cd: 12, color: '#5ee08a' }
      ]
    }
  }]
};

function defaultSettings() {
  const s = { client: { hotkey: 'F6', poll: 400, ontop: 0, ahkpath: '', accent: 'ember', dockresize: 1, dockw: 440 } };
  for (const m of SCHEMA.macros) {
    const o = (s[m.id] = {});
    for (const sec of m.sections) for (const r of sec.rows) o[r.key] = r.def;
    o[m.moves.beyKey] = m.moves.defaultBey || 1;
    o[m.moves.hudKey] = 1;
    for (const sl of m.moves.slots) { o[sl.key + '_on'] = sl.on; o[sl.key + '_cd'] = sl.cd; }
  }
  return s;
}
