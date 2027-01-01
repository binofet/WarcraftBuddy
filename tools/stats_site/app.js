// The statistics page: fetches small JSON files beside it, draws, and keeps itself current.
'use strict';
const MAPS = { 0: 'Eastern Kingdoms', 1: 'Kalimdor', 530: 'Outland and the new starting isles', 571: 'Northrend', 30: 'Alterac Valley', 529: 'Arathi Basin', 489: 'Warsong Gulch', 409: 'Molten Core', 469: 'Blackwing Lair', 309: "Zul'Gurub", 509: "Ruins of Ahn'Qiraj", 531: "Temple of Ahn'Qiraj", 90: 'Gnomeregan', 36: 'The Deadmines', 34: 'The Stockade', 33: 'Shadowfang Keep', 48: 'Blackfathom Deeps', 47: 'Razorfen Kraul', 43: 'Wailing Caverns', 230: 'Blackrock Depths', 329: 'Stratholme' };
const State = { range: null, preset: '24h', live: null, data: {}, loaded: {}, age: null };
const PRESETS = { '1h': 3600, '6h': 21600, '24h': 86400, '3d': 259200, 'all': null };
const $ = id => document.getElementById(id);
const sideColor = { alliance: 'var(--s1)', horde: 'var(--s8)' };

async function get(name) { const r = await fetch('data/' + name + '.json?t=' + Math.floor(Date.now() / 15000), { cache: 'no-store' }); if (!r.ok) throw new Error(name + ' ' + r.status); return r.json(); }
function range() { if (State.range) return State.range; const now = (State.live ? State.live.generated : Date.now() / 1000), sp = PRESETS[State.preset]; return sp ? [now - sp, now] : null; }
function card(title, note, cls) { const body = h('div', { class: 'body' }), c = h('div', { class: 'card ' + (cls || '') }, h('h3', {}, title), note ? h('p', { class: 'note' }, note) : null, body); c.body = body; c.src = t => { c.querySelector('.src') ? c.querySelector('.src').textContent = t : c.append(h('div', { class: 'src' }, t)); }; return c; }
// Whose number it is: the whole realm (every machine's characters together), each machine for itself, or something else.
const SCOPE = { all: 'All machines together', each: 'Machine by machine' };
function scoped(c, k) { c.querySelector('h3').append(' ', h('span', { class: 'badge scope' }, SCOPE[k] || k)); return c; }
const mainOf = L => (L.machines || []).find(m => m.main) || (L.machines || [])[0] || { name: 'the main machine' };
const gb = mb => (mb / 1024).toFixed(1) + ' GB';
// One block: the total, or one machine. Costs per character divide the programs of some characters by just those characters.
function block(title, badge, does, rows, cls) { return h('div', { class: 'machine ' + (cls || '') }, h('h4', {}, title, ' ', badge), h('p', { class: 'note' }, does), h('dl', {}, ...rows.filter(r => r[1] != null).flatMap(([k, v]) => [h('dt', {}, k), h('dd', {}, v)]))); }
function costs(c) { return [['Processor, characters\' programs', c.cpu == null ? null : c.cpu.toFixed(1) + (c.threads ? ' of ' + c.threads + ' threads' : ' threads')],
  ['Memory, characters\' programs', c.mem_mb == null ? null : gb(c.mem_mb)],
  ['Processor per 100 characters', c.cpu == null || !c.chars ? null : (c.cpu / c.chars * 100).toFixed(2) + ' threads'], ['Memory per character', c.mem_mb == null || !c.chars ? null : (c.mem_mb / c.chars).toFixed(0) + ' MB']]; }
function machineBlocks(L) { const P = L.players || {}, MM = L.machines || [], off = MM.filter(m => !m.seen);
  return [block('All machines', h('span', { class: 'badge scope' }, 'total'), MM.filter(m => m.chars).length + ' of ' + MM.length + ' machines play characters' + (off.length ? '; not seen now, and not in this total: ' + off.map(m => m.name).join(', ') : '') + '.', [['Characters', Fmt.full(L.online)]].concat(costs(P)), 'total')]
    .concat(MM.map(m => m.seen ? block(m.name, h('span', { class: 'badge good' }, 'seen'), m.does, [['Characters', Fmt.full(m.chars) + (m.lives > m.chars ? ' of ' + Fmt.full(m.lives) + ' who live there' : '')]].concat(m.chars ? costs(m) : [], [
        ['Whole machine, threads with work', m.busy == null ? (m.chars ? null : 'not measured') : m.busy.toFixed(1) + (m.threads ? ' of ' + m.threads : '')],
        ['Realm server on it', m.main && L.srv_cpu != null ? L.srv_cpu.toFixed(1) + ' threads, ' + (L.srv_mem_mb == null ? '–' : gb(L.srv_mem_mb)) : null],
        ['Characters whose log is read', m.logs == null || !m.chars ? null : Fmt.full(m.logs) + ' of ' + Fmt.full(m.chars)]]))
      : block(m.name, h('span', { class: 'badge' }, 'not seen since ' + Fmt.dt(m.at)), m.does, [['Characters', m.lives ? Fmt.full(m.lives) + ' lived there when it was last seen. They are not lost: they are away until it is back, or play on from another machine and are counted there.' : 'none lived there']], 'off'))); }
function notCounted(L) { const miss = (L.machines || []).filter(m => m.seen && m.logs != null && m.chars && m.logs < m.chars * .98).map(m => Fmt.full(m.chars - m.logs) + ' on ' + m.name);
  return 'Characters, levels, places, fights, travel, damage and healing, and the measured matches come from one reading of everybody, on every machine. Quests, levels gained, deaths, experience, how they spend their time, the economy, dungeon and raid runs, and who won a match come from the characters\' logs. '
    + (miss.length ? 'No log line of the last half hour was read here from ' + miss.join(' and ') + ': what those characters do is missing from these counts.' : (L.machines || []).some(m => m.logs != null) ? 'The logs of all machines are being read.' : '')
    + ' While a machine cannot be seen, what its characters write is missing until its log arrives.'; }
// The numbered lines on a chart, told below it.
function markNote(c, marks, r) { let e = c.querySelector('ol.marks'); if (e) e.remove(); const M = marks.filter(m => !r || (m.t >= r[0] && m.t <= r[1])); if (!M.length) return;
  c.body.after(h('ol', { class: 'marks' }, ...M.map(m => h('li', { value: m.n }, h('time', {}, Fmt.dt(m.t)), m.text)))); }
