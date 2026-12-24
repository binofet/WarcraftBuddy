// The statistics page: fetches small JSON files beside it, draws, and keeps itself current.
'use strict';
const State = { range: null, preset: '24h', live: null, data: {}, loaded: {}, age: null };
const PRESETS = { '1h': 3600, '6h': 21600, '24h': 86400, '3d': 259200, 'all': null };
const $ = id => document.getElementById(id);
const sideColor = { alliance: 'var(--s1)', horde: 'var(--s8)' };

async function get(name) { const r = await fetch('data/' + name + '.json?t=' + Math.floor(Date.now() / 15000), { cache: 'no-store' }); if (!r.ok) throw new Error(name + ' ' + r.status); return r.json(); }
function range() { if (State.range) return State.range; const now = (State.live ? State.live.generated : Date.now() / 1000), sp = PRESETS[State.preset]; return sp ? [now - sp, now] : null; }
function card(title, note, cls) { const body = h('div', { class: 'body' }), c = h('div', { class: 'card ' + (cls || '') }, h('h3', {}, title), note ? h('p', { class: 'note' }, note) : null, body); c.body = body; c.src = t => { c.querySelector('.src') ? c.querySelector('.src').textContent = t : c.append(h('div', { class: 'src' }, t)); }; return c; }
function tile(label, id) { return h('div', { class: 'tile' }, h('b', { id: 't-' + id }, '–'), h('span', {}, label), h('em', { id: 'te-' + id }, '')); }
function setTile(id, v, extra) { const e = $('t-' + id); if (e) e.textContent = v; const x = $('te-' + id); if (x) x.textContent = extra || ''; }
function srcLine(what, ts) { return 'Source: ' + what + (ts ? ' · as of ' + Fmt.dt(ts) : ''); }
function zoom(r) { State.range = r; drawFilters(); redraw(); }
function per(points, idx, bucket, hours) { return points.map(p => [p[0], p[idx] * 3600 / bucket]); }

function drawFilters() {
  const f = $('filters'); f.replaceChildren(h('span', { class: 'lab' }, 'Time range'));
  for (const k of Object.keys(PRESETS)) f.append(h('button', { class: 'chip' + (!State.range && State.preset === k ? ' on' : ''), type: 'button', onclick: () => { State.preset = k; State.range = null; drawFilters(); redraw(); } }, k === 'all' ? 'All' : 'Last ' + k));
  if (State.range) f.append(h('button', { class: 'chip on', type: 'button', onclick: () => zoom(null) }, Fmt.dt(State.range[0]) + ' – ' + Fmt.dt(State.range[1]) + '  ×'));
  f.append(h('span', { class: 'hint' }, 'Drag across any chart over time to zoom all of them; double-click to reset.'));
}

