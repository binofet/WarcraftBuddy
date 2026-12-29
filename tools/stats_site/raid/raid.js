// The raid team: one small JSON file, read again every minute; the raids, the parties and a card per raider are all there is.
// Nothing here keeps a list of slots, sets, classes or resistances: whatever the file holds is drawn, in the file's order,
// and a field the page does not know is shown plainly instead of breaking the page.
'use strict';
const $ = id => document.getElementById(id), S = { d: null };
const cap = s => s == null ? s : String(s).charAt(0).toUpperCase() + String(s).slice(1);
const el = (tag, cls, ...kids) => { const e = document.createElement(tag); if (cls) e.className = cls; e.append(...kids.filter(k => k != null && k !== '')); return e; };
// the class colours the dungeon board already uses, so a raider reads the same on either page; a class not in the list keeps the plain colour
const CLASS = { Warrior: '#a8794b', Paladin: '#e07aa5', Hunter: '#7fae4a', Rogue: '#d9c23e', Priest: '#e8e8e8', Shaman: '#2f6fd0', Mage: '#4db4d4', Warlock: '#8067c0', Druid: '#e0761a', 'Death Knight': '#b3243a' };
const QUALITY = { poor: 'q-poor', common: 'q-common', uncommon: 'q-uncommon', rare: 'q-rare', epic: 'q-epic' };
const TOP_KEYS = ['written_at', 'every_seconds', 'raiders', 'raids', 'raid_notes', 'set_rules', 'notes'];
const RAIDER_KEYS = ['name', 'class', 'race', 'level', 'role', 'party', 'read_at', 'spec', 'talents', 'talent_picks', 'item_level', 'worn', 'resistances_from_items', 'sets'];
const SET_KEYS = ['status', 'pieces', 'resistances_from_items'];
const ITEM_KEYS = ['item', 'name', 'item_level', 'quality', 'resistances', 'worn_now'];
const RAID_KEYS = ['name', 'key', 'players', 'bosses', 'clears', 'clears_without_a_full_wipe', 'saved_until', 'next_reset', 'reset_every_seconds', 'groups', 'visits', 'optional_bosses', 'closed'];
const HOUR = 3600;

const span = s => s < 90 ? 'a minute' : s < 5400 ? Math.round(s / 60) + ' minutes' : s < 129600 ? Math.round(s / 3600) + ' hours' : Math.round(s / 86400) + ' days';
const every = s => typeof s !== 'number' ? '' : s % 3600 === 0 ? `every ${s / 3600} hour${s / 3600 === 1 ? '' : 's'}` : s % 60 === 0 ? `every ${s / 60} minute${s / 60 === 1 ? '' : 's'}` : `every ${s} second${s === 1 ? '' : 's'}`;
const fmt = v => (v !== null && typeof v === 'object') ? JSON.stringify(v) : String(v);
const resLine = res => Object.entries(res || {}).map(([k, v]) => `${k} ${v}`).join(' · ');
// every time on the page is UTC text like "2 Jan 04:00 UTC", never the browser's own locale
const MONTHS = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const fmtUTC = ts => { if (ts == null) return ''; const d = new Date(ts * 1000); return `${d.getUTCDate()} ${MONTHS[d.getUTCMonth()]} ${String(d.getUTCHours()).padStart(2, '0')}:${String(d.getUTCMinutes()).padStart(2, '0')} UTC`; };
function countdown(ms) {
  if (ms == null || isNaN(ms)) return '';
  if (ms <= 0) return 'now';
  const s = Math.floor(ms / 1000), d = Math.floor(s / 86400), h = Math.floor(s % 86400 / 3600), m = Math.floor(s % 3600 / 60);
  if (d) return `in ${d} day${d === 1 ? '' : 's'}${h ? ` and ${h} hour${h === 1 ? '' : 's'}` : ''}`;
  if (h) return `in ${h} hour${h === 1 ? '' : 's'}${m ? ` and ${m} minute${m === 1 ? '' : 's'}` : ''}`;
  return `in ${m} minute${m === 1 ? '' : 's'}`;
}
// a field the page does not know: shown plainly, never an error
function extra(obj, known) {
  if (!obj || typeof obj !== 'object' || Array.isArray(obj)) return [];
  return Object.entries(obj).filter(([k]) => !known.includes(k)).map(([k, v]) => el('p', 'extra', `${k}: ${fmt(v)}`));
}
const isObj = o => o && typeof o === 'object' && !Array.isArray(o);

function pieceRow(slot, it) {
  it = isObj(it) ? it : {};
  const kids = [el('span', 'slot', slot), el('span', 'item ' + (QUALITY[it.quality] || ''), it.name != null ? it.name : '')];
  if (it.item_level != null) kids.push(el('span', 'ilvl', `(${it.item_level})`));
  if (isObj(it.resistances) && Object.keys(it.resistances).length) kids.push(el('span', 'res', resLine(it.resistances)));
  if (it.worn_now) kids.push(el('span', 'worn', 'worn now'));
  for (const [k, v] of Object.entries(it)) if (!ITEM_KEYS.includes(k)) kids.push(el('span', 'extra inline', `${k}: ${fmt(v)}`));
  return el('li', '', ...kids);
}
const gearList = entries => { const ul = el('ul', 'gear'); for (const [slot, it] of entries) ul.append(pieceRow(slot, it)); return ul; };