function chips(opts, cur, on) { const w = h('span', { class: 'chips' }); for (const [k, t] of opts) w.append(h('button', { class: 'chip' + (k === cur ? ' on' : ''), type: 'button', onclick: () => on(k) }, t)); return w; }
function tile(label, id) { return h('div', { class: 'tile' }, h('b', { id: 't-' + id }, '–'), h('span', {}, label), h('em', { id: 'te-' + id }, '')); }
function setTile(id, v, extra) { const e = $('t-' + id); if (e) { e.textContent = v; e.parentNode.hidden = (v == null || v === '–'); } const x = $('te-' + id); if (x) x.textContent = extra || ''; }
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
  { id: 'realm', title: 'Realm', needs: ['history'], mapMode: 'level', build(sec) {
      const strip = h('div', { class: 'strip' }, h('div', { class: 'eyebrow' }, 'Happening now'), h('ul', { class: 'ticker', id: 'ticker' }));
      sec.querySelector('.hero').append(strip);
      sec.append(h('div', { class: 'tiles' }, tile('processor threads, all characters on all machines', 'cpu'), tile('processor threads, realm server alone', 'scpu'), tile('memory, all characters on all machines', 'mem'), tile('memory, realm server alone', 'smem'), tile('in a fight right now, whole realm', 'combat'), tile('quests handed in, last hour, whole realm', 'hq')));
      const g = h('div', { class: 'grid' }); sec.append(g);
      this.c = { machines: card('The machines', 'What each computer does for the realm, at the last reading. What a character costs depends on the machine and on what its characters are doing.', 'w12'), map: card('Where they are, right now', '', 'w12'), online: card('Characters in the world', 'Everybody on every machine, read once a minute; and how many each machine plays.', 'w12'),
        cpu: card('Processor', 'Threads in use by the characters\' programs, all machines together and each by itself, and by the realm server.'), mem: card('Memory', 'Resident memory in GB of the characters\' programs, all machines together and each by itself, and of the realm server.'),
        busy: card('Fighting and dead', 'Characters in combat and characters dead at each reading.'),
        level: card('By level', 'Characters at each level, now.', 'w8'), kind: card('What they are doing', 'By the kind of scene each is in, now.', 'w4'),
        cls: card('By class', '', 'w4'), race: card('By race', 'Blue is Alliance, red is Horde.', 'w4'), side: card('By side and place', 'Characters per continent or instance, now.', 'w4') };
      for (const k in this.c) g.append(scoped(this.c[k], ['machines', 'cpu', 'mem', 'online'].includes(k) ? 'each' : 'all'));
      this.c.map.body.append(h('div', { id: 'map-tools', class: 'maptools' }), h('canvas', { class: 'map big', id: 'realm-map' }));
    },
    drawMap() { const L = State.live; if (!L) return; const me = this;
      $('map-tools').replaceChildren(h('span', { class: 'lab' }, 'Colour by'), chips([['level', 'Level'], ['side', 'Side']], this.mapMode, k => { me.mapMode = k; me.drawMap(); }),
        legend(this.mapMode === 'side' ? [{ name: 'Alliance', color: 'var(--s1)' }, { name: 'Horde', color: 'var(--s8)' }] : [{ name: 'Level 1–19', color: 'var(--q1)' }, { name: '20–49', color: 'var(--q2)' }, { name: '50 and over', color: 'var(--q3)' }], true));
      dotMap($('realm-map'), L.pts, { mode: this.mapMode, towns: true, hover: true });
      this.c.map.querySelector('.note') || this.c.map.insertBefore(h('p', { class: 'note' }, ''), this.c.map.body);
      this.c.map.querySelector('.note').textContent = L.pts.length.toLocaleString('en') + ' of ' + L.online.toLocaleString('en') + ' characters are out in the open world; one dot each. The rest are inside dungeons, raids and battlegrounds. Hover a dot for who it is.';
      this.c.map.src(srcLine('wb discover positions', L.at)); },
    live(L) {
      $('hero-n').textContent = L.online.toLocaleString('en');
      const P = L.players || {}, MM = L.machines || [], own = MM.filter(m => m.chars), main = mainOf(L).name, parts = (k, f) => own.every(m => m[k] != null) ? own.map(m => m.name + ' ' + f(m[k])).join(', ') : '';
      if (own.length) $('where').textContent = (own.length > 1 ? own.length + ' computers play them: ' : 'One computer plays them: ') + own.map(m => m.name + ' ' + Fmt.full(m.chars)).join(', ') + '. The realm server runs on ' + main + '.';
      setTile('cpu', P.cpu == null ? null : P.cpu.toFixed(1), parts('cpu', v => v.toFixed(1))); setTile('scpu', L.srv_cpu == null ? null : L.srv_cpu.toFixed(1), 'on ' + main + ', one program for the whole world');
      setTile('mem', P.mem_mb == null ? null : gb(P.mem_mb), parts('mem_mb', gb)); setTile('smem', L.srv_mem_mb == null ? null : gb(L.srv_mem_mb), 'on ' + main);
      this.c.machines.body.replaceChildren(h('div', { class: 'machines' }, ...machineBlocks(L)), h('p', { class: 'note' }, h('b', {}, 'What is counted. '), notCounted(L)));
      this.c.machines.src(srcLine('each machine\'s own reading, once a minute. "Threads with work" is everything that runs on a machine, whatever it is for', L.at));
      setTile('combat', Fmt.full(L.in_combat), L.dead + ' dead at this moment'); setTile('hq', Fmt.full(L.hour.quests), Fmt.full(L.hour.levelups) + ' levels gained, ' + Fmt.full(L.hour.deaths) + ' deaths, from the logs');
      const lv = []; for (let i = 1; i <= 80; i++) lv.push({ label: String(i), value: L.levels[i] || 0 });
      barChart(this.c.level.body, { items: lv, unit: 'characters', category: 'Level', labelPrefix: 'Level ', height: 200 }); this.c.level.src(srcLine('wb discover', L.at));
      const top = (o, n) => Object.entries(o).sort((a, b) => b[1] - a[1]).slice(0, n || 20);
      barChart(this.c.cls.body, { items: top(L.classes).map(([k, v]) => ({ label: k, value: v })), horizontal: true, unit: 'characters', category: 'Class' });
      const ALL = ['Human', 'Dwarf', 'Night Elf', 'Gnome', 'Draenei'];
      barChart(this.c.race.body, { items: top(L.races).map(([k, v]) => ({ label: k, value: v, color: ALL.includes(k) ? sideColor.alliance : sideColor.horde })), horizontal: true, unit: 'characters', category: 'Race' });
      const KN = { group: 'In a party or raid', solo: 'On their own', battleground: 'In a battleground' };
      barChart(this.c.kind.body, { items: top(L.kinds).map(([k, v]) => ({ label: KN[k] || k, value: v })), horizontal: true, unit: 'characters', category: 'Scene' });
      barChart(this.c.side.body, { items: [{ label: 'Alliance', value: L.sides.alliance || 0, color: sideColor.alliance }, { label: 'Horde', value: L.sides.horde || 0, color: sideColor.horde }].concat(top(L.maps, 10).map(([k, v]) => ({ label: MAPS[k] || 'Map ' + k, value: v, color: 'var(--s3)' }))), horizontal: true, unit: 'characters', category: 'Side or place' });
      this.drawMap();
      const ICON = { boss: '☠', match: '⚑', level: '▲', clear: '✓' };
      let nm = 0, nl = 0; const tk = L.ticker.filter(t => t[1] === 'match' ? nm++ < 2 : t[1] === 'level' ? nl++ < 2 : true).slice(0, 7);
      if (L.last_run && !tk.some(t => t[1] === 'clear' || t[1] === 'ended')) tk.splice(6, 1, L.last_run);      // the newest finished run keeps the last line
      $('ticker').replaceChildren(...tk.map(t => h('li', {}, h('time', {}, Fmt.hm(t[0])), h('i', { class: 'ic ' + t[1] }, ICON[t[1]] || '·'), h('span', {}, h('b', {}, t[1] === 'boss' ? t[3] + ' down' : t[1] === 'level' ? t[2] + ' ' + t[3] : t[1] === 'match' ? t[3][0].toUpperCase() + t[3].slice(1) : t[3][0].toUpperCase() + t[3].slice(1)), t[1] === 'level' ? '' : ' · ' + t[2]))));
    },
    draw(D) {
      const S = D.history.samples, r = range();
      const marks = (D.history.marks || []).map((m, i) => ({ t: m[0], text: m[1], n: i + 1 })), MS = Object.entries(D.history.machines || {}), hue = ['var(--s3)', 'var(--s4)', 'var(--s5)', 'var(--s6)', 'var(--s7)', 'var(--s8)'];
      // a machine keeps its colour on every chart; the total is always the first
      const lines = (name, total, k, f, server) => [{ name, color: 'var(--s1)', data: total }].concat(MS.map(([n, v], i) => ({ name: n, color: hue[i % hue.length], data: v.map(p => [p[0], p[k] == null ? null : f(p[k])]) })), server ? [{ name: 'Realm server', color: 'var(--s2)', data: server }] : []);
      const same = v => v, g = v => v / 1024;
      timeChart(this.c.online.body, { series: lines('All machines', S.map(p => [p[0], p[1]]), 1, same), range: r, onZoom: zoom, height: 260, marks });
      this.c.online.src(srcLine('wb discover each minute; before 24 Dec 15:25, the old page\'s five-minute history', D.history.generated));
      timeChart(this.c.cpu.body, { series: lines('All machines', S.filter(p => p[3] != null).map(p => [p[0], p[10]]), 2, same, S.map(p => [p[0], p[8]])), range: r, onZoom: zoom, fmt: v => v.toFixed(0), tipFmt: v => v.toFixed(1), marks });
      timeChart(this.c.mem.body, { series: lines('All machines', S.map(p => [p[0], p[11] == null ? null : g(p[11])]), 3, g, S.map(p => [p[0], p[9] == null ? null : g(p[9])])), range: r, onZoom: zoom, fmt: v => v.toFixed(0), tipFmt: v => v.toFixed(1), marks });
      for (const k of ['online', 'cpu', 'mem']) markNote(this.c[k], marks, r);
      timeChart(this.c.busy.body, { series: [{ name: 'In a fight', color: 'var(--s2)', data: S.map(p => [p[0], p[6]]) }, { name: 'Dead', color: 'var(--s8)', data: S.map(p => [p[0], p[7]]) }], range: r, onZoom: zoom });
      this.c.cpu.src(srcLine('each machine\'s process accounting of its characters\' programs, once a minute, from 24 Dec 15:26; the realm server from its container\'s own counter'));
    } },

  { id: 'economy', title: 'Economy', needs: ['economy'], sub: 'Some characters are artisans: they gather herbs and ore, brew and sew, and other characters order from them, pay in copper and wait for the post. Nobody tells a buyer to buy or a seller to sell. The experiment is days old and small; the numbers are what happened, not a forecast.',
    build(sec) { sec.append(h('div', { class: 'tiles', id: 'eco-tiles' })); const g = h('div', { class: 'grid' }); sec.append(g);
      this.c = { notes: card('Changes and firsts', 'The numbered lines on the charts below.', 'w12'), flow: card('Goods per hour', 'Gathered from plants and veins, made by artisans, and sold and paid for. "Made" is too low in the early hours: until a client update, only the first and every fifth brew was logged.', 'w12'),
        side: card('Sold per hour, by the seller\'s side', 'Pieces sold and paid for.'), cu: card('Money between characters per hour', 'In gold; 1 gold is 10,000 copper.'),
        ord: card('Orders per hour', 'Asked, filled, refused, and never arrived.'), wait: card('Buyers\' waiting time', 'Minutes from order to goods in hand: median and longest of each hour.'),
        look: card('Looking for a seller', 'Share of looks at the sellers\' board that found nobody selling.'), offer: card('On offer', 'Pieces in stock on the sellers\' boards, read each minute.'), onow: card('On offer now', 'Every good on a seller\'s board at the last reading.', 'w12'),
        price: card('Prices paid', 'Copper for one piece, each lot a dot; the four most sold goods. Sellers set their prices; a flat row of dots means that price has not moved. The time axis starts at the first sale in the chosen range.', 'w12'), ptab: card('Prices by good', 'Copper for one piece.', 'w12'),
        sell: card('Who sells', 'Every character who was paid for goods.', 'w12'), make: card('Who makes', 'Every artisan who made something, with side.', 'w12'),
        made: card('Most made', '', 'w4'), sold: card('Most sold', '', 'w4'), gath: card('Most gathered', '', 'w4'), tab: card('Hour by hour', '', 'w12') };
      for (const k in this.c) g.append(this.c[k]); },
    draw(D) { const E = D.economy, H = E.hours, r = range(), S = (k, f) => H.map(x => [x.t + 1800, f ? f(x) : x[k]]), sum = k => H.concat(E.now_hour ? [E.now_hour] : []).reduce((a, x) => a + (x[k] || 0), 0);
      const tsOf = t => { const m = /(\d+)-(\d+)-(\d+) (\d+):(\d+)(?::(\d+))?/.exec(t); return m ? Date.UTC(+m[1], m[2] - 1, +m[3], +m[4], +m[5], +(m[6] || 0)) / 1000 - Fmt.tz : null; };
      const N = E.notes || {}, marks = (N.changes || []).map(x => ({ t: tsOf(x.at), text: x.text, side: x.side, kind: 'Change' })).concat((N.firsts || []).map(x => ({ t: tsOf(x.at), text: x.text, kind: 'First' }))).filter(x => x.t).sort((a, b) => a.t - b.t); marks.forEach((m, i) => m.n = i + 1);
      this.c.notes.body.replaceChildren(marks.length ? h('ol', { class: 'marks' }, marks.map(m => h('li', {}, h('time', {}, Fmt.dt(m.t)), h('span', { class: 'badge' }, m.kind + (m.side ? ' · ' + m.side : '')), ' ' + m.text))) : h('p', { class: 'note' }, 'None recorded yet.'));
      this.c.notes.src('Source: the economy lead\'s notes, as of ' + (N.as_of || '–') + '.');
      const T = (lab, v, ex) => h('div', { class: 'tile' }, h('b', {}, v), h('span', {}, lab), h('em', {}, ex || '')), last = H[H.length - 1] || {}, of = E.offer.length ? E.offer[E.offer.length - 1] : null;
      $('eco-tiles').replaceChildren(T('goods sold and paid for', Fmt.full(sum('sold')), 'since ' + (H.length ? Fmt.dt(H[0].t) : '–')), T('goods made', Fmt.full(sum('made'))), T('plants and veins gathered', Fmt.full(sum('gathered'))), T('gold between characters', (sum('copper') / 10000).toFixed(1) + ' g'),
        T('sellers paid so far', String(E.sellers.length), E.sellers.filter(x => x.side === 'alliance').length + ' Alliance, ' + E.sellers.filter(x => x.side === 'horde').length + ' Horde'), T('artisans who made goods', String(E.makers.length), E.makers.filter(x => x.side === 'alliance').length + ' Alliance, ' + E.makers.filter(x => x.side === 'horde').length + ' Horde'),
        T('median wait, last full hour', last.wait_median == null ? '–' : last.wait_median + ' min', last.t ? 'hour from ' + Fmt.hm(last.t) + ', longest ' + last.wait_max + ' min' : ''), T('pieces on offer now', of ? Fmt.full(of[3]) : '–', of ? of[2] + ' kinds on ' + of[1] + ' boards, ' + of[4] + 'c to ' + of[5] + 'c' : ''));
      const tc = (c, o) => timeChart(c.body, Object.assign({ range: r, onZoom: zoom, marks }, o));
      tc(this.c.flow, { series: [{ name: 'Gathered', color: 'var(--s6)', data: S('gathered') }, { name: 'Made', color: 'var(--s1)', data: S('made') }, { name: 'Sold and paid', color: 'var(--s2)', data: S('sold') }] });
      tc(this.c.side, { series: [{ name: 'Alliance sellers', color: 'var(--s1)', data: S('sold_alliance') }, { name: 'Horde sellers', color: 'var(--s8)', data: S('sold_horde') }] });
      tc(this.c.ord, { series: [{ name: 'Asked', color: 'var(--s1)', data: S('asked') }, { name: 'Filled', color: 'var(--s3)', data: S('filled') }, { name: 'Refused', color: 'var(--s4)', data: S('refused') }, { name: 'Never arrived', color: 'var(--s8)', data: S('never_came') }] });
      tc(this.c.cu, { series: [{ name: 'Gold', color: 'var(--s4)', data: S('copper', x => x.copper / 10000) }], fmt: v => v.toFixed(1), tipFmt: v => v.toFixed(2) + ' g' });
      tc(this.c.wait, { series: [{ name: 'Median', color: 'var(--s1)', data: S('wait_median') }, { name: 'Longest', color: 'var(--s2)', data: S('wait_max') }], tipFmt: v => Math.round(v) + ' min' });
      tc(this.c.look, { series: [{ name: 'Found no seller', color: 'var(--s8)', data: H.filter(x => x.looks > 0).map(x => [x.t + 1800, x.no_seller / x.looks * 100]) }], fmt: v => Math.round(v) + '%', tipFmt: v => Math.round(v) + '%' });
      tc(this.c.offer, { series: [{ name: 'Pieces in stock', color: 'var(--s3)', data: E.offer.map(o => [o[0], o[3]]) }] }); this.c.offer.src(srcLine('the sellers\' boards, from ' + (E.offer.length ? Fmt.dt(E.offer[0][0]) : 'now') + '. Goods are listed there by number, so no names yet', E.generated));
      dataTable(this.c.onow.body, [{ k: 'name', t: 'Good', f: (v, x) => v || 'item no. ' + x.entry }, { k: 'side', t: 'Side', f: v => ({ alliance: 'Alliance', horde: 'Horde' })[v] || '–' }, { k: 'price', t: 'Price for one', n: 1, f: v => v + 'c' }, { k: 'stock', t: 'In stock', n: 1 }, { k: 'boards', t: 'Sellers offering', n: 1 }], E.offer_now || [], { sort: 'stock' });
      this.c.onow.src('A good shows by its number until its seller\'s board carries the name.');
      const P = E.prices.slice(0, 4);
      tc(this.c.price, { points: true, fit: true, series: P.map((x, i) => ({ name: x.item, color: col(i), data: x.points })), tipFmt: v => Math.round(v) + 'c', height: 240 });
      dataTable(this.c.ptab.body, [{ k: 'item', t: 'Good' }, { k: 'pieces', t: 'Pieces sold', n: 1 }, { k: 'lots', t: 'Lots', n: 1 }, { k: 'low', t: 'Lowest', n: 1, f: v => v + 'c' }, { k: 'median', t: 'Median', n: 1, f: v => v + 'c' }, { k: 'high', t: 'Highest', n: 1, f: v => v + 'c' }], E.prices, { sort: 'pieces' });
      const few = l => l.map(x => x[0] + ' ' + x[1]).join(', ') || '–', SD = { alliance: 'Alliance', horde: 'Horde' };
      dataTable(this.c.sell.body, [{ k: 'name', t: 'Seller' }, { k: 'side', t: 'Side', f: v => SD[v] || '–' }, { k: 'class', t: 'Class' }, { k: 'sold', t: 'Pieces sold', n: 1 }, { k: 'lots', t: 'Lots', n: 1 }, { k: 'copper', t: 'Earned', n: 1, f: Fmt.gold }, { k: 'first', t: 'First goods received by a buyer', f: v => Fmt.dt(v) }, { k: 'last', t: 'Latest', f: v => Fmt.dt(v) }, { k: 'items', t: 'Sells', f: few, w: 1 }], E.sellers, { sort: 'sold' });
      this.c.sell.src('The owner\'s own companions were the first sellers and are shown as one row; the other rows are residents who sell on their own.');
      dataTable(this.c.make.body, [{ k: 'name', t: 'Artisan' }, { k: 'side', t: 'Side', f: v => SD[v] || '–' }, { k: 'made', t: 'Pieces made', n: 1 }, { k: 'first', t: 'First made', f: v => Fmt.dt(v) }, { k: 'items', t: 'Makes', f: few, w: 1 }], E.makers, { sort: 'made' });
      const bars = (c, list, color) => barChart(c.body, { items: list.slice(0, 10).map(x => ({ label: x[0], value: x[1] })), horizontal: true, unit: 'items', category: 'Item', color });
      bars(this.c.made, E.made, 'var(--s1)'); bars(this.c.sold, E.sold, 'var(--s2)'); bars(this.c.gath, E.gathered, 'var(--s6)');
      dataTable(this.c.tab.body, [{ k: 't', t: 'Hour from', f: v => Fmt.dt(v) }, { k: 'gathered', t: 'Gathered', n: 1 }, { k: 'made', t: 'Made', n: 1 }, { k: 'sold', t: 'Sold', n: 1 }, { k: 'copper', t: 'Copper', n: 1, f: Fmt.full }, { k: 'asked', t: 'Asked', n: 1 }, { k: 'filled', t: 'Filled', n: 1 }, { k: 'refused', t: 'Refused', n: 1 }, { k: 'never_came', t: 'Never arrived', n: 1 }, { k: 'posted', t: 'Parcels', n: 1 }, { k: 'wait_median', t: 'Wait, median', n: 1, f: v => v == null ? '–' : v + ' min' }, { k: 'buyers', t: 'Buyers', n: 1 }, { k: 'sellers', t: 'Sellers', n: 1 }, { k: 'no_seller', t: 'Found no seller', n: 1, f: (v, x) => v + ' of ' + x.looks }, { k: 'top_sold', t: 'Sold most', f: few, w: 1 }], H.slice().reverse(), { sort: 't' });
      const src = srcLine('the characters\' "supply", "artisan" and "market" log lines, counted by the rules of the economy lead\'s hourly table; the hour still running is in the totals but not on the charts', E.generated);
      for (const k of ['flow', 'ord', 'wait', 'price', 'tab', 'sell']) if (k !== 'sell') this.c[k].src(src); } },

  { id: 'dungeons', title: 'Dungeons', needs: ['dungeons'], sub: 'Five-player parties of both sides work up through the dungeons by level. A dungeon counts as mastered at a clean full clear: every boss its route needs, no death, no wipe.',
    build(sec) { const g = h('div', { class: 'grid' }); sec.append(g);
      this.c = { mast: card('Mastery', '', 'w12'), cmp: card('Dungeon by dungeon', 'One row per dungeon and party. Run time counts ended runs only; the shortest is taken from the runs in which that party killed the most bosses.', 'w12'), over: card('Run time, run by run', 'Minutes from "run start" to "run end"; one dot per ended run, one small chart per dungeon, each with its own scale, over all days whatever the time range above. A falling row of dots is a party getting faster.', 'w12'), boss: card('Boss by boss', 'The pull that killed the boss, in seconds, and how far into the run the boss fell. In the order a run meets them.', 'w12'), runs: card('Every run', 'Click a run for its pulls and bosses. "left" means the party began another run with no end line for this one.', 'w12'), detail: card('The selected run', 'Each bar is one pull: its length in seconds.', 'w12'), rate: card('Damage and healing per second', 'Per party, from the players\' own counters, averaged over each minute.', 'w12') };
      for (const k in this.c) g.append(this.c[k]); },
    draw(D) { const d = D.dungeons, G = { dga: 'Alliance party', dgh: 'Horde party', owner: "Owner's party", raid: 'Raiders', born: 'Born', 'born-horde': 'Born-Horde', 'born-alliance': 'Born-Alliance' }, short = v => (v || '').replace(' dungeon party', ' party');
      for (const g in d.groups || {}) if (!G[g]) G[g] = short(d.groups[g]);
      const mr = d.mastery.rows || [];
      dataTable(this.c.mast.body, [{ k: 'dungeon', t: 'Dungeon' }, { k: 'levels', t: 'Levels', f: v => v || '–' },
        { k: 'status', t: 'Status', f: (v, r) => h('span', {}, h('span', { class: 'badge' + (v === 'mastered' ? ' good' : v === 'in progress' ? ' live' : '') }, v), r.film ? h('span', { class: 'badge' }, 'on film') : '', r.note ? h('div', { class: 'note' }, r.note) : '') },
        { k: 'mastered_at', t: 'Mastered', f: v => v ? Fmt.dt(v) : '–' }, { k: 'by', t: 'By', f: v => v ? short(v) : '–' },
        { k: 'best_s', t: 'Best time', n: 1, f: (v, r) => v ? Fmt.dur(v) + (r.best_at !== r.mastered_at ? ' (' + Fmt.dt(r.best_at) + ')' : '') : '–' },
        { k: 'clean', t: 'Clean clears', n: 1 }, { k: 'most', t: 'Most bosses', f: (v, r) => r.runs ? v + (r.needed ? ' of ' + r.needed : '') : '–' }], mr);
      this.c.mast.src(srcLine((d.mastery.source || '') + ' A clean full clear is a run whose "run end" line says deaths=0 and wipes=0 and in which every needed boss fell', d.generated));
      const PC = { dga: 'var(--s1)', dgh: 'var(--s8)', raid: 'var(--s3)', owner: 'var(--s4)', 'born-horde': 'var(--s8)', 'born-alliance': 'var(--s1)', born: 'var(--s7)' }, spare = ['var(--s2)', 'var(--s5)', 'var(--s6)', 'var(--s7)'];
      Object.keys(G).filter(g => !PC[g]).sort().forEach((g, i) => { PC[g] = spare[i % spare.length]; });
      const sec = v => v == null ? '–' : Math.round(v) + ' s';
      dataTable(this.c.cmp.body, [{ k: 'dungeon', t: 'Dungeon' }, { k: 'grp', t: 'Party', f: v => G[v] || v }, { k: 'runs', t: 'Runs begun', n: 1 }, { k: 'ended', t: 'Ended', n: 1 }, { k: 'median_s', t: 'Median run time', n: 1, f: v => Fmt.dur(v) }, { k: 'best_s', t: 'Shortest with most bosses', n: 1, f: v => Fmt.dur(v) }, { k: 'most_bosses', t: 'Most bosses in a run', n: 1 }, { k: 'deaths_per_run', t: 'Deaths per ended run', n: 1, f: v => v == null ? '–' : v.toFixed(1) }, { k: 'wipes', t: 'Wipes', n: 1 }, { k: 'last', t: 'Last begun', f: v => Fmt.dt(v) }], d.by_dungeon || [], { sort: 'last' });
      this.c.cmp.src(srcLine('the party leaders\' logs; a run with no "run end" line counts as begun, not ended', d.generated));
      { const by = {}; for (const r of d.runs) if (r.instance && r.end && !r.by_hand) ((by[r.instance] = by[r.instance] || {})[r.grp] = by[r.instance][r.grp] || []).push([r.start, ((r.stats || {}).seconds || r.end - r.start) / 60]);
        const names = Object.keys(by).sort((a, b) => Object.values(by[b]).flat().length - Object.values(by[a]).flat().length), used = [...new Set(names.flatMap(n => Object.keys(by[n])))];
        const wrap = h('div', { class: 'minis' }); this.c.over.body.replaceChildren(legend(used.map(g => ({ name: G[g] || g, color: PC[g] })), true), wrap);
        for (const n of names) { const box = h('div', {}), m = h('div', { class: 'mini' }, h('h4', {}, n + ' · ' + Object.values(by[n]).flat().length + ' ended'), box); wrap.append(m);
          timeChart(box, { points: true, fit: true, legend: false, height: 130, series: Object.keys(by[n]).map(g => ({ name: G[g] || g, color: PC[g], data: by[n][g] })), tipFmt: v => v.toFixed(0) + ' min' }); }
        if (!names.length) wrap.append(h('p', { class: 'note' }, 'No ended run yet.'));
        this.c.over.src(srcLine('"run N start" and "run N end" in the party leaders\' logs', d.generated)); }
      dataTable(this.c.boss.body, [{ k: 'dungeon', t: 'Dungeon' }, { k: 'boss', t: 'Boss' }, { k: 'kills', t: 'Kills', n: 1 }, { k: 'grps', t: 'By', f: v => v.map(g => G[g] || g).join(', '), w: 1 }, { k: 'pull_median', t: 'Killing pull, median', n: 1, f: sec }, { k: 'pull_best', t: 'Shortest', n: 1, f: sec }, { k: 'into_median', t: 'Into the run, median', n: 1, f: v => Fmt.dur(v) }, { k: 'deaths', t: 'Deaths in killing pulls', n: 1 }, { k: 'first', t: 'First kill', f: v => Fmt.dt(v) }], d.bosses || []);
      this.c.boss.src(srcLine('"boss down" and "fight N over" in the party leaders\' logs; a kill whose pull has no "fight over" line counts as a kill but has no pull time', d.generated));
      const rows = d.runs.filter(r => r.instance && (r.pulls || r.end)).map(r => { const s = r.stats || {};
        return { r, party: G[r.grp] || r.grp, instance: r.instance || '–', start: r.start, time: r.end && !r.by_hand ? (s.seconds || r.end - r.start) : null, state: r.end ? 'ended' : 'running', bosses: r.bosses.length, deaths: s.deaths != null ? s.deaths : r.dead, wipes: s.wipes, pulls: s.pulls != null ? s.pulls : r.pulls, gap: s.gap != null ? s.gap : r.gap, fight: r.pull }; }).reverse();
      { const seen = {}; for (const x of rows.slice().sort((p, q) => q.start - p.start)) { const k = x.r.grp + x.r.leader; if (x.state === 'running' && seen[k]) x.state = 'left'; seen[k] = 1; } }
      // The pulls of a run are in one file for its day, read when a run of that day is first picked.
      const days = this.days = this.days || {}, pulls = async r => { if (!r.day) return []; days[r.day] = days[r.day] || fetch('data/pulls/' + r.day + '.json', { cache: 'no-cache' }).then(x => x.ok ? x.json() : {}).catch(() => ({})); return (await days[r.day])[r.grp + '|' + (r.leader || '') + '|' + r.start] || []; };
      const pick = async row => { const r = row.r; this.picked = r; this.c.detail.querySelector('h3').textContent = row.party + ' · ' + row.instance + ' · ' + Fmt.dt(r.start);
        const fights = await pulls(r); if (this.picked !== r) return;
        barChart(this.c.detail.body, { items: fights.map((f, i) => ({ label: String(i + 1), value: f[1], color: r.bosses.some(b => b[0] >= f[0] - 2 && b[0] <= f[0] + f[1] + 5) ? 'var(--s2)' : 'var(--s1)' })), unit: 'seconds', category: 'Pull', labelPrefix: 'Pull ', height: 170 });
        this.c.detail.body.prepend(legend([{ name: 'Pull', color: 'var(--s1)' }, { name: 'Pull that ended with a boss down', color: 'var(--s2)' }], true));
        this.c.detail.body.append(h('p', { class: 'note' }, r.bosses.length ? 'Bosses: ' + r.bosses.map(b => b[1] + ' ' + Fmt.hm(b[0])).join(' · ') : 'No boss down in this run.')); };
      dataTable(this.c.runs.body, [{ k: 'start', t: 'Started', f: v => Fmt.dt(v) }, { k: 'party', t: 'Party' }, { k: 'instance', t: 'Dungeon' }, { k: 'state', t: 'State', f: v => h('span', { class: 'badge' + (v === 'running' ? ' live' : '') }, v) }, { k: 'time', t: 'Run time', n: 1, f: v => Fmt.dur(v) }, { k: 'bosses', t: 'Bosses', n: 1 }, { k: 'deaths', t: 'Deaths', n: 1 }, { k: 'wipes', t: 'Wipes', n: 1 }, { k: 'pulls', t: 'Pulls', n: 1 }, { k: 'gap', t: 'Between pulls', n: 1, f: v => v == null ? '–' : Math.round(v) + ' s' }, { k: 'fight', t: 'Mean pull', n: 1, f: v => v == null ? '–' : v.toFixed(0) + ' s' }], rows, { onPick: pick, sort: 'start' });
      this.c.runs.src(srcLine('the party leaders\' logs: "run N start", "run N end", "fight N over", "boss down"', d.generated)); if (rows.length) pick(rows[0]);
      const ser = []; let i = 0; for (const g in d.rate) { const v = d.rate[g], dmg = [], heal = []; for (let k = 1; k < v.length; k++) { const dt = v[k][0] - v[k - 1][0]; if (dt <= 0 || dt > 300) continue; const a = (v[k][1] - v[k - 1][1]) / dt, b = (v[k][2] - v[k - 1][2]) / dt; if (a >= 0) dmg.push([v[k][0], a]); if (b >= 0) heal.push([v[k][0], b]); } ser.push({ name: (G[g] || g) + ' damage', color: col(i++), data: dmg }, { name: (G[g] || g) + ' healing', color: col(i++), data: heal }); }
      timeChart(this.c.rate.body, { series: ser.slice(0, 6), range: range(), onZoom: zoom, fmt: Fmt.n }); this.c.rate.src(srcLine('wb discover damage and healing counters, differenced', d.generated)); } },

  { id: 'raids', title: 'Raids', needs: ['raids'], team: 'all', sub: 'Raid teams of AI characters. Forty of them cleared Molten Core on 23 December; they then split into two teams of twenty and went on.',
    build(sec) { sec.append(h('div', { class: 'maptools', id: 'raid-tools' })); const g = h('div', { class: 'grid' }); sec.append(g);
      this.c = { first: card('First kills', 'Each dot is the first time a team killed a boss.', 'w12'), boss: card('Every boss', 'A boss fight runs from the pull to "boss down". Tries are pulls of that boss; best kill is the shortest fight that killed it.', 'w12'), runs: card('Every raid run', '', 'w12'), rate: card('Raid damage and healing per second', 'All raiders together, averaged over each minute.', 'w12') };
      for (const k in this.c) g.append(this.c[k]); },
    draw(D) { const d = D.raids, me = this, teams = [...new Set(d.bosses.map(b => b.leader))];
      $('raid-tools').replaceChildren(h('span', { class: 'lab' }, 'Team'), chips([['all', 'Both']].concat(teams.map(t => [t, t + "'s team"])), this.team, k => { me.team = k; me.draw(State.data); }));
      const B = d.bosses.filter(b => this.team === 'all' || b.leader === this.team), by = {};
      for (const b of B) { const k = (b.instance || 'Unknown') + ' · ' + b.leader; (by[k] = by[k] || []).push(b); }
      const insts = [...new Set(B.map(b => b.instance || 'Unknown'))];
      stripChart(this.c.first.body, { rows: Object.keys(by).map(k => ({ label: k, color: col(insts.indexOf(k.split(' · ')[0])), points: by[k].map(b => ({ t: b.first, name: b.boss, detail: b.best_seconds != null ? Fmt.dur(b.best_seconds) : '' })) })) });
      dataTable(this.c.boss.body, [{ k: 'first', t: 'First kill', f: v => Fmt.dt(v) }, { k: 'boss', t: 'Boss' }, { k: 'instance', t: 'Raid' }, { k: 'leader', t: 'Team' }, { k: 'tries', t: 'Tries', n: 1 }, { k: 'kills', t: 'Kills', n: 1 }, { k: 'best_seconds', t: 'Best kill', n: 1, f: v => Fmt.dur(v) }, { k: 'best_deaths', t: 'Deaths in it', n: 1 }, { k: 'best_at', t: 'Best kill at', f: v => v ? Fmt.dt(v) : '–' }], B.slice().reverse(), { sort: 'first' });
      this.c.boss.src(srcLine('the raid leaders\' logs: "pulling …", "fight N size=… first=…", "boss down", "… is dead". Each line is dated from the machine clock it carries, not from the hour alone', d.generated));
      const rows = d.runs.filter(r => r.instance && (this.team === 'all' || r.leader === this.team) && (r.fights.length || r.bosses.length)).map(r => ({ start: r.start, leader: r.leader, instance: r.instance, size: r.size, state: r.end ? 'ended' : 'running', time: r.end ? r.end - r.start : null, fights: r.fights.length, bosses: r.bosses.length, names: r.bosses.map(b => b[1]).join(', '), dead: r.dead })).reverse();
      const latest = {}; for (const x of rows.slice().sort((p, q) => q.start - p.start)) { if (x.state === 'running' && latest[x.leader]) x.state = 'left'; latest[x.leader] = 1; }
      dataTable(this.c.runs.body, [{ k: 'start', t: 'Started', f: v => Fmt.dt(v) }, { k: 'instance', t: 'Raid' }, { k: 'leader', t: 'Team' }, { k: 'size', t: 'Raiders', n: 1 }, { k: 'state', t: 'State', f: v => h('span', { class: 'badge' + (v === 'running' ? ' live' : '') }, v) }, { k: 'time', t: 'Run time', n: 1, f: v => Fmt.dur(v) }, { k: 'fights', t: 'Fights', n: 1 }, { k: 'dead', t: 'Deaths', n: 1 }, { k: 'bosses', t: 'Bosses', n: 1 }, { k: 'names', t: 'Bosses down', w: 1 }], rows, { sort: 'start' });
      this.c.runs.src('Runs with no fight in them are left out. "left" means the team started a new run without an end line for this one.');
      const v = d.rate, dmg = [], heal = []; for (let k = 1; k < v.length; k++) { const dt = v[k][0] - v[k - 1][0]; if (dt <= 0 || dt > 300) continue; const a = (v[k][1] - v[k - 1][1]) / dt, b = (v[k][2] - v[k - 1][2]) / dt; if (a >= 0) dmg.push([v[k][0], a]); if (b >= 0) heal.push([v[k][0], b]); }
      timeChart(this.c.rate.body, { series: [{ name: 'Damage', color: 'var(--s1)', data: dmg }, { name: 'Healing', color: 'var(--s3)', data: heal }], range: range(), onZoom: zoom }); this.c.rate.src(srcLine('wb discover counters, differenced', d.generated)); } },

  { id: 'battlegrounds', title: 'Battlegrounds', needs: ['bg'], sub: 'Standing teams of AI characters play each other around the clock, and the questers queue for matches of their own level.',
    build(sec) { const g = h('div', { class: 'grid' }); sec.append(g);
      this.c = { tab: card('The standing teams', 'Matches seen to end, and who won.', 'w12'), per: card('Matches ended per hour', 'The standing teams.', 'w12'),
        m: card('Every match', 'Measured from the players\' own counters, read once a minute, so up to a minute at each end is not counted.', 'w12'),
        dmg: card('Damage per player per minute, by class', 'All measured matches together.'), heal: card('Healing per player per minute, by class', 'All measured matches together.'), len: card('Match length', 'Minutes from first to last reading, by battleground.', 'w12') };
      for (const k in this.c) g.append(this.c[k]); },
    draw(D) { const G = D.bg.groups, rows = [], ser = [], r = range(); let i = 0;
      for (const k in G) { const m = G[k].matches, a = m.filter(x => x[1] === 'alliance').length, hd = m.filter(x => x[1] === 'horde').length; const gaps = []; for (let j = 1; j < m.length; j++) gaps.push(m[j][0] - m[j - 1][0]); gaps.sort((x, y) => x - y);
        rows.push({ title: G[k].title, n: m.length, a, hd, share: m.length ? a / m.length : null, gap: gaps.length ? gaps[gaps.length >> 1] : null, first: m.length ? m[0][0] : null, last: m.length ? m[m.length - 1][0] : null });
        const b = {}; for (const x of m) { const t = Math.floor(x[0] / 3600) * 3600; b[t] = (b[t] || 0) + 1; } ser.push({ name: G[k].title, color: col(i++), data: Object.keys(b).map(t => [+t, b[t]]).sort((x, y) => x[0] - y[0]) }); }
      dataTable(this.c.tab.body, [{ k: 'title', t: 'Team' }, { k: 'n', t: 'Matches', n: 1 }, { k: 'a', t: 'Alliance wins', n: 1 }, { k: 'hd', t: 'Horde wins', n: 1 }, { k: 'share', t: 'Alliance share', n: 1, f: v => v == null ? '–' : Math.round(v * 100) + '%' }, { k: 'gap', t: 'Median time between ends', n: 1, f: v => Fmt.dur(v) }, { k: 'first', t: 'Since', f: v => Fmt.dt(v) }, { k: 'last', t: 'Latest', f: v => Fmt.dt(v) }], rows, { sort: 'n' });
      this.c.tab.src(srcLine('"match over" lines in the teams\' logs; one match is counted once however many players report it', D.bg.generated));
      timeChart(this.c.per.body, { series: ser.slice(0, 8), range: r, onZoom: zoom });
      const C = D.bg.match_cols, M = D.bg.matches.map(m => Object.fromEntries(C.map((c, j) => [c, m[j]]))).map(m => Object.assign(m, { name: D.bg.maps[m.map] || 'Map ' + m.map, bracket: m.lvl_min + '–' + m.lvl_max, minutes: (m.last - m.first) / 60, dpm: m.damage / Math.max(1, m.players) / Math.max(1, (m.last - m.first) / 60), hpm: m.healing / Math.max(1, m.players) / Math.max(1, (m.last - m.first) / 60) }));
      const since = 'Matches measured since ' + Fmt.dt(D.bg.matches_since) + ': ' + M.length + '.';
      if (!M.length) { for (const k of ['m', 'dmg', 'heal', 'len']) this.c[k].body.replaceChildren(h('p', { class: 'note' }, 'No match has ended since measuring began (' + Fmt.dt(D.bg.matches_since) + '). The first rows appear when one does.')); return; }
      dataTable(this.c.m.body, [{ k: 'last', t: 'Ended', f: v => Fmt.dt(v) }, { k: 'name', t: 'Battleground' }, { k: 'bracket', t: 'Levels' }, { k: 'players', t: 'Players', n: 1 }, { k: 'minutes', t: 'Length', n: 1, f: v => Fmt.dur(v * 60) }, { k: 'winner', t: 'Won by', f: v => v || 'not seen' }, { k: 'deaths', t: 'Deaths', n: 1 }, { k: 'objectives', t: 'Objective events', n: 1 }, { k: 'damage', t: 'Damage', n: 1, f: Fmt.n }, { k: 'healing', t: 'Healing', n: 1, f: Fmt.n }, { k: 'dpm', t: 'Damage / player / min', n: 1, f: Fmt.n }], M.slice().reverse(), { sort: 'last' });
      this.c.m.src(srcLine('wb discover: damage, healing, deaths and objective counters of everyone in each battleground, differenced between readings. ' + since, D.bg.generated));
      const cls = {}; for (const m of M) for (const k in m.byclass) { const v = m.byclass[k], c = cls[k] = cls[k] || [0, 0, 0]; c[0] += v[0]; c[1] += v[1]; c[2] += v[2]; }
      const per = idx => Object.keys(cls).filter(k => cls[k][2] > 0).map(k => ({ label: k, value: cls[k][idx] / cls[k][2], sub: ['player-minutes measured', Fmt.full(cls[k][2])] })).sort((a, b) => b.value - a.value);
      barChart(this.c.dmg.body, { items: per(0), horizontal: true, unit: 'damage per minute', category: 'Class' }); barChart(this.c.heal.body, { items: per(1).filter(x => x.value > 0), horizontal: true, unit: 'healing per minute', category: 'Class', color: 'var(--s3)' });
      const names = [...new Set(M.map(m => m.name))];
      timeChart(this.c.len.body, { series: names.slice(0, 4).map((n, j) => ({ name: n, color: col(j), data: M.filter(m => m.name === n).map(m => [m.last, m.minutes]) })), range: r, onZoom: zoom, fmt: v => v.toFixed(0), tipFmt: v => v.toFixed(0) + ' min' }); } },

  { id: 'world', title: 'World', needs: ['history', 'world'], sub: 'The questers, residents and newcomers out in the open world.',
    build(sec) { const g = h('div', { class: 'grid' }); sec.append(g);
      this.c = { q: card('Quests handed in per hour', 'All groups together, counted in ten-minute steps.'), lv: card('Levels gained and deaths per hour', ''), xp: card('Experience per hour', 'All characters together, from each character\'s own running total.'), sk: card('Skinning per hour', 'Hides skinned by all characters together. Herbs, ore and crafted goods are under Economy.'), act: card('How they spend their time', 'Share of all policy ticks in each activity, from the players\' own tallies.', 'w12'), kill: card('What kills them', 'Deaths by the creature that struck first, top 20.'), dl: card('Deaths by level', 'The level of the character at death.'), dm: card('Where they die', 'The latest 4,000 deaths in the open world.', 'w12') };
      this.c.pvp = card('Players killed by residents', 'The residents of Hillsbrad, Alliance and Horde, fight each other and anyone who attacks them. This counts an enemy player seen dead by a resident it had attacked and who had called for help. It is a floor, not the total: a death out of the caller\'s sight, one after the call ended, and a kill by a resident who never called are not in it.', 'w12');
      this.c.pvpt = card('The latest of them', 'One row per death; "came to help" are the residents chosen to come.', 'w12'); this.c.rally = card('Calls for help per hour', 'A resident attacked by a player calls nearby residents and plans to fight, to run or to stand alone.', 'w12');
      for (const k in this.c) g.append(this.c[k]); this.c.dm.body.append(h('canvas', { class: 'map', id: 'death-map' }));
      sec.append(h('ul', { class: 'soon' }, h('li', {}, 'Not shown: distance walked as a total over time. Each character\'s distance since the page began is under People.'))); },
    draw(D) { const H = D.history, W = D.world, r = range(), b = H.bucket;
      timeChart(this.c.q.body, { series: [{ name: 'Quests per hour', color: 'var(--s1)', data: per(H.world, 1, b) }], range: r, onZoom: zoom });
      timeChart(this.c.lv.body, { series: [{ name: 'Levels gained per hour', color: 'var(--s3)', data: per(H.world, 2, b) }, { name: 'Deaths per hour', color: 'var(--s8)', data: per(H.world, 3, b) }], range: r, onZoom: zoom });
      timeChart(this.c.xp.body, { series: [{ name: 'Experience per hour', color: 'var(--s7)', data: per(H.world, 5, b) }], range: r, onZoom: zoom }); this.c.xp.src(srcLine('"xp level=… have=…" lines, differenced per character', H.generated));
      timeChart(this.c.sk.body, { series: [{ name: 'Hides per hour', color: 'var(--s4)', data: per(H.world, 6, b) }], range: r, onZoom: zoom }); this.c.sk.src(srcLine('"skinned one" lines', H.generated));
      const K = H.act_keys, fold = { idle: 'Idle', rest: 'Resting', fight: 'Fighting', quest: 'Questing', errand: 'Errands', loot: 'Looting', explore: 'Travel', travel: 'Travel', dead: 'Dead or stuck', stuck: 'Dead or stuck' }, names = ['Questing', 'Fighting', 'Travel', 'Errands', 'Looting', 'Resting', 'Idle', 'Dead or stuck'];
      const act = H.act.filter(p => !r || (p[0] >= r[0] && p[0] <= r[1]));
      timeChart(this.c.act.body, { series: names.map((n, i) => ({ name: n, color: col(i), data: act.map(p => [p[0], K.reduce((a, k, j) => a + (fold[k] === n ? p[1 + j] : 0), 0)]) })), stack: true, share: true, onZoom: zoom, range: r, height: 240, table: false });
      this.c.act.src(srcLine('"stat" lines each player writes every 2,400 ticks', H.generated)); this.c.q.src(srcLine('"handing in quest" lines', H.generated)); this.c.lv.src(srcLine('"level N -> M" and "died at level" lines', H.generated));
      barChart(this.c.kill.body, { items: W.killers.slice(0, 20).map(k => ({ label: k[0], value: k[1], sub: ['mean level of the dead', String(k[2])] })), horizontal: true, unit: 'deaths', category: 'Creature', color: 'var(--s8)' });
      barChart(this.c.dl.body, { items: W.deaths_by_level.map(k => ({ label: String(k[0]), value: k[1] })), unit: 'deaths', category: 'Level', labelPrefix: 'Level ', height: 200 });
      this.c.kill.src(srcLine('"killed:" lines, ' + Fmt.full(W.deaths_total) + ' deaths since ' + Fmt.dt(W.since * b), W.generated));
      const SD = { alliance: 'Alliance', horde: 'Horde' }, ph = W.pvp_hours || [], rh = W.rally_hours || [];
      timeChart(this.c.pvp.body, { series: [{ name: 'Killed by Alliance residents', color: 'var(--s1)', data: ph.map(p => [p[0], p[1]]) }, { name: 'Killed by Horde residents', color: 'var(--s8)', data: ph.map(p => [p[0], p[2]]) }], range: r, onZoom: zoom, points: ph.length < 3, fit: true });
      this.c.pvp.src(srcLine('"rally: player … died" lines in the residents\' logs, written since 24 Dec 20:01; ' + Fmt.full(W.pvp_total || 0) + ' deaths so far, the same death written by several residents counted once', W.generated));
      dataTable(this.c.pvpt.body, [{ k: 'ts', t: 'When', f: v => Fmt.dt(v) }, { k: 'victim', t: 'Died' }, { k: 'level', t: 'Level', n: 1 }, { k: 'victim_side', t: 'Side', f: v => SD[v] || '–' }, { k: 'by_side', t: 'Killed by', f: v => (SD[v] || '–') + ' residents' }, { k: 'helpers', t: 'Came to help', f: v => v.length ? v.join(', ') : 'nobody', w: 1 }], W.pvp || [], { sort: 'ts' });
      timeChart(this.c.rally.body, { series: [{ name: 'Plan: fight', color: 'var(--s2)', data: rh.map(p => [p[0], p[2]]) }, { name: 'Plan: run', color: 'var(--s1)', data: rh.map(p => [p[0], p[3]]) }, { name: 'Plan: alone', color: 'var(--s6)', data: rh.map(p => [p[0], p[4]]) }], range: r, onZoom: zoom });
      { const inr = rh.filter(p => !r || (p[0] >= r[0] && p[0] <= r[1])), n = inr.reduce((a, p) => a + p[1], 0), lived = inr.reduce((a, p) => a + p[5], 0), arr = inr.reduce((a, p) => a + p[6], 0);
        this.c.rally.src(srcLine('"rally: outcome" lines' + (n ? '; in this time range ' + Fmt.full(n) + ' calls, the caller lived in ' + Math.round(100 * lived / n) + '%, a helper arrived in ' + Math.round(100 * arr / n) + '%' : ''), W.generated)); }
      dotMap($('death-map'), W.death_points, { one: cssVar('--s8'), alpha: .35, r: 1.8 }); } },

  { id: 'nets', title: 'Neural nets', scope: 'Test groups only', needs: ['nets'], sub: 'A neural net is being trained to play like the hand-written Lua policies, and then better. Every test is shown as it came out, including the ones that showed nothing.',
    build(sec) { const g = h('div', { class: 'grid' }); sec.append(g); this.c = { what: card('What is compared', '', 'w12'), rng: card('Advised characters against Lua', 'Each dot is one test window; the line is the range the true difference could lie in. A line that crosses zero means no difference was shown.', 'w12'), win: card('Every test window', 'As measured, whatever the result.', 'w12'), agr: card('How closely each model copies Lua', 'Share of moments where the model picks the same spell as Lua, on matches it was not trained on.', 'w12'), mod: card('Models', '', 'w12') }; for (const k in this.c) g.append(this.c[k]); },
    draw(D) { const N = D.nets;
      if (!N || !N.windows) { for (const k in this.c) this.c[k].hidden = k !== 'what'; this.c.what.body.replaceChildren(h('p', { class: 'note' }, 'The results file is not published yet.')); return; }
      for (const k in this.c) this.c[k].hidden = false;
      this.c.what.body.replaceChildren(h('p', { class: 'lede' }, N.what || ''));
      const src = 'Source: the neural-net lead\'s results file, as of ' + (N.as_of || '–') + '.';
      rangeChart(this.c.rng.body, { rows: N.windows.map(w => ({ label: w.start.slice(5) + ' · ' + w.group, value: w.value_pct, low: w.low_pct, high: w.high_pct, note: w.verdict })) });
      const none = N.windows.filter(w => w.value_pct == null).length; this.c.rng.src((none ? none + ' window' + (none > 1 ? 's' : '') + ' ended without a number and ' + (none > 1 ? 'are' : 'is') + ' in the table below only. ' : '') + src);
      const V = { better: 'good', 'no worse': 'good' };
      dataTable(this.c.win.body, [{ k: 'start', t: 'Started' }, { k: 'end', t: 'Ended' }, { k: 'group', t: 'Group' }, { k: 'matches_counted', t: 'Matches counted', n: 1, f: (v, r) => v + ' of ' + r.planned_matches }, { k: 'value_pct', t: 'Advised against Lua', n: 1, f: v => v == null ? '–' : (v > 0 ? '+' : '') + v + '%' }, { k: 'low_pct', t: 'Range', n: 1, f: (v, r) => v == null ? '–' : v + '% to ' + (r.high_pct > 0 ? '+' : '') + r.high_pct + '%' }, { k: 'verdict', t: 'Verdict', f: v => h('span', { class: 'badge ' + (V[v] || '') }, v) }, { k: 'measure', t: 'Measure', w: 1 }, { k: 'why', t: 'Why', w: 1 }], N.windows.slice().reverse());
      this.c.win.src(src);
      const items = [], rows = []; (N.models || []).forEach((m, i) => { for (const x of m.held_out || []) { items.push({ label: m.name.replace(/ \(.*\)/, '') + ' · match ' + x.match, value: x.spell_agreement_pct, color: col(i), sub: x.press_precision == null ? null : ['press precision', String(x.press_precision)] }); rows.push({ name: m.name, trained_on: m.trained_on, match: x.match, agree: x.spell_agreement_pct, prec: x.press_precision, note: m.note || '' }); } });
      barChart(this.c.agr.body, { items, horizontal: true, wide: true, max: 100, unit: 'same spell as Lua, %', category: 'Model and held-out match', fmt: v => v.toFixed(1) + '%', tipFmt: v => v.toFixed(1) + '%' });
      this.c.agr.body.prepend(legend((N.models || []).map((m, i) => ({ name: m.name, color: col(i) })), true)); this.c.agr.src(src);
      dataTable(this.c.mod.body, [{ k: 'name', t: 'Model' }, { k: 'trained_on', t: 'Trained on' }, { k: 'match', t: 'Held-out match', n: 1 }, { k: 'agree', t: 'Same spell as Lua', n: 1, f: v => v == null ? '–' : v + '%' }, { k: 'prec', t: 'Press precision', n: 1, f: v => v == null ? '–' : v }, { k: 'note', t: 'Note', w: 1 }], rows); } },

  { id: 'people', title: 'People', needs: ['people'], sub: 'Records, and a panel for any one character.',
    build(sec) { sec.append(h('div', { class: 'tiles', id: 'rec' })); const g = h('div', { class: 'grid' }); sec.append(g); this.c = { one: card('One character', 'Type a name.', 'w12'), tab: card('Leaders', 'Click a heading to sort, a row for that character.', 'w12') }; for (const k in this.c) g.append(this.c[k]); },
    draw(D) { const P = D.people, C = P.cols, rows = P.rows.map(r => Object.fromEntries(C.map((c, i) => [c, r[i]])));
      const best = (k, lab, f) => { const r = rows.reduce((a, b) => ((b[k] || 0) > (a[k] || 0) ? b : a), rows[0] || {}); return h('div', { class: 'tile' }, h('b', {}, r.name || '–'), h('span', {}, lab), h('em', {}, f(r[k]) + ' · level ' + r.level + ' ' + (r.race || '') + ' ' + (r.class || ''))); };
      $('rec').replaceChildren(best('money', 'Richest', Fmt.gold), best('quests', 'Most quests handed in', Fmt.full), best('dist', 'Most travelled (since ' + Fmt.dt(P.dist_since) + ')', v => Fmt.n(v) + ' yd'), best('deaths', 'Most deaths', Fmt.full), best('damage', 'Most damage this session', Fmt.n), best('healing', 'Most helpful: most healing given', Fmt.n), best('levelups', 'Most levels gained', Fmt.full), (() => { const safe = rows.filter(r => !r.deaths && r.level).sort((a, b) => b.level - a.level || (b.quests || 0) - (a.quests || 0))[0]; return h('div', { class: 'tile' }, h('b', {}, safe ? safe.name : '–'), h('span', {}, 'Longest-lived: highest level with no death recorded'), h('em', {}, safe ? 'level ' + safe.level + ' ' + (safe.race || '') + ' ' + (safe.class || '') + ' · ' + Fmt.full(safe.quests || 0) + ' quests' : '')); })());
      const cols = [{ k: 'name', t: 'Name' }, { k: 'level', t: 'Level', n: 1 }, { k: 'race', t: 'Race' }, { k: 'class', t: 'Class' }, { k: 'money', t: 'Money', n: 1, f: Fmt.gold }, { k: 'quests', t: 'Quests', n: 1 }, { k: 'levelups', t: 'Levels gained', n: 1 }, { k: 'deaths', t: 'Deaths', n: 1 }, { k: 'dist', t: 'Travelled', n: 1, f: v => Fmt.n(v) + ' yd' }, { k: 'damage', t: 'Damage', n: 1, f: Fmt.n }, { k: 'healing', t: 'Healing', n: 1, f: Fmt.n }];
      const show = r => { this.c.one.body.querySelector('.person') && this.c.one.body.querySelector('.person').remove(); if (!r) return; const cell = (l, v) => h('div', {}, h('b', {}, v), h('span', {}, l));
        this.c.one.body.append(h('div', { class: 'person' }, cell('name', r.name), cell('level', r.level), cell('race and class', (r.race || '') + ' ' + (r.class || '')), cell('side', r.side || '–'), cell('money', Fmt.gold(r.money)), cell('quests handed in', Fmt.full(r.quests)), cell('levels gained', Fmt.full(r.levelups)), cell('deaths', Fmt.full(r.deaths)), cell('travelled', Fmt.n(r.dist) + ' yd'), cell('damage this session', Fmt.n(r.damage)), cell('healing this session', Fmt.n(r.healing)))); };
      if (!this.c.one.body.querySelector('input')) { const inp = h('input', { class: 'search', type: 'search', placeholder: 'Character name', 'aria-label': 'Character name', list: 'names' }); this.c.one.body.append(inp); inp.addEventListener('input', () => { const q = inp.value.trim().toLowerCase(); this.find(q); }); }
      this.find = q => show(q ? rows.find(r => r.name.toLowerCase() === q) || rows.find(r => r.name.toLowerCase().startsWith(q)) : null);
      dataTable(this.c.tab.body, cols, rows, { sort: 'quests', onPick: show }); this.c.tab.src(srcLine('logs (quests, levels, deaths, money) and wb discover (level, travel, damage, healing). Counts start where the logs start', P.generated)); } },
];

