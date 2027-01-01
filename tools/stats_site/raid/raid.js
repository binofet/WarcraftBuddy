// The raid team: one small JSON file, read again every minute; the raids, the parties and a sheet per raider are all there is.
// Nothing here keeps a list of slots, sets, classes or resistances: whatever the file holds is drawn, in the file's order,
// and a field the page does not know is shown plainly instead of breaking the page.
// The forty are the way in — one compact line each, in its party; a raider opens to a character sheet (raid/#maldan):
// the gear in the file's slot order down the left and right of the picture, one tab per set. Every piece of gear is a
// link to its Wowhead page for this game version; Wowhead's own script (loaded once, in index.html) turns the links into
// icons with hover tooltips, and when that script does not load the page works exactly as before: plain links, no icons.
'use strict';
const $ = id => document.getElementById(id), S = { d: null, tab: null, for: null };
const cap = s => s == null ? s : String(s).charAt(0).toUpperCase() + String(s).slice(1);
const el = (tag, cls, ...kids) => { const e = document.createElement(tag); if (cls) e.className = cls; e.append(...kids.filter(k => k != null && k !== '')); return e; };
// the class colours the dungeon board already uses, so a raider reads the same on either page; a class not in the list keeps the plain colour
const CLASS = { Warrior: '#a8794b', Paladin: '#e07aa5', Hunter: '#7fae4a', Rogue: '#d9c23e', Priest: '#e8e8e8', Shaman: '#2f6fd0', Mage: '#4db4d4', Warlock: '#8067c0', Druid: '#e0761a', 'Death Knight': '#b3243a' };
const QUALITY = { poor: 'q-poor', common: 'q-common', uncommon: 'q-uncommon', rare: 'q-rare', epic: 'q-epic' };
const TOP_KEYS = ['written_at', 'every_seconds', 'raiders', 'raids', 'raid_notes', 'set_rules', 'notes'];
const RAIDER_KEYS = ['name', 'class', 'race', 'level', 'role', 'party', 'read_at', 'spec', 'talents', 'talent_picks', 'item_level', 'worn', 'resistances_from_items', 'sets'];
const SET_KEYS = ['status', 'pieces', 'resistances_from_items'];
const ITEM_KEYS = ['item', 'name', 'item_level', 'quality', 'resistances', 'worn_now'];
const RAID_KEYS = ['name', 'key', 'players', 'level', 'sizes', 'state', 'bosses', 'clears', 'clears_without_a_full_wipe', 'saved_until', 'next_reset', 'reset_every_seconds', 'groups', 'visits', 'optional_bosses', 'closed'];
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

