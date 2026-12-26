// The rankings page: one small JSON file, both sides beside each other, everything else is choosing and drawing.
'use strict';
const TITLES = {
  alliance: ['Private', 'Corporal', 'Sergeant', 'Master Sergeant', 'Sergeant Major', 'Knight', 'Knight-Lieutenant', 'Knight-Captain', 'Knight-Champion', 'Lieutenant Commander', 'Commander', 'Marshal', 'Field Marshal', 'Grand Marshal'],
  horde: ['Scout', 'Grunt', 'Sergeant', 'Senior Sergeant', 'First Sergeant', 'Stone Guard', 'Blood Guard', 'Legionnaire', 'Centurion', 'Champion', 'Lieutenant General', 'General', 'Warlord', 'High Warlord'] };
const NEED = ['above 0', '2,000', ...Array.from({ length: 11 }, (_, i) => ((i + 1) * 5000).toLocaleString('en')), 'above 60,000'];
const NAME = { alliance: 'Alliance', horde: 'Horde' }, STEP = 25, TOP = 3;
const $ = id => document.getElementById(id), num = n => n.toLocaleString('en');
const S = { data: null, view: 'now', bracket: '', find: '', side: 'alliance', shown: { alliance: STEP, horde: STEP } };

function el(tag, cls, ...kids) { const e = document.createElement(tag); if (cls) e.className = cls; e.append(...kids.filter(k => k != null)); return e; }

// Our own insignia. A shield for the Alliance, a spiked iron plate for the Horde. Ranks 1 to 5 carry one to five
// chevrons, 6 to 10 one to five bars under a blade, 11 to 14 one to four stars in a wreath.
function insignia(side, rank) {
  const A = side === 'alliance', metal = rank > 10 ? '#f0cb6b' : rank > 5 ? '#d5dbe2' : '#c08a52', dark = A ? '#16305a' : '#5a1712', mid = A ? '#2b62b0' : '#a02d24';
  const plate = A ? 'M32 3 58 11V37C58 53 46 64 32 70 18 64 6 53 6 37V11Z' : 'M32 2 41 11 59 7 55 24 62 36 54 47 53 61 40 59 32 71 24 59 11 61 10 47 2 36 9 24 5 7 23 11Z';
  const star = (x, y, r) => { let d = ''; for (let i = 0; i < 10; i++) { const a = Math.PI * (i / 5 - .5), q = i % 2 ? r * .42 : r; d += (i ? 'L' : 'M') + (x + q * Math.cos(a)).toFixed(1) + ' ' + (y + q * Math.sin(a)).toFixed(1); } return `<path d="${d}Z" fill="${metal}"/>`; };
  let g = '';
  if (rank <= 5) for (let i = 0; i < rank; i++) { const y = 37 + (rank - 1) * 3.6 - i * 7.2; g += `<path d="M18 ${y + 5} 32 ${y - 4} 46 ${y + 5}" fill="none" stroke="${metal}" stroke-width="4"/>`; }
  else if (rank <= 10) {
    g = `<path d="M32 12 36 18V37H28V18Z" fill="${metal}"/><path d="M22 37H42V41H22ZM30 41H34V46H30Z" fill="${metal}"/>`;
    const n = rank - 5; for (let i = 0; i < n; i++) g += `<path d="M${32 - n * 3 + i * 6 + .9} 49h4.2v9h-4.2z" fill="${metal}"/>`;
  } else {
    for (const m of [-1, 1]) for (let i = 0; i < 5; i++) { const a = .35 + i * .5, x = 32 + m * 19 * Math.sin(a), y = 36 + 19 * Math.cos(a); g += `<ellipse cx="${x.toFixed(1)}" cy="${y.toFixed(1)}" rx="2.3" ry="5" fill="${metal}" transform="rotate(${(m * (62 - i * 27)).toFixed(0)} ${x.toFixed(1)} ${y.toFixed(1)})"/>`; }
    const P = [[[32, 36, 12]], [[25, 36, 8], [39, 36, 8]], [[32, 29, 7.5], [24.5, 41, 7.5], [39.5, 41, 7.5]], [[32, 26.5, 7], [22.5, 36.5, 7], [41.5, 36.5, 7], [32, 46, 7]]][rank - 11];
    g += P.map(p => star(...p)).join('');
  }
  const t = document.createElement('template');
  t.innerHTML = `<svg viewBox="0 0 64 73" aria-hidden="true"><path d="${plate}" fill="${dark}" stroke="${metal}" stroke-width="2.6" stroke-linejoin="round"/><path d="${plate}" fill="${mid}" transform="translate(4.8 5.4) scale(.85)"/>${g}</svg>`;
  return t.content.firstChild;
}

const VIEW = { now: ['honor', 'Honor', 'honor'], ranks: ['points', 'Points', 'rank points'], total: ['total', 'Kills', 'kills'] };      // sorted by, column, unit
const title = (side, rank) => rank ? TITLES[side][rank - 1] : 'No rank yet';