function redraw() { for (const S of Sections) if (State.loaded[S.id] && S.draw && S.needs.every(n => State.data[n])) { try { S.draw(State.data); } catch (e) { console.error(S.id, e); } } }
async function load(S) { if (State.loaded[S.id] === 'busy') return; State.loaded[S.id] = 'busy'; try { await Promise.all(S.needs.map(async n => { try { State.data[n] = await get(n); } catch (e) { if (n !== 'nets') throw e; State.data[n] = {}; } })); State.loaded[S.id] = true; if (S.draw) S.draw(State.data); } catch (e) { State.loaded[S.id] = false; console.error(e); } }
async function tickLive() { try { const L = await get('live'); Fmt.tz = L.tz; const first = !State.live; State.live = L; if (!document.querySelector('#tip:not([hidden])')) Sections[0].live(L); if (first) { drawFilters(); redraw(); } } catch (e) { console.error(e); } showAge(); }
// Do the numbers stand still? Two signs. The collector goes on writing but its last reading is old: more than three of its own steps
// (measured over 3,117 readings of 24 to 26 December 2026: 99% came within 63 s). Or nothing new arrives: the page is sent every
// five minutes, so a healthy one is never more than about six minutes old, and past ten at least one sending is missing.
function standing(L, now) { return L.generated - L.at > 3 * (L.step || 60) || now - L.at > 600; }
function showAge() {
  const L = State.live, el = $('age'), box = $('standstill'); if (!L) { $('age-text').textContent = 'no data'; el.className = 'age dead'; return; }
  const now = Date.now() / 1000, old = Fmt.ago(Math.max(0, now - L.at)), still = standing(L, now);
  $('age-text').textContent = 'data ' + old + ' old'; el.className = 'age' + (still ? ' dead' : '');
  const text = still ? 'These numbers stand still. The last reading is from ' + Fmt.dt(L.at) + ' realm time, ' + old + ' ago; normally one is taken every minute. What happened since then may be missing here.' : '';
  if (box.textContent !== text) box.textContent = text; box.hidden = !still;
}
async function tickHeavy() { for (const S of Sections) if (State.loaded[S.id] === true) { State.loaded[S.id] = false; await load(S); } }

