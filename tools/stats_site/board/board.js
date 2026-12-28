// The dungeon board: one small JSON file, read again every minute; choosing a board and drawing it is all there is.
'use strict';
const FIRST = 24, PIN = { Warrior: '#a8794b', Paladin: '#e07aa5', Hunter: '#7fae4a', Rogue: '#d9c23e', Priest: '#e8e8e8', Shaman: '#2f6fd0', Mage: '#4db4d4', Warlock: '#8067c0', Druid: '#e0761a', 'Death Knight': '#b3243a' };
const $ = id => document.getElementById(id), S = { d: null, id: null, all: false };
const cap = s => s.charAt(0).toUpperCase() + s.slice(1);
const el = (tag, cls, ...kids) => { const e = document.createElement(tag); if (cls) e.className = cls; e.append(...kids.filter(k => k != null)); return e; };
const list = a => a.length < 2 ? a.join('') : a.slice(0, -1).join(', ') + ' and ' + a[a.length - 1];
const span = s => s < 90 ? 'a minute' : s < 5400 ? Math.round(s / 60) + ' minutes' : s < 129600 ? Math.round(s / 3600) + ' hours' : Math.round(s / 86400) + ' days';
const now = () => Date.now() / 1000;

function says(n, b) {
  const to = b.name;
  if (!n.quest) return n.runs ? `Been there, happy to help with ${to}.` : `No quest there, but happy to help with ${to}.`;
  if (n.runs) return `Still need something from ${to}.`;
  return `Looking for company for ${to}.`;
}
function board() {
  const b = S.d.boards.find(b => b.id === S.id), born = new Set(S.d.born || []);
  $('b-h').textContent = cap(b.name);
  $('b-p').textContent = `${b.side === 'both' ? 'Both factions, each its own groups' : cap(b.side)} · levels ${b.low} to ${b.high} · groups of ${b.size} · ` + (b.notes.length === 1 ? '1 note' : b.notes.length + ' notes');
  const show = [...b.notes].sort((x, y) => born.has(y.name) - born.has(x.name) || y.quest - x.quest).slice(0, S.all ? undefined : FIRST);
  $('notes').replaceChildren(...show.map(n => {
    const li = el('li', '', born.has(n.name) ? el('span', 'born', 'Born here') : null, el('span', 'nm', cap(n.name)), el('span', 'is', `${n.class}, level ${n.level}` + (b.side === 'both' ? `, ${cap(n.side || '')}` : '')),
      el('span', 'say', says(n, b)), el('span', 'wait', 'Up for ' + span(n.waits) + (n.runs ? ` · went in ${n.runs === 1 ? 'once' : n.runs + ' times'}` : '')));
    let h = 0; for (const c of n.name) h = (h * 31 + c.charCodeAt(0)) % 997;
    li.style.setProperty('--tilt', (h % 9 - 4) * .45 + 'deg'); li.style.setProperty('--pin', PIN[n.class] || '#999');
    return li;
  }));
  if (!b.notes.length) $('notes').append(el('li', 'none', 'Nobody is waiting here right now.'));
  $('more').hidden = b.notes.length <= FIRST; $('more').textContent = S.all ? 'Show fewer' : `Show all ${b.notes.length} notes`;
}
function tabs() {
  $('tabs').replaceChildren(...S.d.boards.map(b => {
    const t = el('button', '', cap(b.name), el('b', '', String(b.notes.length))); t.type = 'button'; t.setAttribute('aria-pressed', b.id === S.id);
    t.onclick = () => { S.id = b.id; S.all = false; draw(); }; return t;
  }));
}
function groups() {
  const part = (title, phase, line, most) => {
    const g = S.d.groups.filter(g => g.phase === phase); if (!g.length) return null;
    return el('div', '', el('h3', '', `${title} (${g.length})`), ...g.slice(0, most).map(g => el('div', 'grp', el('p', '', el('b', '', cap(g.for)), ' · ', line(g)), el('p', 'w', list(g.who.map(cap))))));
  };
  const ago = g => span(now() - g.at);
  const kids = [part('On their way to the door', 'meeting', g => `called by ${cap(g.caller)} ${ago(g)} ago`, 8), part('Inside right now', 'inside', g => `in for ${ago(g)}`, 14),
    part('Back out', 'done', g => el('span', g.clear ? 'ok' : '', g.clear ? `cleared, ${g.bosses} bosses in ${g.minutes} minutes` : `turned back after ${g.minutes} minutes, ${g.bosses === 1 ? '1 boss' : g.bosses + ' bosses'} down`), 10)].filter(Boolean);
  $('groups').replaceChildren(...(kids.length ? kids : [el('p', 'sub', 'No group is out at the moment.')]));
}
function talk() {
  $('talk').replaceChildren(...S.d.talk.slice(0, 16).map(([t, who, what]) => el('li', '', el('time', '', new Date(t * 1000).toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' })), el('b', '', cap(who)), ': ' + what)));
}
function age() { if (S.d) { const s = now() - S.d.generated; $('age').textContent = s < 100 ? 'Updated just now' : `Updated ${span(s)} ago`; } }
function draw() { tabs(); board(); groups(); talk(); age(); }
async function load() {
  try {
    const r = await fetch('../data/board.json', { cache: 'no-cache' }); if (!r.ok) throw 0;
    S.d = await r.json(); if (!S.d.boards.some(b => b.id === S.id)) S.id = [...S.d.boards].sort((a, b) => b.notes.length - a.notes.length)[0].id;
    draw();
  } catch { if (!S.d) $('age').textContent = 'The board cannot be read right now. It tries again in a minute.'; }
}
$('more').onclick = () => { S.all = !S.all; board(); };
load(); setInterval(load, 60000); setInterval(age, 20000);