function rows(side) {      // this side's list; the search comes after, so a place stays true
  const [lo, hi] = S.bracket ? S.bracket.split('-').map(Number) : [1, 80], k = VIEW[S.view][0];
  const all = S.data.rows.filter(r => r.side === side && r[k] > 0).map(r => ({ ...r, n: r[k], shown: S.view === 'now' ? r.soonrank : r.rank }));
  if (S.view === 'now') { all.sort((a, b) => (a.standing || 1e9) - (b.standing || 1e9) || b.n - a.n || (a.name < b.name ? -1 : 1)); for (const r of all) r.place = r.standing; }
  else { all.sort((a, b) => b.n - a.n || (a.name < b.name ? -1 : 1)); all.forEach((r, i) => { r.place = i + 1; }); }
  return all.filter(r => r.level >= lo && r.level <= hi);
}

function line(side, r) {      // the title, and what is still open about it
  if (S.view !== 'now') return title(side, r.rank);
  if (!r.standing) return `${r.kills} of the ${S.data.min_kills} kills needed`;
  const would = r.soonrank === r.rank ? 'stays ' + title(side, r.rank) : 'would be ' + title(side, r.soonrank);
  return r.rank && r.soonrank !== r.rank ? `${title(side, r.rank)}, ${would}` : would[0].toUpperCase() + would.slice(1);
}

function rise(side, r) {      // one fighter's rank after each finished period, the newest twelve
  return el('ol', 'rise', ...S.data.rose[r.name].slice(-12).map(([n, place, points, rank]) => el('li', '', insignia(side, rank), el('b', '', title(side, rank)), `period ${n}, ${place ? 'place ' + place : 'not ranked'}`, el('br'), num(Math.round(points)) + ' points')));
}

function named(side, r, put) {      // the name; with a past it opens how the fighter rose, which put() sets into the page and gives back
  if (!S.data.rose[r.name]) return el('span', 'nm', r.name);
  const b = Object.assign(el('button', 'nm', r.name), { type: 'button', title: 'How this fighter rose' }); let open = null;
  b.setAttribute('aria-expanded', 'false');
  b.onclick = () => { if (open) { open.remove(); open = null; } else open = put(rise(side, r)); b.setAttribute('aria-expanded', String(!!open)); };
  return b;
}

function hall(side) {
  const all = rows(side), q = S.find.trim().toLowerCase(), list = q ? all.filter(r => r.name.toLowerCase().includes(q)) : all, box = $(side), [, col, unit] = VIEW[S.view];
  const sum = all.reduce((a, r) => a + r.n, 0), is = r => `Level ${r.level} ${r.race} ${r.class}`, ranked = all.filter(r => r.place).length;
  box.replaceChildren(el('div', 'banner', el('h2', '', NAME[side]), el('p', '', S.view === 'ranks' ? `${num(all.length)} with a rank` : `${num(ranked)} ranked, ${num(sum)} ${unit}`)));
  if (!list.length) { box.append(el('p', 'none', q ? `Nobody of the ${NAME[side]} here is called “${S.find.trim()}”.` : 'Nobody at these levels yet.')); return; }
  const top = q ? [] : list.slice(0, TOP).filter(r => r.place), rest = list.slice(top.length, top.length + S.shown[side]);
  if (top.length) box.append(el('ol', 'champs', ...top.map(r => { const li = el('li'), nm = named(side, r, o => { li.append(o); return o; });
    li.append(insignia(side, r.shown), el('div', '', el('div', 'title-of', line(side, r)), nm, el('div', 'is', `${is(r)}, place ${r.place}`), el('div', 'k', el('b', '', num(Math.round(r.n))), ' ' + unit + (S.view === 'now' ? `, ${num(r.kills)} kills` : '')))); return li; })));
  if (rest.length) {
    const now = S.view === 'now', heads = [['Place', ''], ['', ''], ['Name', ''], ['Level', 'n c-level'], ['Race', 'c-race'], ['Class', 'c-class'], ...(now ? [['Kills', 'n c-kills']] : []), [col, 'n']], body = el('tbody');
    for (const r of rest) {
      const nm = named(side, r, o => { const row = el('tr', '', Object.assign(el('td', '', o), { colSpan: heads.length })); tr.after(row); return row; });
      const tr = el('tr', r.place ? '' : 'out', el('td', 'place', r.place ? String(r.place) : '–'), el('td', 'in', r.shown ? insignia(side, r.shown) : ''), el('td', '', nm, el('span', 'title-of', line(side, r)), el('span', 'is', is(r))),
        el('td', 'n c-level', String(r.level)), el('td', 'c-race', r.race), el('td', 'c-class', r.class), now ? el('td', 'n c-kills', num(r.kills)) : null, el('td', 'n k', num(Math.round(r.n))));
      body.append(tr);
    }
    box.append(el('table', '', el('thead', '', el('tr', '', ...heads.map(([t, c]) => el('th', c, t)))), body));
  }
  const left = list.length - top.length - rest.length;
  if (left > 0) { const b = el('button', 'more', `Show ${Math.min(left, STEP)} more of ${num(left)}`); b.type = 'button'; b.onclick = () => { S.shown[side] += STEP; hall(side); }; box.append(b); }
}