const Sections = [
  { id: 'realm', title: 'Realm', needs: ['history'], build(sec) {
      sec.append(h('div', { class: 'tiles' }, tile('in a fight right now', 'combat'), tile('dead right now', 'dead'), tile('processor cores in use, of 64', 'cpu'), tile('memory, all players', 'mem'), tile('latency, median', 'lat'), tile('latency, 95th percentile', 'lat95'), tile('player processes', 'procs'), tile('quests handed in, last hour', 'hq')));
      const g = h('div', { class: 'grid' }); sec.append(g);
      this.c = { online: card('Characters in the world', 'One reading of every character each minute.', 'w8'), tick: card('Latest', 'Boss kills and battleground results.', 'w4'),
        cpu: card('Processor', 'Cores in use by all player processes together. The machine has 64 threads.'), mem: card('Memory', 'Resident memory of all player processes, in GB.'),
        lat: card('Latency', 'Round trip to the realm server as each player measures it, in ms: median and 95th percentile.'), busy: card('Fighting and dead', 'Characters in combat and characters dead at each reading.'),
        level: card('By level', 'Characters at each level, now.', 'w8'), kind: card('What they are doing', 'By the kind of scene each is in, now.', 'w4'),
        cls: card('By class', '', 'w4'), race: card('By race', 'Blue is Alliance, red is Horde.', 'w4'), side: card('By side and place', 'Characters per continent or instance, now.', 'w4'),
        map: card('Where they are', 'One dot per character on the two old-world continents. Light: level 1–19, mid: 20–49, dark: 50 and over. Characters inside instances and battlegrounds are not on this map.', 'w12') };
      for (const k in this.c) g.append(this.c[k]);
      this.c.map.body.append(h('canvas', { class: 'map', id: 'realm-map' }));
      this.c.tick.body.append(h('ul', { class: 'ticker', id: 'ticker' }));
      sec.append(h('p', { class: 'note' }, 'Not shown yet: the realm server\'s own tick time. It is not in any file this page reads; it is on the list.'));
    },
    live(L) {
      $('hero-n').textContent = L.online.toLocaleString('en');
      setTile('combat', Fmt.full(L.in_combat)); setTile('dead', Fmt.full(L.dead)); setTile('cpu', L.cpu == null ? '–' : L.cpu.toFixed(1)); setTile('mem', (L.mem_mb / 1024).toFixed(1) + ' GB');
      setTile('lat', L.lat_med == null ? '–' : L.lat_med + ' ms', L.lat_at ? 'read ' + Fmt.hm(L.lat_at) : ''); setTile('lat95', L.lat_p95 == null ? '–' : L.lat_p95 + ' ms'); setTile('procs', Fmt.full(L.procs)); setTile('hq', Fmt.full(L.hour.quests), L.hour.levelups + ' levels gained, ' + L.hour.deaths + ' deaths');
      const lv = []; for (let i = 1; i <= 80; i++) lv.push({ label: String(i), value: L.levels[i] || 0 });
      barChart(this.c.level.body, { items: lv, unit: 'characters', category: 'Level', labelPrefix: 'Level ', height: 200 }); this.c.level.src(srcLine('wb discover', L.at));
      const top = (o, n) => Object.entries(o).sort((a, b) => b[1] - a[1]).slice(0, n || 20);
      barChart(this.c.cls.body, { items: top(L.classes).map(([k, v]) => ({ label: k, value: v })), horizontal: true, unit: 'characters', category: 'Class' });
      const ALL = ['Human', 'Dwarf', 'Night Elf', 'Gnome', 'Draenei'];
      barChart(this.c.race.body, { items: top(L.races).map(([k, v]) => ({ label: k, value: v, color: ALL.includes(k) ? sideColor.alliance : sideColor.horde })), horizontal: true, unit: 'characters', category: 'Race' });
      const KN = { group: 'In a party or raid', solo: 'On their own', battleground: 'In a battleground' };
      barChart(this.c.kind.body, { items: top(L.kinds).map(([k, v]) => ({ label: KN[k] || k, value: v })), horizontal: true, unit: 'characters', category: 'Scene' });
      const MAPS = { 0: 'Eastern Kingdoms', 1: 'Kalimdor', 530: 'Outland and the new starting isles', 571: 'Northrend', 30: 'Alterac Valley', 529: 'Arathi Basin', 489: 'Warsong Gulch', 409: 'Molten Core', 469: 'Blackwing Lair', 309: "Zul'Gurub", 509: "Ruins of Ahn'Qiraj", 90: 'Gnomeregan', 36: 'The Deadmines', 34: 'The Stockade', 33: 'Shadowfang Keep', 48: 'Blackfathom Deeps', 47: 'Razorfen Kraul', 43: 'Wailing Caverns', 230: 'Blackrock Depths', 329: 'Stratholme' };
      barChart(this.c.side.body, { items: [{ label: 'Alliance', value: L.sides.alliance || 0, color: sideColor.alliance }, { label: 'Horde', value: L.sides.horde || 0, color: sideColor.horde }].concat(top(L.maps, 10).map(([k, v]) => ({ label: MAPS[k] || 'Map ' + k, value: v, color: 'var(--s3)' }))), horizontal: true, unit: 'characters', category: 'Side or place' });
      dotMap($('realm-map'), L.pts); this.c.map.src(srcLine('wb discover positions', L.at));
      $('ticker').replaceChildren(...L.ticker.slice(0, 9).map(t => h('li', {}, h('time', {}, Fmt.dt(t[0])), h('span', {}, t[3] + ' · ' + t[2]))));
    },
    draw(D) {
      const S = D.history.samples, r = range(), one = (card, idx, name, color, f, extra) => timeChart(card.body, Object.assign({ series: [{ name, color, data: S.map(p => [p[0], f ? f(p[idx]) : p[idx]]) }], range: r, onZoom: zoom }, extra || {}));
      one(this.c.online, 1, 'Characters', 'var(--s1)', null, { height: 300 }); this.c.online.src(srcLine('wb discover each minute; before this page, the old page\'s five-minute history', D.history.generated));
      one(this.c.cpu, 2, 'Cores', 'var(--s2)', null, { fmt: v => v.toFixed(1) }); one(this.c.mem, 3, 'GB', 'var(--s7)', v => v == null ? null : v / 1024, { fmt: v => v.toFixed(0) });
      timeChart(this.c.lat.body, { series: [{ name: 'Median', color: 'var(--s1)', data: S.map(p => [p[0], p[4]]) }, { name: '95th percentile', color: 'var(--s2)', data: S.map(p => [p[0], p[5]]) }], range: r, onZoom: zoom });
      timeChart(this.c.busy.body, { series: [{ name: 'In a fight', color: 'var(--s2)', data: S.map(p => [p[0], p[6]]) }, { name: 'Dead', color: 'var(--s8)', data: S.map(p => [p[0], p[7]]) }], range: r, onZoom: zoom });
      this.c.cpu.src(srcLine('process accounting of the player processes')); this.c.lat.src(srcLine('wb ps every five minutes'));
    } },

  { id: 'dungeons', title: 'Dungeons', needs: ['dungeons'], sub: 'Two five-player parties, one per side, work up through the dungeons by level. A dungeon counts as mastered at a clean full clear: every boss on the party\'s route, no wipe.',
    build(sec) { const g = h('div', { class: 'grid' }); sec.append(g);
      this.c = { mast: card('Mastery', '', 'w12'), runs: card('Every run', 'Click a run for its pulls and bosses.', 'w12'), detail: card('The selected run', 'Each bar is one pull: its length in seconds.', 'w12'), rate: card('Damage and healing per second', 'Per party, from the players\' own counters, averaged over each minute.', 'w12') };
      for (const k in this.c) g.append(this.c[k]); },
    draw(D) { const d = D.dungeons, G = { dga: 'Alliance party', dgh: 'Horde party', joel: "Owner's party" };
      const mr = d.mastery.rows || [];
      dataTable(this.c.mast.body, [{ k: 'dungeon', t: 'Dungeon' }, { k: 'levels', t: 'Levels' }, { k: 'party', t: 'Party' }, { k: 'status', t: 'Status', f: v => h('span', { class: 'badge' + (v === 'mastered' ? ' good' : v === 'in progress' ? ' live' : '') }, v) }, { k: 'note', t: 'Best run' }], mr);
      this.c.mast.src('Source: ' + (d.mastery.source || '') + ' As of ' + (d.mastery.as_of || '–') + ' (kept by hand, so it can lag the runs below).');
      const rows = d.runs.filter(r => r.instance && (r.fights.length || r.end)).map(r => { const s = r.stats || {}, f = r.fights; const gaps = []; for (let i = 1; i < f.length; i++) gaps.push(f[i][0] - (f[i - 1][0] + f[i - 1][1]));
        return { r, party: G[r.grp] || r.grp, instance: r.instance || '–', start: r.start, time: r.end ? (s.seconds || r.end - r.start) : null, state: r.end ? 'ended' : 'running', bosses: r.bosses.length, deaths: s.deaths != null ? s.deaths : r.dead, wipes: s.wipes, pulls: s.pulls != null ? s.pulls : f.length, gap: s.gap != null ? s.gap : (gaps.length ? gaps.sort((a, b) => a - b)[gaps.length >> 1] : null), fight: f.length ? f.reduce((a, x) => a + x[1], 0) / f.length : null }; }).reverse();
      const pick = row => { const r = row.r; this.c.detail.querySelector('h3').textContent = row.party + ' · ' + row.instance + ' · ' + Fmt.dt(r.start);
        barChart(this.c.detail.body, { items: r.fights.map((f, i) => ({ label: String(i + 1), value: f[1], color: r.bosses.some(b => b[0] >= f[0] - 2 && b[0] <= f[0] + f[1] + 5) ? 'var(--s2)' : 'var(--s1)' })), unit: 'seconds', category: 'Pull', labelPrefix: 'Pull ', height: 170 });
        this.c.detail.body.prepend(legend([{ name: 'Pull', color: 'var(--s1)' }, { name: 'Pull that ended with a boss down', color: 'var(--s2)' }], true));
        this.c.detail.body.append(h('p', { class: 'note' }, r.bosses.length ? 'Bosses: ' + r.bosses.map(b => b[1] + ' ' + Fmt.hm(b[0])).join(' · ') : 'No boss down in this run.')); };
      dataTable(this.c.runs.body, [{ k: 'start', t: 'Started', f: v => Fmt.dt(v) }, { k: 'party', t: 'Party' }, { k: 'instance', t: 'Dungeon' }, { k: 'state', t: 'State', f: v => h('span', { class: 'badge' + (v === 'running' ? ' live' : '') }, v) }, { k: 'time', t: 'Run time', n: 1, f: v => Fmt.dur(v) }, { k: 'bosses', t: 'Bosses', n: 1 }, { k: 'deaths', t: 'Deaths', n: 1 }, { k: 'wipes', t: 'Wipes', n: 1 }, { k: 'pulls', t: 'Pulls', n: 1 }, { k: 'gap', t: 'Between pulls', n: 1, f: v => v == null ? '–' : Math.round(v) + ' s' }, { k: 'fight', t: 'Mean pull', n: 1, f: v => v == null ? '–' : v.toFixed(0) + ' s' }], rows, { onPick: pick, sort: 'start' });
      this.c.runs.src(srcLine('the party leaders\' logs: "run N start", "run N end", "fight N over", "boss down"', d.generated)); if (rows.length) pick(rows[0]);
      const ser = []; let i = 0; for (const g in d.rate) { const v = d.rate[g], dmg = [], heal = []; for (let k = 1; k < v.length; k++) { const dt = v[k][0] - v[k - 1][0]; if (dt <= 0 || dt > 300) continue; const a = (v[k][1] - v[k - 1][1]) / dt, b = (v[k][2] - v[k - 1][2]) / dt; if (a >= 0) dmg.push([v[k][0], a]); if (b >= 0) heal.push([v[k][0], b]); } ser.push({ name: (G[g] || g) + ' damage', color: col(i++), data: dmg }, { name: (G[g] || g) + ' healing', color: col(i++), data: heal }); }
      timeChart(this.c.rate.body, { series: ser.slice(0, 6), range: range(), onZoom: zoom, fmt: Fmt.n }); this.c.rate.src(srcLine('wb discover damage and healing counters, differenced', d.generated)); } },

  { id: 'raids', title: 'Raids', needs: ['raids'], sub: 'Raid teams of AI characters. Molten Core fell on 23 December; the teams went on from there.',
    build(sec) { const g = h('div', { class: 'grid' }); sec.append(g);
      this.c = { first: card('First kills', 'Each dot is the first time a boss went down, by raid.', 'w12'), boss: card('Every boss', 'Tries counts the fights that opened on the boss itself, so a boss reached through its guards shows fewer tries than the raid needed. Best kill is the shortest killing fight.', 'w12'), runs: card('Every raid run', '', 'w12'), rate: card('Raid damage and healing per second', 'All raiders together, averaged over each minute.', 'w12') };
      for (const k in this.c) g.append(this.c[k]); },
    draw(D) { const d = D.raids, by = {}; for (const b of d.bosses) (by[b.instance || 'Unknown'] = by[b.instance || 'Unknown'] || []).push(b);
      stripChart(this.c.first.body, { rows: Object.keys(by).map((k, i) => ({ label: k, color: col(i), points: by[k].map(b => ({ t: b.first, name: b.boss, detail: b.leader + "'s raid" })) })) });
      dataTable(this.c.boss.body, [{ k: 'first', t: 'First kill', f: v => Fmt.dt(v) }, { k: 'boss', t: 'Boss' }, { k: 'instance', t: 'Raid' }, { k: 'leader', t: 'Led by' }, { k: 'tries', t: 'Tries', n: 1, f: v => v || '–' }, { k: 'kills', t: 'Kills', n: 1 }, { k: 'best_seconds', t: 'Best kill', n: 1, f: v => Fmt.dur(v) }, { k: 'best_deaths', t: 'Deaths in it', n: 1 }], d.bosses.slice().reverse(), { sort: 'first' });
      this.c.boss.src(srcLine('the raid leaders\' logs: "boss down", "fight N size=… first=…", "fight N over". Each line is dated from the machine clock it carries, not from the hour alone', d.generated));
      const rows = d.runs.filter(r => r.instance).map(r => ({ start: r.start, leader: r.leader, instance: r.instance, size: r.size, state: r.end ? 'ended' : 'running', time: r.end ? r.end - r.start : null, fights: r.fights.length, bosses: r.bosses.length, names: r.bosses.map(b => b[1]).join(', '), dead: r.dead })).reverse();
      dataTable(this.c.runs.body, [{ k: 'start', t: 'Started', f: v => Fmt.dt(v) }, { k: 'instance', t: 'Raid' }, { k: 'leader', t: 'Led by' }, { k: 'size', t: 'Raiders', n: 1 }, { k: 'state', t: 'State', f: v => h('span', { class: 'badge' + (v === 'running' ? ' live' : '') }, v) }, { k: 'time', t: 'Run time', n: 1, f: v => Fmt.dur(v) }, { k: 'fights', t: 'Fights', n: 1 }, { k: 'dead', t: 'Deaths', n: 1 }, { k: 'bosses', t: 'Bosses', n: 1 }, { k: 'names', t: 'Bosses down' }], rows, { sort: 'start', limit: 60 });
      const v = d.rate, dmg = [], heal = []; for (let k = 1; k < v.length; k++) { const dt = v[k][0] - v[k - 1][0]; if (dt <= 0 || dt > 300) continue; const a = (v[k][1] - v[k - 1][1]) / dt, b = (v[k][2] - v[k - 1][2]) / dt; if (a >= 0) dmg.push([v[k][0], a]); if (b >= 0) heal.push([v[k][0], b]); }
      timeChart(this.c.rate.body, { series: [{ name: 'Damage', color: 'var(--s1)', data: dmg }, { name: 'Healing', color: 'var(--s3)', data: heal }], range: range(), onZoom: zoom }); this.c.rate.src(srcLine('wb discover counters, differenced', d.generated)); } },

  { id: 'battlegrounds', title: 'Battlegrounds', needs: ['bg'], sub: 'Standing teams of AI characters play each other around the clock.',
    build(sec) { const g = h('div', { class: 'grid' }); sec.append(g); this.c = { tab: card('By battleground', 'Matches the page has seen end, and who won.', 'w12'), per: card('Matches ended per hour', '', 'w12') }; for (const k in this.c) g.append(this.c[k]);
      sec.append(h('ul', { class: 'soon' }, h('li', {}, 'Not shown yet: match length, captures, kills, and damage and healing by class and bracket. The logs give only "match over: side won"; the per-character counters exist and are being added to the history from now on.'))); },
    draw(D) { const G = D.bg.groups, rows = [], ser = [], r = range(); let i = 0;
      for (const k in G) { const m = G[k].matches, a = m.filter(x => x[1] === 'alliance').length, hd = m.filter(x => x[1] === 'horde').length; const gaps = []; for (let j = 1; j < m.length; j++) gaps.push(m[j][0] - m[j - 1][0]); gaps.sort((x, y) => x - y);
        rows.push({ title: G[k].title, n: m.length, a, hd, share: m.length ? a / m.length : null, gap: gaps.length ? gaps[gaps.length >> 1] : null, first: m.length ? m[0][0] : null, last: m.length ? m[m.length - 1][0] : null });
        const b = {}; for (const x of m) { const t = Math.floor(x[0] / 3600) * 3600; b[t] = (b[t] || 0) + 1; } ser.push({ name: G[k].title, color: col(i++), data: Object.keys(b).map(t => [+t, b[t]]).sort((x, y) => x[0] - y[0]) }); }
      dataTable(this.c.tab.body, [{ k: 'title', t: 'Battleground' }, { k: 'n', t: 'Matches', n: 1 }, { k: 'a', t: 'Alliance wins', n: 1 }, { k: 'hd', t: 'Horde wins', n: 1 }, { k: 'share', t: 'Alliance share', n: 1, f: v => v == null ? '–' : Math.round(v * 100) + '%' }, { k: 'gap', t: 'Median time between ends', n: 1, f: v => Fmt.dur(v) }, { k: 'first', t: 'Since', f: v => Fmt.dt(v) }, { k: 'last', t: 'Latest', f: v => Fmt.dt(v) }], rows, { sort: 'n' });
      this.c.tab.src(srcLine('"match over" lines in the teams\' logs; one match is counted once however many players report it', D.bg.generated));
      timeChart(this.c.per.body, { series: ser.slice(0, 8), range: r, onZoom: zoom }); } },

  { id: 'world', title: 'World', needs: ['history', 'world'], sub: 'The questers, residents and newcomers out in the open world.',
    build(sec) { const g = h('div', { class: 'grid' }); sec.append(g);
      this.c = { q: card('Quests handed in per hour', 'All groups together, counted in ten-minute steps.'), lv: card('Levels gained and deaths per hour', ''), act: card('How they spend their time', 'Share of all policy ticks in each activity, from the players\' own tallies.', 'w12'), kill: card('What kills them', 'Deaths by the creature that struck first, top 20.'), dl: card('Deaths by level', 'The level of the character at death.'), dm: card('Where they die', 'The latest 4,000 deaths in the open world.', 'w12') };
      for (const k in this.c) g.append(this.c[k]); this.c.dm.body.append(h('canvas', { class: 'map', id: 'death-map' }));
      sec.append(h('ul', { class: 'soon' }, h('li', {}, 'Not shown yet: experience per hour and professions. The lines exist in the logs ("xp level=…", "skinned one"); they are next.'))); },
    draw(D) { const H = D.history, W = D.world, r = range(), b = H.bucket;
      timeChart(this.c.q.body, { series: [{ name: 'Quests per hour', color: 'var(--s1)', data: per(H.world, 1, b) }], range: r, onZoom: zoom });
      timeChart(this.c.lv.body, { series: [{ name: 'Levels gained per hour', color: 'var(--s3)', data: per(H.world, 2, b) }, { name: 'Deaths per hour', color: 'var(--s8)', data: per(H.world, 3, b) }], range: r, onZoom: zoom });
      const K = H.act_keys, fold = { idle: 'Idle', rest: 'Resting', fight: 'Fighting', quest: 'Questing', errand: 'Errands', loot: 'Looting', explore: 'Travel', travel: 'Travel', dead: 'Dead or stuck', stuck: 'Dead or stuck' }, names = ['Questing', 'Fighting', 'Travel', 'Errands', 'Looting', 'Resting', 'Idle', 'Dead or stuck'];
      const act = H.act.filter(p => !r || (p[0] >= r[0] && p[0] <= r[1]));
      timeChart(this.c.act.body, { series: names.map((n, i) => ({ name: n, color: col(i), data: act.map(p => [p[0], K.reduce((a, k, j) => a + (fold[k] === n ? p[1 + j] : 0), 0)]) })), stack: true, share: true, onZoom: zoom, range: r, height: 240, table: false });
      this.c.act.src(srcLine('"stat" lines each player writes every 2,400 ticks', H.generated)); this.c.q.src(srcLine('"handing in quest" lines', H.generated)); this.c.lv.src(srcLine('"level N -> M" and "died at level" lines', H.generated));
      barChart(this.c.kill.body, { items: W.killers.slice(0, 20).map(k => ({ label: k[0], value: k[1], sub: ['mean level of the dead', String(k[2])] })), horizontal: true, unit: 'deaths', category: 'Creature', color: 'var(--s8)' });
      barChart(this.c.dl.body, { items: W.deaths_by_level.map(k => ({ label: String(k[0]), value: k[1] })), unit: 'deaths', category: 'Level', labelPrefix: 'Level ', height: 200 });
      this.c.kill.src(srcLine('"killed:" lines, ' + Fmt.full(W.deaths_total) + ' deaths since ' + Fmt.dt(W.since * b), W.generated));
      dotMap($('death-map'), W.death_points, { one: cssVar('--s8'), alpha: .35, r: 1.8 }); } },

  { id: 'economy', title: 'Economy', needs: [], sub: 'Characters make, offer and sell goods to each other. This experiment is new.', build(sec) { sec.append(h('ul', { class: 'soon' }, h('li', {}, 'Not in this version. Goods made, offered and sold, gold passed between characters and waiting time come from the economy lead\'s hourly table; it is the next section to be added.'))); } },
  { id: 'nets', title: 'Neural nets', needs: [], sub: 'A neural net plays some characters; each has a Lua twin for comparison.', build(sec) { sec.append(h('ul', { class: 'soon' }, h('li', {}, 'Not in this version. The comparison will show each measured window as it came out, "no gain" included.'))); } },

  { id: 'people', title: 'People', needs: ['people'], sub: 'Records, and a panel for any one character.',
    build(sec) { sec.append(h('div', { class: 'tiles', id: 'rec' })); const g = h('div', { class: 'grid' }); sec.append(g); this.c = { one: card('One character', 'Type a name.', 'w12'), tab: card('Leaders', 'Click a heading to sort. The top 60 by that column.', 'w12') }; for (const k in this.c) g.append(this.c[k]); },
    draw(D) { const P = D.people, C = P.cols, rows = P.rows.map(r => Object.fromEntries(C.map((c, i) => [c, r[i]])));
      const best = (k, lab, f) => { const r = rows.reduce((a, b) => ((b[k] || 0) > (a[k] || 0) ? b : a), rows[0] || {}); return h('div', { class: 'tile' }, h('b', {}, r.name || '–'), h('span', {}, lab), h('em', {}, f(r[k]) + ' · level ' + r.level + ' ' + (r.race || '') + ' ' + (r.class || ''))); };
      $('rec').replaceChildren(best('money', 'Richest', Fmt.gold), best('quests', 'Most quests handed in', Fmt.full), best('dist', 'Most travelled (since ' + Fmt.dt(P.dist_since) + ')', v => Fmt.n(v) + ' yd'), best('deaths', 'Most deaths', Fmt.full), best('damage', 'Most damage this session', Fmt.n), best('healing', 'Most healing this session', Fmt.n), best('levelups', 'Most levels gained', Fmt.full));
      const cols = [{ k: 'name', t: 'Name' }, { k: 'level', t: 'Level', n: 1 }, { k: 'race', t: 'Race' }, { k: 'class', t: 'Class' }, { k: 'money', t: 'Money', n: 1, f: Fmt.gold }, { k: 'quests', t: 'Quests', n: 1 }, { k: 'levelups', t: 'Levels gained', n: 1 }, { k: 'deaths', t: 'Deaths', n: 1 }, { k: 'dist', t: 'Travelled', n: 1, f: v => Fmt.n(v) + ' yd' }, { k: 'damage', t: 'Damage', n: 1, f: Fmt.n }, { k: 'healing', t: 'Healing', n: 1, f: Fmt.n }];
      const show = r => { this.c.one.body.querySelector('.person') && this.c.one.body.querySelector('.person').remove(); if (!r) return; const cell = (l, v) => h('div', {}, h('b', {}, v), h('span', {}, l));
        this.c.one.body.append(h('div', { class: 'person' }, cell('name', r.name), cell('level', r.level), cell('race and class', (r.race || '') + ' ' + (r.class || '')), cell('side', r.side || '–'), cell('money', Fmt.gold(r.money)), cell('quests handed in', Fmt.full(r.quests)), cell('levels gained', Fmt.full(r.levelups)), cell('deaths', Fmt.full(r.deaths)), cell('travelled', Fmt.n(r.dist) + ' yd'), cell('damage this session', Fmt.n(r.damage)), cell('healing this session', Fmt.n(r.healing)))); };
      if (!this.c.one.body.querySelector('input')) { const inp = h('input', { class: 'search', type: 'search', placeholder: 'Character name', 'aria-label': 'Character name', list: 'names' }); this.c.one.body.append(inp); inp.addEventListener('input', () => { const q = inp.value.trim().toLowerCase(); this.find(q); }); }
      this.find = q => show(q ? rows.find(r => r.name.toLowerCase() === q) || rows.find(r => r.name.toLowerCase().startsWith(q)) : null);
      dataTable(this.c.tab.body, cols, rows, { sort: 'quests', limit: 60, onPick: show }); this.c.tab.src(srcLine('logs (quests, levels, deaths, money) and wb discover (level, travel, damage, healing). Counts start where the logs start', P.generated)); } },
];

