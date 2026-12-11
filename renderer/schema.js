// The Moves page structure is the same for every Bey Rivals macro; only the default intervals differ.
function beyMoves(cd) {
  return {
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
      { key: 'r', on: 1, cd: cd[0], color: '#ff4d5e' },
      { key: 'g', on: 1, cd: cd[1], color: '#ffb02e' },
      { key: 'v', on: 1, cd: cd[2], color: '#a66bff' },
      { key: 'e', on: 1, cd: cd[3], color: '#27d3f5' },
      { key: 'space', on: 0, cd: cd[4], color: '#5ee08a' }
    ]
  };
}

// Single description of every setting. The pages are drawn from this, and the INI keys match the engine.
const SCHEMA = {
  version: 'v0.18 beta',
  // ADD A GAME: one entry here, plus its macro(s) below with game: '<same id>'. The home screen sorts, groups and searches automatically.
  games: [
    { id: 'bey-rivals', name: 'Bey Rivals', platform: 'Roblox', badge: 'Beta', tagline: 'Farm NPC matches or Evolve bosses while you are away.', tags: ['beyblade', 'npc', 'farm', 'level', 'auto queue', 'challenge', 'evolve', 'boss'], colors: ['#ff2d6f', '#6d3df5'], art: 'arena', checks: ['roblox', 'autoqueue'] }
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
        { key: 'hubstuck', label: 'Retry F when stuck on the hub', hint: 'How long to wait on the hub before pressing F again.', type: 'int', unit: 's', def: 45, min: 5, max: 300, step: 5 },
        { key: 'clashlead', label: 'Clash timing: press early by', hint: 'Q is pressed this many milliseconds before the needle reaches the middle of the green. Raise it if you press too late, lower it if too early.', type: 'int', unit: 'ms', def: 45, min: 0, max: 200, step: 5 },
        { key: 'movepress', label: 'Presses per move', hint: 'Each move key is pressed this many times, in case one press is swallowed.', type: 'int', unit: 'x', def: 2, min: 1, max: 4, step: 1 },
        { key: 'movegap', label: 'Gap between those presses', hint: 'Milliseconds between the repeated presses.', type: 'int', unit: 'ms', def: 200, min: 50, max: 1000, step: 25 }
      ]}
    ],
    moves: beyMoves([8, 10, 6, 6, 12])
  }, {
    id: 'challenge',
    game: 'bey-rivals',
    name: 'Bey Rivals: Challenge farm',
    statLabel: 'Fights done',
    needsAutoQueue: false,
    sections: [
      { title: 'Challenge', rows: [
        { key: 'target', label: 'Boss to fight', hint: 'The Evolve challenge the macro picks every time. It opens Play, Challenges and Evolve, selects this boss and presses Fight.', type: 'choice', def: 1,
          options: ['God Valkyra (Volt)', 'Blaze Ragnarok (Rentaro)', 'Kreis Sathan (Ken)', 'Tempest Wyvern (Wakaya)', 'Drail Fafnir (Fray)'] }
      ]},
      { title: 'What it does', rows: [
        { key: 'autofocus', label: 'Keep Roblox in front', hint: 'If Roblox loses focus, pull it back every few seconds.', type: 'bool', def: 1 },
        { key: 'launch', label: 'Nail the launch ring', hint: 'Watches the ring and presses Q the moment it turns yellow.', type: 'bool', def: 1 },
        { key: 'clash', label: 'Win Clash minigames', hint: 'Finds the green zone each round and presses Q as the needle crosses it.', type: 'bool', def: 1 }
      ]},
      { title: 'Timing', rows: [
        { key: 'menudelay', label: 'Wait between menu clicks', hint: 'Raise this if the menus load slowly on your PC and clicks land too early.', type: 'int', unit: 'ms', def: 900, min: 300, max: 5000, step: 100 },
        { key: 'qtap', label: 'Q tap speed', hint: 'Time between Q taps on the aim and get-set prompts.', type: 'int', unit: 'ms', def: 700, min: 100, max: 5000, step: 50 },
        { key: 'clashlead', label: 'Clash timing: press early by', hint: 'Q is pressed this many milliseconds before the needle reaches the middle of the green. Raise it if you press too late, lower it if too early.', type: 'int', unit: 'ms', def: 45, min: 0, max: 200, step: 5 },
        { key: 'movepress', label: 'Presses per move', hint: 'Each move key is pressed this many times, in case one press is swallowed.', type: 'int', unit: 'x', def: 2, min: 1, max: 4, step: 1 },
        { key: 'movegap', label: 'Gap between those presses', hint: 'Milliseconds between the repeated presses.', type: 'int', unit: 'ms', def: 200, min: 50, max: 1000, step: 25 }
      ]}
    ],
    moves: beyMoves([5, 6, 5, 5, 12])
  }]
};

function defaultSettings() {
  const s = { client: { hotkey: 'F6', poll: 400, ontop: 0, ahkpath: '', accent: 'ember', dockresize: 1, dockw: 440 }, run: { macro: 'bey' } };
  for (const m of SCHEMA.macros) {
    const o = (s[m.id] = {});
    for (const sec of m.sections) for (const r of sec.rows) o[r.key] = r.def;
    o[m.moves.beyKey] = m.moves.defaultBey || 1;
    o[m.moves.hudKey] = 1;
    for (const sl of m.moves.slots) { o[sl.key + '_on'] = sl.on; o[sl.key + '_cd'] = sl.cd; }
  }
  return s;
}
