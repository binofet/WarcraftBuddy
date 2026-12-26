// The rankings page: one small JSON file, both sides beside each other, everything else is choosing and drawing.
'use strict';
const TITLES = {
  alliance: ['Private', 'Corporal', 'Sergeant', 'Master Sergeant', 'Sergeant Major', 'Knight', 'Knight-Lieutenant', 'Knight-Captain', 'Knight-Champion', 'Lieutenant Commander', 'Commander', 'Marshal', 'Field Marshal', 'Grand Marshal'],
  horde: ['Scout', 'Grunt', 'Sergeant', 'Senior Sergeant', 'First Sergeant', 'Stone Guard', 'Blood Guard', 'Legionnaire', 'Centurion', 'Champion', 'Lieutenant General', 'General', 'Warlord', 'High Warlord'] };
const SHARES = [100, 84.5, 69.7, 56.6, 43.6, 32.7, 22.8, 15.9, 10, 6, 3.5, 2, .8, .3];
const NAME = { alliance: 'Alliance', horde: 'Horde' }, STEP = 25, TOP = 3;
const $ = id => document.getElementById(id), num = n => n.toLocaleString('en');
const S = { data: null, period: 'all', bracket: '', find: '', side: 'alliance', shown: { alliance: STEP, horde: STEP } };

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

function rows(side) {      // this side in the chosen period and levels, with places; the search comes after, so a place stays true
  const [lo, hi] = S.bracket ? S.bracket.split('-').map(Number) : [1, 80], k = S.period === 'week' ? 'week' : 'kills';
  const all = S.data.rows.filter(r => r.side === side && r.level >= lo && r.level <= hi && r[k] > 0).sort((a, b) => b[k] - a[k] || (a.name < b.name ? -1 : 1));
  return all.map((r, i) => ({ ...r, place: i + 1, n: r[k] }));
}

function hall(side) {
  const all = rows(side), q = S.find.trim().toLowerCase(), list = q ? all.filter(r => r.name.toLowerCase().includes(q)) : all, box = $(side);
  const kills = all.reduce((a, r) => a + r.n, 0), title = r => TITLES[side][r.rank - 1], is = r => `Level ${r.level} ${r.race} ${r.class}`;
  box.replaceChildren(el('div', 'banner', el('h2', '', NAME[side]), el('p', '', `${num(all.length)} ranked, ${num(kills)} kills`)));
  if (!list.length) return box.append(el('p', 'none', q ? `Nobody of the ${NAME[side]} here is called “${S.find.trim()}”.` : S.period === 'week' ? 'No honorable kill at these levels yet this week.' : 'Nobody at these levels has a kill yet.')), 0;
  const top = q ? [] : list.slice(0, TOP), rest = list.slice(top.length, top.length + S.shown[side]);
  if (top.length) box.append(el('ol', 'champs', ...top.map(r => el('li', '', insignia(side, r.rank), el('div', '', el('div', 'title-of', title(r)), el('div', 'nm', r.name), el('div', 'is', `${is(r)}, place ${r.place}`), el('div', 'k', el('b', '', num(r.n)), ' kills'))))));
  if (rest.length) {
    const head = el('tr', '', ...[['Place', ''], ['', ''], ['Name', ''], ['Level', 'n c-level'], ['Race', 'c-race'], ['Class', 'c-class'], ['Kills', 'n']].map(([t, c]) => el('th', c, t)));
    box.append(el('table', '', el('thead', '', head), el('tbody', '', ...rest.map(r => el('tr', '', el('td', 'place', String(r.place)), el('td', 'in', insignia(side, r.rank)),
      el('td', '', el('span', 'nm', r.name), el('span', 'title-of', title(r)), el('span', 'is', is(r))), el('td', 'n c-level', String(r.level)), el('td', 'c-race', r.race), el('td', 'c-class', r.class), el('td', 'n k', num(r.n)))))));
  }
  const left = list.length - top.length - rest.length;
  if (left > 0) { const b = el('button', 'more', `Show ${Math.min(left, STEP)} more of ${num(left)}`); b.type = 'button'; b.onclick = () => { S.shown[side] += STEP; hall(side); }; box.append(b); }
  return list.length;
}

const day = t => new Date(t * 1000).toLocaleString('en', { month: 'long', day: 'numeric', hour: '2-digit', minute: '2-digit', hour12: false });
function draw() {
  hall('alliance'); hall('horde');
  $('halls').dataset.side = S.side; $('halls').classList.toggle('both', !!S.find.trim());
  $('hint').textContent = S.period === 'week' ? `Kills since ${day(S.data.week)}, your time. Titles stay those of all time.` : S.bracket ? 'Places are within these levels. Titles count the whole side.' : '';
  const h = new URLSearchParams(); if (S.period !== 'all') h.set('period', S.period); if (S.bracket) h.set('levels', S.bracket); if (S.find.trim()) h.set('name', S.find.trim()); if (S.side !== 'alliance') h.set('side', S.side);
  history.replaceState(null, '', h.size ? '#' + h : location.pathname);
}

async function load() {
  try {
    const r = await fetch('../data/rankings.json?t=' + Math.floor(Date.now() / 60000), { cache: 'no-store' }); if (!r.ok) throw new Error(r.status);
    const d = await r.json(); d.rows = d.rows.map(v => Object.fromEntries(d.cols.map((c, i) => [c, v[i]]))); S.data = d;
  } catch (e) { if (!S.data) $('hint').textContent = 'The rankings could not be loaded. Please try again in a few minutes.'; return; }
  const d = S.data, sel = $('bracket'), have = b => d.rows.some(r => r.level >= b && r.level <= b + 9);
  sel.replaceChildren(new Option('All levels', ''), ...[10, 20, 30, 40, 50, 60, 70].filter(have).map(b => new Option(`${b} to ${b + 9}`, `${b}-${b + 9}`)), ...(have(80) ? [new Option('80', '80-80')] : []));
  sel.value = S.bracket; if (sel.selectedIndex < 0) { S.bracket = ''; sel.value = ''; }
  $('age').textContent = 'Counted ' + day(d.generated) + ', your time';
  $('who').textContent = `On the list is everybody who fights in battlegrounds and has at least one honorable kill.` + (d.waiting ? ` ${num(d.waiting)} more fighters join as soon as their game program can report their kills.` : '');
  draw();
}

document.querySelector('.title a').onclick = e => { e.preventDefault(); $('ladder-h').scrollIntoView({ behavior: 'smooth' }); };      // the address keeps the choice
const h0 = new URLSearchParams(location.hash.slice(1));
if (h0.get('period') === 'week') S.period = 'week'; if (/^\d\d-\d\d$/.test(h0.get('levels') || '')) S.bracket = h0.get('levels'); S.find = h0.get('name') || ''; if (h0.get('side') === 'horde') S.side = 'horde';
$('tools').period.value = S.period; $('tools').side.value = S.side; $('find').value = S.find;
$('tools').addEventListener('submit', e => e.preventDefault());
$('tools').addEventListener('input', () => { if (!S.data) return; S.period = $('tools').period.value; S.side = $('tools').side.value; S.bracket = $('bracket').value; S.find = $('find').value; S.shown = { alliance: STEP, horde: STEP }; draw(); });
$('ranks').tBodies[0].append(...SHARES.map((s, i) => el('tr', '', el('td', '', String(i + 1)), el('td', '', insignia('alliance', i + 1), TITLES.alliance[i]), el('td', '', insignia('horde', i + 1), TITLES.horde[i]), el('td', 'n', s + '%'))).reverse());
load(); setInterval(load, 300000);