function redraw() { for (const S of Sections) if (State.loaded[S.id] && S.draw && S.needs.every(n => State.data[n])) { try { S.draw(State.data); } catch (e) { console.error(S.id, e); } } }
async function load(S) { if (State.loaded[S.id] === 'busy') return; State.loaded[S.id] = 'busy'; try { await Promise.all(S.needs.map(async n => { State.data[n] = await get(n); })); State.loaded[S.id] = true; if (S.draw) S.draw(State.data); } catch (e) { State.loaded[S.id] = false; console.error(e); } }
async function tickLive() { try { const L = await get('live'); Fmt.tz = L.tz; const first = !State.live; State.live = L; Sections[0].live(L); if (first) { drawFilters(); redraw(); } } catch (e) { console.error(e); } showAge(); }
function showAge() { const L = State.live, el = $('age'); if (!L) { $('age-text').textContent = 'no data'; el.className = 'age dead'; return; } const a = Date.now() / 1000 - L.at; $('age-text').textContent = 'data ' + Fmt.ago(Math.max(0, a)) + ' old'; el.className = 'age' + (a > 600 ? ' dead' : a > 150 ? ' stale' : ''); }
async function tickHeavy() { for (const S of Sections) if (State.loaded[S.id] === true) { State.loaded[S.id] = false; await load(S); } }