// --- the armory: the forty are the way in, one raider opens to a character sheet ---
const WH_ITEM = 'https://www.wowhead.com/wotlk/item=';
const hashNow = () => { let h = ''; try { h = String((typeof location !== 'undefined' && location.hash) || ''); } catch (e) { h = ''; } try { return decodeURIComponent(h.replace(/^#/, '')).toLowerCase(); } catch (e) { return h.replace(/^#/, '').toLowerCase(); } };
// Wowhead's script adds the icons and the hover tooltips to every item link; called after each draw or redraw.
// When the script did not load, this does nothing and the links stay plain.
function refreshWow() { try { const w = window.$WowheadPower; if (w && w.refreshLinks) w.refreshLinks(); } catch (e) { /* not loaded: the page works as before */ } }
// one piece of gear: a link to its Wowhead page for this game version, in a new tab, in its quality colour
function itemLink(it) {
  if (!isObj(it) || it.item == null || it.item === '') return null;
  const a = document.createElement('a');
  a.href = WH_ITEM + it.item; a.target = '_blank'; a.rel = 'noopener';
  a.className = 'pitem ' + (QUALITY[it.quality] || '');
  a.textContent = it.name != null ? String(it.name) : 'item ' + it.item;
  return a;
}
// the file's slot keys in plain words; a key not named here is shown as it stands — the page keeps no list of slots
const SLOT_WORDS = { head: 'Head', neck: 'Neck', shoulders: 'Shoulders', chest: 'Chest', waist: 'Waist', legs: 'Legs', feet: 'Feet', wrists: 'Wrists', hands: 'Hands', finger1: 'Ring 1', finger2: 'Ring 2', trinket1: 'Trinket 1', trinket2: 'Trinket 2', back: 'Back', main_hand: 'Main hand', off_hand: 'Off hand', ranged: 'Ranged' };
const slotName = s => { const k = String(s); return SLOT_WORDS[k] || k; };
// one slot of the paper doll: the slot's name, the piece's icon and name (once Wowhead's script has iconised the link),
// and on hover everything the cell does not show — level, resistances, worn status, unknown fields — plainly
function slotCell(slot, it, notWorn) {
  it = isObj(it) ? it : {};
  const has = it.item != null || it.name != null;
  const cell = el('div', 'pslot' + (has ? '' : ' empty') + (notWorn ? ' notworn' : ''));
  cell.append(el('span', 'sname', slotName(slot)));
  cell.append(itemLink(it) || el('span', 'item ' + (QUALITY[it.quality] || ''), it.name != null ? String(it.name) : ''));
  const bits = [];
  if (it.item_level != null) bits.push('item level ' + it.item_level);
  if (isObj(it.resistances) && Object.keys(it.resistances).length) bits.push(resLine(it.resistances));
  if (notWorn) bits.push('not worn now'); else if (it.worn_now === true) bits.push('worn now');
  for (const [k, v] of Object.entries(it)) if (!ITEM_KEYS.includes(k)) bits.push(`${k}: ${fmt(v)}`);
  if (bits.length) cell.title = bits.join(' · ');
  return cell;
}
// the doll: the file's slot order down the left and right sides, weapons (a hand slot, or the ranged one) in a row
// under the picture; no list of slots is kept here, whatever the file holds is drawn in its order
function dollColumns(pieces, mark) {
  const entries = Object.entries(isObj(pieces) ? pieces : {});
  const isWeapon = s => /hand$/.test(String(s)) || String(s) === 'ranged';
  const rest = entries.filter(([s]) => !isWeapon(s));
  const half = Math.ceil(rest.length / 2);
  const notWorn = ([, it]) => mark && isObj(it) && it.worn_now === false;
  const column = list => { const c = el('div', 'col'); for (const e of list) c.append(slotCell(e[0], e[1], notWorn(e))); return c; };
  const weapons = el('div', 'weapons');
  for (const e of entries) if (isWeapon(e[0])) weapons.append(slotCell(e[0], e[1], notWorn(e)));
  return { left: column(rest.slice(0, half)), right: column(rest.slice(half)), weapons };
}

// the picture manifest: the raiders data/portraits/portraits.json lists, each with when it was drawn, and how the views to turn lie on their sheet. No such file, or one that cannot be
// read: no pictures for anyone, and no error — the page asks for no picture it was not listed for
async function portraits() {
  if (S.portraits !== undefined) return S.portraits;
  S.portraits = null;
  try {
    const r = await fetch('../data/portraits/portraits.json', { cache: 'no-cache' });
    if (r.ok) {
      const j = await r.json(), names = new Map();
      // one that never was drawn is listed only with the gear that failed
      for (const [k, v] of Object.entries(isObj(j) && isObj(j.raiders) ? j.raiders : {})) if (isObj(v) && v.drawn_at) names.set(k.toLowerCase(), v.drawn_at);
      S.portraits = names;
      S.turn = isObj(j) && isObj(j.turn) && j.turn.frames && j.turn.columns ? j.turn : null;
    }
  } catch { /* no manifest: no pictures */ }
  return S.portraits;
}
// one box for each raider, kept: the sheet is drawn anew every minute, and who has been turned stays turned
const boxes = new Map();
function portraitBox(name) {
  const key = name.toLowerCase();
  if (!boxes.has(key)) {
    const at = '../data/portraits/' + key, drawn = '.webp?' + S.portraits.get(key), img = document.createElement('img');
    img.src = at + '-full' + drawn;
    img.alt = name;
    img.onerror = () => img.remove();
    boxes.set(key, el('div', 'portrait', img));
    if (S.turn && typeof turnable === 'function') turnable(img, at + '-turn' + drawn, S.turn);
  }
  return boxes.get(key);
}

function sheet(r) {
  const host = $('sheet'), focus = document.activeElement, held = focus && focus.closest('.portrait') ? focus : null;
  r = isObj(r) ? r : {};
  if (S.for !== r.name) { S.for = r.name; S.tab = null; }
  // the views: what is worn now, then each set by its name — the file's order, no list kept here
  const views = [{ key: null, label: 'Worn now', pieces: r.worn, res: r.resistances_from_items, set: null }];
  for (const [name, ss] of Object.entries(isObj(r.sets) ? r.sets : {})) {
    const s = isObj(ss) ? ss : {};
    views.push({ key: name, label: String(name), pieces: isObj(s.pieces) ? s.pieces : {}, res: s.resistances_from_items, set: s });
  }
  const v = views.find(x => x.key === S.tab) || views[0];
  const stale = typeof r.read_at === 'number' && (Date.now() / 1000 - r.read_at) > HOUR;

  const head = el('div', 'sheet-h',
    el('span', 'nm', r.name != null ? String(r.name) : ''),
    r.class != null ? el('span', 'cls', String(r.class)) : null,
    r.race != null ? el('span', 'race', String(r.race)) : null,
    r.level != null ? el('span', 'race', 'level ' + r.level) : null,
    r.role != null ? el('span', 'role', String(r.role)) : null,
    r.party != null ? el('span', 'party', String(r.party) + "'s party") : null,
    stale ? el('span', 'stale', `read ${span(Date.now() / 1000 - r.read_at)} ago`) : null);
  const clsEl = head.querySelector('.cls');
  if (clsEl && r.class && CLASS[r.class]) clsEl.style.color = CLASS[r.class];

  const tabs = el('div', 'tabs');
  for (const view of views) {
    const b = el('button', 'tab', view.label);
    b.type = 'button';
    b.setAttribute('aria-pressed', String(view.key === v.key));
    b.onclick = () => { S.tab = view.key; draw(); };
    tabs.append(b);
  }

  const { left, right, weapons } = dollColumns(v.pieces, v.key != null);
  // the middle: the picture when the manifest lists this raider — no manifest or no listing means no box and
  // nothing asked for that would 404 — under it the spec, the talent points by tree, the item level and the
  // resistances of this view
  const named = r.name != null && String(r.name) !== '';
  const portrait = named && S.portraits && S.portraits.has(String(r.name).toLowerCase())
    ? portraitBox(String(r.name))
    : null;
  const info = el('div', 'info');
  if (r.spec != null) info.append(el('p', 'spec', String(r.spec)));
  if (isObj(r.talents) && Object.keys(r.talents).length) info.append(el('p', 'trees', Object.entries(r.talents).map(([k, x]) => `${k} ${x}`).join(' · ')));
  if (r.item_level != null) info.append(el('p', 'ilvl-line', `item level ${r.item_level}`));
  if (isObj(v.res) && Object.keys(v.res).length) info.append(el('p', 'resists', (v.key != null ? 'set resistances: ' : 'resistances: ') + resLine(v.res)));
  if (v.key != null) {
    if (v.set.status != null) info.append(el('p', 'status', 'set status: ' + v.set.status));
    const rule = isObj(S.d.set_rules) ? S.d.set_rules[v.key] : null;
    if (rule != null) info.append(el('p', 'rule', String(rule)));
    info.append(...extra(v.set, SET_KEYS));
  }
  const mid = el('div', 'mid', portrait, weapons, info);
  const dollEl = el('div', 'doll', left, mid, right);

  const back = el('a', 'back', '« the forty');
  back.href = '#';
  host.replaceChildren(el('article', 'sheetbox', back, head, tabs, dollEl, ...extra(r, RAIDER_KEYS)));
  host.hidden = false;
  if (held && held.isConnected) held.focus({ preventScroll: true });
}

function roster() {
  const t = $('team'), raiders = (isObj(S.d) && Array.isArray(S.d.raiders)) ? S.d.raiders : [];
  const groups = new Map();
  for (const r of raiders) { const p = (isObj(r) && r.party) || '(no party)'; if (!groups.has(p)) groups.set(p, []); groups.get(p).push(r); }
  const kids = [];
  for (const [party, rs] of groups) {
    const sec = el('section', 'party');
    sec.append(el('h3', 'party-h', party === '(no party)' ? 'No party' : cap(party) + "'s party", el('span', 'count', String(rs.length))));
    const rows = el('div', 'rows');
    for (const rr of rs) {
      const r = isObj(rr) ? rr : {};
      const a = el('a', 'rrow', el('span', 'rname', r.name != null ? String(r.name) : ''));
      a.href = '#' + encodeURIComponent(String(r.name != null ? r.name : '').toLowerCase());
      if (r.class != null) { const c = el('span', 'rcls', String(r.class)); if (CLASS[r.class]) c.style.color = CLASS[r.class]; a.append(c); }
      if (r.role != null) a.append(el('span', 'rrole', String(r.role)));
      if (r.item_level != null) { const il = el('span', 'rilvl', String(r.item_level)); il.title = 'item level'; a.append(il); }
      rows.append(a);
    }
    sec.append(rows);
    kids.push(sec);
  }
  if (!kids.length) kids.push(el('p', 'none', 'No raiders right now.'));
  t.replaceChildren(...kids);
  t.hidden = false;
}

function raidRow(raid) {
  raid = isObj(raid) ? raid : {};
  const row = el('div', 'raid');
  const bosses = Array.isArray(raid.bosses) ? raid.bosses : [];
  const mastered = (raid.clears_without_a_full_wipe || 0) > 0;
  const closed = raid.closed != null;
  const head = [el('span', 'raid-nm', raid.name != null ? raid.name : '')];
  if (raid.players != null) head.push(el('span', 'raid-players', `${raid.players}-player`));
  else if (Array.isArray(raid.sizes) && raid.sizes.length) head.push(el('span', 'raid-players', raid.sizes.join(' or ') + '-player'));
  // the state the file names is the state shown, as its own word; without one, the page's old reading stands
  const stateWord = raid.state != null ? String(raid.state) : (closed ? 'closed' : mastered ? 'mastered' : 'in progress');
  head.push(el('span', stateWord === 'mastered' || stateWord === 'cleared' ? 'badge ok' : 'badge', stateWord));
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
  } else {
    row.append(el('p', 'notyet', 'not yet'));   // a raid the file lists with no bosses: a plain "not yet"
  }
  if (Array.isArray(raid.optional_bosses) && raid.optional_bosses.length) row.append(el('p', 'opt', 'optional bosses: ' + raid.optional_bosses.join(', ')));
  if (closed) row.append(el('p', 'closed', String(raid.closed)));
  let reset;
  if (raid.next_reset != null) reset = `opens again ${countdown(raid.next_reset * 1000 - Date.now())} · ${fmtUTC(raid.next_reset)}`;
  // "open now" under a raid the team cannot enter says the wrong thing: a later or a closed raid shows no such line
  else if (raid.saved_until == null) reset = (stateWord === 'later' || closed) ? null : 'open now';
  else reset = `saved until ${fmtUTC(raid.saved_until)}`;
  if (reset != null) row.append(el('p', 'reset', reset));
  row.append(...extra(raid, RAID_KEYS));
  return row;
}

// the file's raid counts in words for the folded level lines; beyond twenty, the number as it stands
const NUM_WORDS = ['zero', 'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight', 'nine', 'ten', 'eleven', 'twelve', 'thirteen', 'fourteen', 'fifteen', 'sixteen', 'seventeen', 'eighteen', 'nineteen', 'twenty'];
const numWord = n => (typeof n === 'number' && n >= 0 && n < NUM_WORDS.length && n === Math.floor(n)) ? NUM_WORDS[n] : String(n);
function raidsSection() {
  const host = $('raids'), raids = (isObj(S.d) && Array.isArray(S.d.raids)) ? S.d.raids : [];
  if (!raids.length) { host.replaceChildren(); host.hidden = true; return; }   // the part is not there: show nothing
  host.hidden = false;
  const kids = [el('h2', '', 'The Raids')];
  // every raid of the file, in the file's order, grouped under its level; a raid the file gives no level is
  // listed plainly where it stands — no row is ever dropped for a missing field
  const groups = [];
  for (const rr of raids) {
    const r0 = isObj(rr) ? rr : {};
    const key = r0.level != null ? String(r0.level) : null;
    let g = key != null ? groups.find(x => x.key === key) : null;
    if (!g) { g = { key: key, rows: [] }; groups.push(g); }
    g.rows.push(r0);
  }
  for (const g of groups) {
    if (g.key == null) { for (const r0 of g.rows) kids.push(raidRow(r0)); continue; }
    // a level the team has not started at all folds shut to one line — click to open; any progress keeps it open
    const allLater = g.rows.every(r0 => r0.state != null && String(r0.state) === 'later');
    if (allLater) {
      const fold = el('details', 'level-fold');
      fold.append(el('summary', '', `Level ${g.key} · ${numWord(g.rows.length)} ${g.rows.length === 1 ? 'raid' : 'raids'} · later`));
      for (const r0 of g.rows) fold.append(raidRow(r0));
      kids.push(fold);
    } else {
      kids.push(el('h3', 'level-h', 'Level ' + g.key));
      for (const r0 of g.rows) kids.push(raidRow(r0));
    }
  }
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
function draw() {
  glance(); raidsSection();
  const h = hashNow();
  const raiders = (isObj(S.d) && Array.isArray(S.d.raiders)) ? S.d.raiders : [];
  const r = h ? raiders.find(x => isObj(x) && x.name != null && String(x.name).toLowerCase() === h) : null;
  const view = r ? 'sheet' : 'roster';
  if (r) { const t = $('team'); if (t) t.hidden = true; sheet(r); }   // a raider's name in the hash: that sheet, and the list gives way to it
  else { const s = $('sheet'); if (s) s.hidden = true; roster(); }
  // the sheet opens where it can be seen; the list comes back where it was; a redraw never moves the page
  if (view !== S.view && (view === 'sheet' || S.view)) {
    const node = $(view === 'sheet' ? 'sheet' : 'team');
    try { if (node && node.scrollIntoView) node.scrollIntoView(); } catch (e) {}
  }
  S.view = view;
  about(); age(); refreshWow();
}
async function load() {
  try {
    const r = await fetch('../data/raidteam.json', { cache: 'no-cache' }); if (!r.ok) throw 0;
    S.d = await r.json();
  } catch { if (!S.d) $('age').textContent = 'The raid team cannot be read right now. It tries again in a minute.'; return; }
  await portraits();   // once: the picture manifest, or nothing at all
  draw();
}
window.addEventListener('hashchange', draw);
window.addEventListener('load', refreshWow);
load(); setInterval(load, 60000);