function init() {
  const main = $('main'), nav = $('nav');
  for (const S of Sections) {
    let sec = $(S.id); if (!sec) { sec = h('section', { id: S.id }); main.append(sec); }
    if (S.id !== 'realm') sec.append(h('h2', {}, S.title, ' ', h('span', { class: 'badge scope' }, S.scope || SCOPE.all)), S.sub ? h('p', { class: 'sub' }, S.sub) : null);
    S.build(sec); nav.append(h('a', { href: '#' + S.id, id: 'n-' + S.id }, S.title));
  }
  const io = new IntersectionObserver(es => { for (const e of es) if (e.isIntersecting) { const S = Sections.find(x => x.id === e.target.id); if (S && !State.loaded[S.id]) load(S); for (const a of nav.children) a.classList.toggle('on', a.id === 'n-' + e.target.id); } }, { rootMargin: '-20% 0px -60% 0px' });
  const pre = new IntersectionObserver(es => { for (const e of es) if (e.isIntersecting) { const S = Sections.find(x => x.id === e.target.id); if (S && !State.loaded[S.id]) load(S); } }, { rootMargin: '600px 0px' });
  for (const S of Sections) { io.observe($(S.id)); pre.observe($(S.id)); }
  // the observers can miss a section (a page opened at #section, a background tab): look again on scroll and on a timer
  const near = () => { for (const S of Sections) { if (State.loaded[S.id]) continue; const r = $(S.id).getBoundingClientRect(); if (r.top < innerHeight + 600 && r.bottom > -600) load(S); } };
  let sc; addEventListener('scroll', () => { clearTimeout(sc); sc = setTimeout(near, 120); }, { passive: true }); addEventListener('hashchange', () => setTimeout(near, 200)); setInterval(near, 2000);
  // a page opened at #section: go there again once the sections above it have taken their height
  if (location.hash && $(location.hash.slice(1))) for (const ms of [60, 700, 1800]) setTimeout(() => { if (scrollY < 40 || ms < 100) { $(location.hash.slice(1)).scrollIntoView({ behavior: 'instant' }); near(); } }, ms);
  $('theme').addEventListener('click', () => { const r = document.documentElement, dark = getComputedStyle(document.body).colorScheme === 'dark'; r.dataset.theme = dark ? 'light' : 'dark'; try { localStorage.setItem('theme', r.dataset.theme); } catch (e) {} redraw(); if (State.live) Sections[0].live(State.live); });
  try { const t = localStorage.getItem('theme'); if (t) document.documentElement.dataset.theme = t; } catch (e) {}
  drawFilters(); tickLive(); setInterval(tickLive, 30000); setInterval(showAge, 5000); setInterval(tickHeavy, 300000);
  let rz; addEventListener('resize', () => { clearTimeout(rz); rz = setTimeout(() => { redraw(); if (State.live) Sections[0].live(State.live); }, 200); });
}
init();