function init() {
  const main = $('main'), nav = $('nav');
  for (const S of Sections) {
    let sec = $(S.id); if (!sec) { sec = h('section', { id: S.id }); main.append(sec); }
    if (S.id !== 'realm') sec.append(h('h2', {}, S.title), S.sub ? h('p', { class: 'sub' }, S.sub) : null);
    S.build(sec); nav.append(h('a', { href: '#' + S.id, id: 'n-' + S.id }, S.title));
  }
  const io = new IntersectionObserver(es => { for (const e of es) if (e.isIntersecting) { const S = Sections.find(x => x.id === e.target.id); if (S && !State.loaded[S.id]) load(S); for (const a of nav.children) a.classList.toggle('on', a.id === 'n-' + e.target.id); } }, { rootMargin: '-20% 0px -60% 0px' });
  const pre = new IntersectionObserver(es => { for (const e of es) if (e.isIntersecting) { const S = Sections.find(x => x.id === e.target.id); if (S && !State.loaded[S.id]) load(S); } }, { rootMargin: '600px 0px' });
  for (const S of Sections) { io.observe($(S.id)); pre.observe($(S.id)); }
  $('theme').addEventListener('click', () => { const r = document.documentElement, dark = getComputedStyle(document.body).colorScheme === 'dark'; r.dataset.theme = dark ? 'light' : 'dark'; try { localStorage.setItem('theme', r.dataset.theme); } catch (e) {} redraw(); if (State.live) Sections[0].live(State.live); });
  try { const t = localStorage.getItem('theme'); if (t) document.documentElement.dataset.theme = t; } catch (e) {}
  drawFilters(); tickLive(); setInterval(tickLive, 30000); setInterval(showAge, 5000); setInterval(tickHeavy, 300000);
  let rz; addEventListener('resize', () => { clearTimeout(rz); rz = setTimeout(() => { redraw(); if (State.live) Sections[0].live(State.live); }, 200); });
}
init();