function raiderCard(r) {
  r = isObj(r) ? r : {};
  const art = el('article', 'raider');
  const hasSets = isObj(r.sets) && Object.keys(r.sets).length > 0;
  const stale = typeof r.read_at === 'number' && (Date.now() / 1000 - r.read_at) > HOUR;
  const info = [el('span', 'nm', r.name != null ? r.name : ''),
    r.class != null ? el('span', 'cls', r.class) : null,
    r.race != null ? el('span', 'race', r.race) : null,
    r.role != null ? el('span', 'role', r.role) : null,
    r.spec != null ? el('span', 'spec', r.spec) : null,
    r.item_level != null ? el('span', 'ilvl', `item level ${r.item_level}`) : null,
    stale ? el('span', 'stale', `read ${span(Date.now() / 1000 - r.read_at)} ago`) : null];
  const head = el(hasSets ? 'button' : 'div', 'head' + (hasSets ? '' : ' static'), ...info);
  if (r.class && CLASS[r.class]) head.querySelector('.cls').style.color = CLASS[r.class];
  const sets = el('div', 'sets'); sets.hidden = true;
  if (hasSets) {
    for (const [name, ss] of Object.entries(r.sets)) {
      const s = isObj(ss) ? ss : {};
      const kids = [];
      const rule = isObj(S.d.set_rules) ? S.d.set_rules[name] : null;
      if (rule != null) kids.push(el('p', 'rule', String(rule)));
      kids.push(el('h5', '', String(name), s.status != null ? el('span', 'status', ' · ' + s.status) : null));
      if (isObj(s.resistances_from_items) && Object.keys(s.resistances_from_items).length) kids.push(el('p', 'setres', 'set resistances: ' + resLine(s.resistances_from_items)));
      if (isObj(s.pieces) && Object.keys(s.pieces).length) kids.push(gearList(Object.entries(s.pieces)));
      kids.push(...extra(s, SET_KEYS));
      sets.append(el('div', 'set', ...kids));
    }
    const toggle = el('span', 'toggle', 'sets ▾');
    head.append(toggle);
    head.type = 'button'; head.setAttribute('aria-expanded', 'false');
    head.onclick = () => { const open = !sets.hidden; sets.hidden = open; head.setAttribute('aria-expanded', String(!open)); toggle.textContent = open ? 'sets ▾' : 'sets ▴'; };
  }
  const body = el('div', 'body');
  if (isObj(r.talents) && Object.keys(r.talents).length) body.append(el('p', 'trees', Object.entries(r.talents).map(([k, v]) => `${k} ${v}`).join(' · ')));
  if (isObj(r.resistances_from_items) && Object.keys(r.resistances_from_items).length) body.append(el('p', 'resists', resLine(r.resistances_from_items)));
  if (isObj(r.worn) && Object.keys(r.worn).length) body.append(gearList(Object.entries(r.worn)));
  body.append(...extra(r, RAIDER_KEYS));
  art.append(head, body, sets);
  return art;
}

function team() {
  const t = $('team'), raiders = (isObj(S.d) && Array.isArray(S.d.raiders)) ? S.d.raiders : [];
  const groups = new Map();
  for (const r of raiders) { const p = (isObj(r) && r.party) || '(no party)'; if (!groups.has(p)) groups.set(p, []); groups.get(p).push(r); }
  const kids = [];
  for (const [party, rs] of groups) {
    const sec = el('section', 'party');
    sec.append(el('h3', 'party-h', party === '(no party)' ? 'No party' : cap(party) + "'s party", el('span', 'count', String(rs.length))));
    const grid = el('div', 'cards');
    for (const r of rs) grid.append(raiderCard(r));
    sec.append(grid); kids.push(sec);
  }
  if (!kids.length) kids.push(el('p', 'none', 'No raiders right now.'));
  t.replaceChildren(...kids);
}