const day = (t, long) => new Date(t * 1000).toLocaleString('en', { weekday: long ? 'long' : undefined, month: 'long', day: 'numeric', hour: '2-digit', minute: '2-digit', hourCycle: 'h23' });
const span = d => d === 7 ? 'week' : d === 1 ? 'day' : d < 1 ? `${+(d * 24).toFixed(1)} hours` : `${d} days`;
function draw() {
  const d = S.data;
  hall('alliance'); hall('horde');
  $('halls').dataset.side = S.side; $('halls').classList.toggle('both', !!S.find.trim());
  $('hint').replaceChildren(...(S.view === 'now' ? [el('b', '', 'Not final.'), ` Period ${d.number} runs from ${day(d.start)} to ${day(d.end, true)}, your time. Each title is the one this fighter would get if it ended now.`]
    : S.view === 'ranks' ? [`Ranks as of the end of period ${d.number - 1}.` + (Object.keys(d.rose).length ? ' Choose a name to see how that fighter rose.' : '')] : [d.periods.length ? 'Honorable kills since each fighter began. Titles are the ranks held now.' : 'Honorable kills since each fighter began. The first ranks are given when period 1 ends.']));
  const h = new URLSearchParams(); if (S.view !== 'now') h.set('list', S.view); if (S.bracket) h.set('levels', S.bracket); if (S.find.trim()) h.set('name', S.find.trim()); if (S.side !== 'alliance') h.set('side', S.side);
  history.replaceState(null, '', h.size ? '#' + h : location.pathname);
}

function past() {
  const d = S.data, one = (side, x) => x ? el('td', '', insignia(side, x[3]), el('span', 'nm', x[0]), el('span', 'is', title(side, x[3])), el('span', 'is', num(x[1]) + ' honor')) : el('td', '', 'nobody ranked');
  $('past').hidden = !d.periods.length;
  $('periods').tBodies[0].replaceChildren(...d.periods.slice().reverse().map(p => el('tr', '', el('td', '', day(p.end)), one('alliance', p.alliance.first), one('horde', p.horde.first), el('td', '', [...p.alliance.top, ...p.horde.top].join(', ') || 'nobody yet'))));
  $('rule').textContent = `Every ${span(d.days)} the honor earned in that time is counted. Whoever has at least ${d.min_kills} honorable kills in it gets a place on their side, and the place gives rank points, 13,000 at most. Before that a fifth of the old points is lost; when a fighter earns less than that, half the difference is taken, 2,500 at most. The points make the rank.`;
}

async function load() {
  try {
    const r = await fetch('../data/rankings.json?t=' + Math.floor(Date.now() / 60000), { cache: 'no-store' }); if (!r.ok) throw new Error(r.status);
    const d = await r.json(); d.rows = d.rows.map(v => Object.fromEntries(d.cols.map((c, i) => [c, v[i]]))); S.data = d;
  } catch (e) { if (!S.data) $('hint').textContent = 'The rankings could not be loaded. Please try again in a few minutes.'; return; }
  const d = S.data, sel = $('bracket'), have = b => d.rows.some(r => r.level >= b && r.level <= b + 9);
  sel.replaceChildren(new Option('All levels', ''), ...[10, 20, 30, 40, 50, 60, 70].filter(have).map(b => new Option(`${b} to ${b + 9}`, `${b}-${b + 9}`)), ...(have(80) ? [new Option('80', '80-80')] : []));
  sel.value = S.bracket; if (sel.selectedIndex < 0) { S.bracket = ''; sel.value = ''; }
  $('v-ranks').hidden = !d.periods.length; if (S.view === 'ranks' && !d.periods.length) { S.view = 'now'; $('tools').view.value = 'now'; }
  $('age').textContent = 'Counted ' + day(d.generated) + ', your time';
  past(); draw();
}

document.querySelector('.title a').onclick = e => { e.preventDefault(); $('how').scrollIntoView({ behavior: 'smooth' }); };      // the address keeps the choice
const h0 = new URLSearchParams(location.hash.slice(1));
if (h0.get('list') in VIEW) S.view = h0.get('list'); if (/^\d\d-\d\d$/.test(h0.get('levels') || '')) S.bracket = h0.get('levels'); S.find = h0.get('name') || ''; if (h0.get('side') === 'horde') S.side = 'horde';
$('tools').view.value = S.view; $('tools').side.value = S.side; $('find').value = S.find;
$('tools').addEventListener('submit', e => e.preventDefault());
$('tools').addEventListener('input', () => { if (!S.data) return; S.view = $('tools').view.value; S.side = $('tools').side.value; S.bracket = $('bracket').value; S.find = $('find').value; S.shown = { alliance: STEP, horde: STEP }; draw(); });
$('ranks').tBodies[0].append(...NEED.map((s, i) => el('tr', '', el('td', '', String(i + 1)), el('td', '', insignia('alliance', i + 1), TITLES.alliance[i]), el('td', '', insignia('horde', i + 1), TITLES.horde[i]), el('td', 'n', s))).reverse());
load(); setInterval(load, 300000);