function raidRow(raid) {
  raid = isObj(raid) ? raid : {};
  const row = el('div', 'raid');
  const bosses = Array.isArray(raid.bosses) ? raid.bosses : [];
  const mastered = (raid.clears_without_a_full_wipe || 0) > 0;
  const closed = raid.closed != null;
  const head = [el('span', 'raid-nm', raid.name != null ? raid.name : '')];
  if (raid.players != null) head.push(el('span', 'raid-players', `${raid.players}-player`));
  head.push(el('span', !closed && mastered ? 'badge ok' : 'badge', closed ? 'closed' : mastered ? 'mastered' : 'in progress'));
  if (!closed && (raid.clears != null || raid.clears_without_a_full_wipe != null)) head.push(el('span', 'raid-clears', `${raid.clears != null ? raid.clears : 0} clears · ${raid.clears_without_a_full_wipe != null ? raid.clears_without_a_full_wipe : 0} without a full wipe`));
  row.append(el('div', 'raid-head', ...head));
  if (bosses.length) {
    const bar = el('div', 'bossbar');
    const chips = el('div', 'chips');
    for (const bb of bosses) {
      const b = isObj(bb) ? bb : {};
      const killed = (b.kills || 0) > 0;
      // the boss's story is the hover title of the square, never text spilling out of it
      let title = `${b.name != null ? b.name : '?'}: ${killed ? b.kills + ' kill' + (b.kills === 1 ? '' : 's') : 'not killed'}`;
      if (b.best_deaths != null) title += `, best ${b.best_deaths} death${b.best_deaths === 1 ? '' : 's'}`;
      if (b.last_kill != null) title += `, last ${fmtUTC(b.last_kill)}`;
      const seg = el('span', killed ? 'boss killed' : 'boss'); seg.title = title; bar.append(seg);
      // and a labelled chip under the bar: the name and its kills; one never killed is a plain empty chip; best deaths on hover
      const chip = el('span', 'chip' + (killed ? '' : ' empty'), (b.name != null ? b.name : '?') + (killed ? ` (x${b.kills})` : ''));
      chip.title = b.best_deaths != null ? `best ${b.best_deaths} death${b.best_deaths === 1 ? '' : 's'}` : 'best deaths unknown';
      chips.append(chip);
    }
    row.append(bar, chips);
  }
  if (Array.isArray(raid.optional_bosses) && raid.optional_bosses.length) row.append(el('p', 'opt', 'optional bosses: ' + raid.optional_bosses.join(', ')));
  if (closed) row.append(el('p', 'closed', String(raid.closed)));
  let reset;
  if (raid.next_reset != null) reset = `opens again ${countdown(raid.next_reset * 1000 - Date.now())} · ${fmtUTC(raid.next_reset)}`;
  else if (raid.saved_until == null) reset = 'open now';
  else reset = `saved until ${fmtUTC(raid.saved_until)}`;
  row.append(el('p', 'reset', reset));
  row.append(...extra(raid, RAID_KEYS));
  return row;
}

function raidsSection() {
  const host = $('raids'), raids = (isObj(S.d) && Array.isArray(S.d.raids)) ? S.d.raids : [];
  if (!raids.length) { host.replaceChildren(); host.hidden = true; return; }   // the part is not there: show nothing
  host.hidden = false;
  const kids = [el('h2', '', 'The Raids')];
  for (const raid of raids) kids.push(raidRow(raid));
  host.replaceChildren(...kids);
}

function written() {
  const w = S.d.written_at;
  if (typeof w === 'number') return fmtUTC(w);
  if (typeof w === 'string' && !isNaN(Date.parse(w))) return fmtUTC(Date.parse(w) / 1000);
  return w != null ? String(w) : '?';
}
function glance() {
  const g = $('glance'), d = S.d, kids = [];
  const n = Array.isArray(d.raiders) ? d.raiders.length : 0;
  const parts = [`Written ${written()}`];
  if (d.every_seconds != null) parts.push(every(d.every_seconds));
  parts.push(n === 1 ? '1 raider' : `${n} raiders`);
  kids.push(el('p', 'line', parts.join(' · ')));
  kids.push(...extra(d, TOP_KEYS));
  g.replaceChildren(...kids);
}
// the notes that explain the file's fields live in one small fold, closed by default, out of the viewer's face
function about() {
  const host = $('about'), notes = [];
  if (Array.isArray(S.d.notes)) for (const n of S.d.notes) notes.push(n);
  if (Array.isArray(S.d.raid_notes)) for (const n of S.d.raid_notes) notes.push(n);
  if (!notes.length) { host.replaceChildren(); host.hidden = true; return; }
  host.hidden = false;
  const det = el('details', 'fold');
  det.append(el('summary', '', 'About these numbers'));
  const ul = el('ul');
  for (const n of notes) ul.append(el('li', '', String(n)));
  det.append(ul);
  host.replaceChildren(det);
}
function age() {
  const a = $('age');
  if (!isObj(S.d)) return;
  const w = S.d.written_at;
  if (typeof w === 'number') { const s = Date.now() / 1000 - w; a.textContent = s >= 0 ? `Updated ${span(s)} ago` : `Written ${fmtUTC(w)}`; }
}
function draw() { glance(); raidsSection(); team(); about(); age(); }
async function load() {
  try {
    const r = await fetch('../data/raidteam.json', { cache: 'no-cache' }); if (!r.ok) throw 0;
    S.d = await r.json();
  } catch { if (!S.d) $('age').textContent = 'The raid team cannot be read right now. It tries again in a minute.'; return; }
  draw();
}
load(); setInterval(load, 60000);