// Small SVG chart kit for the statistics page. No outside code. Every label goes in through textContent.
'use strict';
const NS = 'http://www.w3.org/2000/svg';
function h(tag, attrs, ...kids) {
  const e = document.createElement(tag);
  for (const k in (attrs || {})) { if (k === 'class') e.className = attrs[k]; else if (k.startsWith('on')) e.addEventListener(k.slice(2), attrs[k]); else e.setAttribute(k, attrs[k]); }
  for (const c of kids.flat()) if (c != null) e.append(c.nodeType ? c : document.createTextNode(String(c)));
  return e;
}
function s(tag, attrs) { const e = document.createElementNS(NS, tag); for (const k in (attrs || {})) e.setAttribute(k, attrs[k]); return e; }
function st(text, attrs) { const e = s('text', attrs); e.textContent = text; return e; }
const cssVar = n => getComputedStyle(document.body).getPropertyValue(n).trim();
const SERIES = ['--s1', '--s2', '--s3', '--s4', '--s5', '--s6', '--s7', '--s8'];
const col = i => 'var(' + SERIES[i % 8] + ')';

const Fmt = {
  tz: 0,
  n(v) { if (v == null || isNaN(v)) return '–'; const a = Math.abs(v); return a >= 1e6 ? (v / 1e6).toFixed(a >= 1e7 ? 0 : 1) + 'M' : a >= 1e4 ? Math.round(v / 1e3) + 'k' : a >= 100 || Number.isInteger(v) ? Math.round(v).toLocaleString('en') : v.toFixed(1); },
  full(v) { return v == null || isNaN(v) ? '–' : (Math.abs(v) >= 100 || Number.isInteger(v) ? Math.round(v).toLocaleString('en') : v.toFixed(2)); },
  d(ts) { return new Date((ts + Fmt.tz) * 1000); },
  p2(n) { return String(n).padStart(2, '0'); },
  hm(ts) { const d = Fmt.d(ts); return Fmt.p2(d.getUTCHours()) + ':' + Fmt.p2(d.getUTCMinutes()); },
  day(ts) { const d = Fmt.d(ts); return d.getUTCDate() + ' ' + ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'][d.getUTCMonth()]; },
  dt(ts) { return Fmt.day(ts) + ' ' + Fmt.hm(ts); },
  dur(sec) { if (sec == null) return '–'; sec = Math.round(sec); const hh = Math.floor(sec / 3600), m = Math.floor(sec % 3600 / 60), ss = sec % 60; return hh ? hh + ' h ' + Fmt.p2(m) + ' m' : m ? m + ' m ' + Fmt.p2(ss) + ' s' : ss + ' s'; },
  ago(sec) { return sec < 90 ? Math.round(sec) + ' s' : sec < 5400 ? Math.round(sec / 60) + ' min' : sec < 172800 ? (sec / 3600).toFixed(1) + ' h' : Math.round(sec / 86400) + ' days'; },
  gold(c) { if (c == null) return '–'; return c >= 10000 ? (c / 10000).toFixed(1) + ' g' : Math.round(c / 100) + ' s'; },
};

const Tip = {
  el: null,
  show(ev, title, rows) {
    const t = Tip.el || (Tip.el = document.getElementById('tip'));
    t.replaceChildren();
    if (title) t.append(h('div', { class: 't' }, title));
    for (const r of rows) {
      const key = h('span', {}); if (r.color) { const i = h('i', {}); i.style.background = r.color; key.append(i); } key.append(r.name);
      t.append(h('div', { class: 'r' }, key, h('b', {}, r.value)));
    }
    t.hidden = false;
    const w = t.offsetWidth, hh = t.offsetHeight; let x = ev.clientX + 14, y = ev.clientY + 14;
    if (x + w > innerWidth - 8) x = ev.clientX - w - 14; if (y + hh > innerHeight - 8) y = ev.clientY - hh - 14;
    t.style.left = Math.max(4, x) + 'px'; t.style.top = Math.max(4, y) + 'px';
  },
  hide() { if (Tip.el) Tip.el.hidden = true; },
};

function niceTicks(lo, hi, n) {
  if (hi <= lo) hi = lo + 1; const raw = (hi - lo) / n, p = Math.pow(10, Math.floor(Math.log10(raw))), f = raw / p;
  const step = (f > 5 ? 10 : f > 2 ? 5 : f > 1 ? 2 : 1) * p, out = [];
  for (let v = Math.ceil(lo / step) * step; v <= hi + 1e-9; v += step) out.push(+v.toFixed(10));
  return out;
}
function timeTicks(a, b, n) {
  const span = b - a, steps = [300, 600, 1800, 3600, 7200, 10800, 21600, 43200, 86400, 172800, 604800];
  const step = steps.find(x => span / x <= n) || steps[steps.length - 1], out = [];
  for (let t = Math.ceil((a + Fmt.tz) / step) * step - Fmt.tz; t <= b; t += step) out.push(t);
  return { step, ticks: out };
}
function legend(series, box) {
  const l = h('div', { class: 'legend' });
  for (const sr of series) { const i = h('i', box ? { class: 'box' } : {}); i.style.background = sr.color; l.append(h('span', {}, i, sr.name)); }
  return l;
}
function tableView(head, rows) {
  const t = h('table', {}, h('thead', {}, h('tr', {}, head.map((x, i) => h('th', i ? { class: 'n' } : {}, x)))), h('tbody', {}, rows.map(r => h('tr', {}, r.map((x, i) => h('td', i ? { class: 'n' } : {}, x))))));
  return h('details', { class: 'tv' }, h('summary', {}, 'Show as table'), h('div', { class: 'scroll' }, t));
}

// Lines or stacked areas over time. opts: series [{name, color, data [[t, v]]}], range [t0, t1], stack, share, fmt, height, onZoom, min0
function timeChart(el, opts) {
  const W = Math.max(280, el.clientWidth || 600), H = opts.height || 210, m = { l: 44, r: 12, t: 8, b: 22 };
  let series = opts.series.map(sr => ({ ...sr, data: sr.data.filter(p => Number.isFinite(p[1]) && (!opts.range || (p[0] >= opts.range[0] && p[0] <= opts.range[1]))) }));
  el.replaceChildren();
  if (series.length > 1 && opts.legend !== false) el.append(legend(series, !!opts.stack));
  const all = series.flatMap(sr => sr.data);
  if (!all.length) { el.append(h('p', { class: 'note' }, 'No data in this time range yet.')); return; }
  const lo = Math.min(...all.map(p => p[0])), hi = Math.max(...all.map(p => p[0]));
  // fit: a chart of single events starts at its first event, so the plot fills the card
  const t0 = opts.range && !opts.fit ? opts.range[0] : lo - (opts.fit ? Math.max(60, (hi - lo) * .01) : 0), t1 = opts.range ? opts.range[1] : hi;
  let stacked = null, ymax;
  if (opts.stack) {                                      // all series share one list of times
    const times = series[0].data.map(p => p[0]); stacked = [];
    const tot = times.map((_, i) => series.reduce((a, sr) => a + (sr.data[i] ? sr.data[i][1] : 0), 0));
    let base = times.map(() => 0);
    for (const sr of series) { const top = base.map((b, i) => b + (sr.data[i] ? sr.data[i][1] : 0) / (opts.share ? (tot[i] || 1) : 1)); stacked.push({ sr, base, top }); base = top; }
    ymax = opts.share ? 1 : Math.max(...base);
  } else ymax = Math.max(...all.map(p => p[1]));
  let ymin = opts.min0 === false ? Math.min(...all.map(p => p[1])) : 0;
  if (ymax === ymin) ymax = ymin + 1;
  let yt = niceTicks(ymin, ymax, 4); if (!opts.share) { const stp = yt.length > 1 ? yt[1] - yt[0] : 1; if (yt[yt.length - 1] < ymax) yt.push(+(yt[yt.length - 1] + stp).toFixed(10)); ymax = yt[yt.length - 1]; ymin = Math.min(ymin, yt[0]); }
  const X = t => m.l + (t - t0) / Math.max(1, t1 - t0) * (W - m.l - m.r), Y = v => H - m.b - (v - ymin) / (ymax - ymin) * (H - m.t - m.b);
  const fmt = opts.share ? (v => Math.round(v * 100) + '%') : (opts.fmt || Fmt.n);
  const svg = s('svg', { class: 'chart', viewBox: `0 0 ${W} ${H}`, height: H, role: 'img', 'aria-label': opts.label || 'chart' });
  for (const v of yt) { svg.append(s('line', { x1: m.l, x2: W - m.r, y1: Y(v), y2: Y(v), stroke: 'var(--grid)', 'stroke-width': 1 })); svg.append(st(fmt(v), { x: m.l - 6, y: Y(v) + 4, 'text-anchor': 'end' })); }
  const tt = timeTicks(t0, t1, Math.max(3, Math.floor(W / 90)));
  for (const t of tt.ticks) { const lab = tt.step >= 86400 ? Fmt.day(t) : (Fmt.hm(t) === '00:00' ? Fmt.day(t) : Fmt.hm(t)); svg.append(st(lab, { x: X(t), y: H - 6, 'text-anchor': 'middle' })); svg.append(s('line', { x1: X(t), x2: X(t), y1: H - m.b, y2: H - m.b + 4, stroke: 'var(--axis)' })); }
  svg.append(s('line', { x1: m.l, x2: W - m.r, y1: H - m.b, y2: H - m.b, stroke: 'var(--axis)' }));
  const gapOf = d => { const g = []; for (let i = 1; i < d.length; i++) g.push(d[i][0] - d[i - 1][0]); g.sort((a, b) => a - b); return (g[Math.floor(g.length / 2)] || 60) * 4; };
  if (stacked) {
    for (const { sr, base, top } of stacked) {
      const d = sr.data; if (!d.length) continue;
      let p = 'M' + d.map((q, i) => X(q[0]).toFixed(1) + ',' + Y(top[i]).toFixed(1)).join('L') + 'L' + d.map((q, i) => X(q[0]).toFixed(1) + ',' + Y(base[i]).toFixed(1)).reverse().join('L') + 'Z';
      svg.append(s('path', { d: p, fill: sr.color, stroke: 'var(--surface)', 'stroke-width': 1 }));
    }
  } else for (const sr of series) {
    const d = sr.data; if (!d.length) continue; const gap = gapOf(d); let p = '';
    d.forEach((q, i) => { p += (i === 0 || q[0] - d[i - 1][0] > gap ? 'M' : 'L') + X(q[0]).toFixed(1) + ',' + Y(q[1]).toFixed(1); });
    if (series.length === 1 && opts.area !== false && !opts.points) { svg.append(s('path', { d: p + `L${X(d[d.length - 1][0]).toFixed(1)},${Y(ymin)}L${X(d[0][0]).toFixed(1)},${Y(ymin)}Z`, fill: sr.color, opacity: .12 })); }
    if (!opts.points) svg.append(s('path', { d: p, fill: 'none', stroke: sr.color, 'stroke-width': 2, 'stroke-linejoin': 'round', 'stroke-linecap': 'round' }));
    if (d.length < 40 || opts.points) for (const q of d) svg.append(s('circle', { cx: X(q[0]), cy: Y(q[1]), r: 2.5, fill: sr.color }));
  }
  { const groups = [];                                    // marks closer than 14 px share one label, "3-5"
    (opts.marks || []).forEach((mk, i) => { if (mk.t < t0 || mk.t > t1) return; const x = X(mk.t), n = mk.n || i + 1, g = groups[groups.length - 1];
      svg.append(s('line', { x1: x, x2: x, y1: m.t + 10, y2: H - m.b, stroke: 'var(--ink2)', 'stroke-width': 1, 'stroke-dasharray': '3 3' }));
      if (g && x - g.x1 < 14) { g.x1 = x; g.b = n; } else groups.push({ x0: x, x1: x, a: n, b: n }); });
    for (const g of groups) svg.append(st(g.a === g.b ? String(g.a) : g.a + '-' + g.b, { x: Math.min(W - m.r - 8, (g.x0 + g.x1) / 2), y: m.t + 7, 'text-anchor': 'middle', class: 'mark' })); }
  const cross = s('line', { y1: m.t, y2: H - m.b, stroke: 'var(--axis)', 'stroke-width': 1, visibility: 'hidden' }), brush = s('rect', { y: m.t, height: H - m.t - m.b, fill: 'var(--s1)', opacity: .15, visibility: 'hidden' });
  const dots = series.map(sr => { const c = s('circle', { r: 4, fill: sr.color, stroke: 'var(--surface)', 'stroke-width': 2, visibility: 'hidden' }); return c; });
  svg.append(brush, cross, ...dots);
  const near = (d, t) => { let lo = 0, hi = d.length - 1; while (hi - lo > 1) { const mid = (lo + hi) >> 1; if (d[mid][0] < t) lo = mid; else hi = mid; } return d.length ? (Math.abs(d[lo][0] - t) < Math.abs(d[hi][0] - t) ? lo : hi) : -1; };
  let drag = null;
  const tAt = ev => { const r = svg.getBoundingClientRect(); const x = (ev.clientX - r.left) / r.width * W; return [t0 + (Math.min(W - m.r, Math.max(m.l, x)) - m.l) / (W - m.l - m.r) * (t1 - t0), x]; };
  svg.addEventListener('pointermove', ev => {
    const [t] = tAt(ev); const ref = series.find(sr => sr.data.length); const i0 = near(ref.data, t); const tx = ref.data[i0][0];
    cross.setAttribute('x1', X(tx)); cross.setAttribute('x2', X(tx)); cross.setAttribute('visibility', 'visible');
    const rows = [];
    series.forEach((sr, k) => { const i = near(sr.data, tx); if (i < 0) return; const q = sr.data[i]; let v = q[1];
      if (stacked) { dots[k].setAttribute('visibility', 'hidden'); if (opts.share) { const tot = series.reduce((a, z) => a + (z.data[i] ? z.data[i][1] : 0), 0); v = v / (tot || 1); } }
      else { dots[k].setAttribute('cx', X(q[0])); dots[k].setAttribute('cy', Y(q[1])); dots[k].setAttribute('visibility', 'visible'); }
      rows.push({ name: sr.name, color: sr.color, value: opts.share ? Math.round(v * 100) + '%' : (opts.tipFmt || opts.fmt || Fmt.full)(v) }); });
    if (stacked) rows.reverse();
    Tip.show(ev, Fmt.dt(tx), rows);
    if (drag) { const a = Math.min(drag[1], tAt(ev)[1]), b = Math.max(drag[1], tAt(ev)[1]); brush.setAttribute('x', a); brush.setAttribute('width', b - a); brush.setAttribute('visibility', 'visible'); }
  });
  svg.addEventListener('pointerleave', () => { Tip.hide(); cross.setAttribute('visibility', 'hidden'); dots.forEach(d => d.setAttribute('visibility', 'hidden')); drag = null; brush.setAttribute('visibility', 'hidden'); });
  if (opts.onZoom) {
    svg.addEventListener('pointerdown', ev => { if (ev.pointerType === 'touch') return; drag = tAt(ev); });
    svg.addEventListener('pointerup', ev => { if (!drag) return; const a = drag[0], b = tAt(ev)[0]; drag = null; brush.setAttribute('visibility', 'hidden'); if (Math.abs(b - a) > (t1 - t0) * 0.02) opts.onZoom([Math.min(a, b), Math.max(a, b)]); });
    svg.addEventListener('dblclick', () => opts.onZoom(null));
  }
  el.append(svg);
  if (opts.table !== false) {
    const ref = series.reduce((a, b) => (b.data.length > a.data.length ? b : a)), stepN = Math.max(1, Math.ceil(ref.data.length / 60));
    const rows = []; for (let i = ref.data.length - 1; i >= 0; i -= stepN) { const t = ref.data[i][0]; rows.push([Fmt.dt(t)].concat(series.map(sr => { const j = near(sr.data, t); return j < 0 ? '–' : Fmt.full(sr.data[j][1]); }))); }
    el.append(tableView(['Time'].concat(series.map(sr => sr.name)), rows));
  }
}

// Bars. opts: items [{label, value, color?, sub?}], horizontal, fmt, height, max
function barChart(el, opts) {
  const items = opts.items, W = Math.max(260, el.clientWidth || 500), fmt = opts.fmt || Fmt.n; el.replaceChildren();
  if (!items.length) { el.append(h('p', { class: 'note' }, 'Nothing yet.')); return; }
  const vmax = opts.max || Math.max(...items.map(i => i.value), 1e-9);
  let svg;
  if (opts.horizontal) {
    const cap = opts.wide ? 46 : 24, row = 22, lw = Math.min(opts.wide ? Math.min(330, W * .45) : 170, Math.max(...items.map(i => i.label.length)) * 6.6 + 12), H = items.length * row + 4;
    svg = s('svg', { class: 'chart', viewBox: `0 0 ${W} ${H}`, height: H, role: 'img', 'aria-label': opts.label || 'bar chart' });
    items.forEach((it, i) => {
      const y = i * row + 3, w = Math.max(1, it.value / vmax * (W - lw - 56));
      svg.append(st(it.label.length > cap ? it.label.slice(0, cap - 1) + '…' : it.label, { x: lw - 8, y: y + 12, 'text-anchor': 'end', class: 'lbl' }));
      const r = s('rect', { x: lw, y: y, width: w, height: row - 6, rx: 3, fill: it.color || 'var(--s1)' });
      const hit = s('rect', { x: 0, y: y - 2, width: W, height: row, fill: 'transparent' });
      hit.addEventListener('pointermove', ev => { r.setAttribute('opacity', .75); Tip.show(ev, it.label, [{ name: opts.unit || 'value', value: (opts.tipFmt || Fmt.full)(it.value) }].concat(it.sub ? [{ name: it.sub[0], value: it.sub[1] }] : [])); });
      hit.addEventListener('pointerleave', () => { r.setAttribute('opacity', 1); Tip.hide(); });
      svg.append(r, st(fmt(it.value), { x: lw + w + 6, y: y + 12 }), hit);
    });
  } else {
    const H = opts.height || 180, m = { l: 40, r: 8, t: 8, b: 22 }, bw = (W - m.l - m.r) / items.length, yt = niceTicks(0, vmax, 4), top = Math.max(vmax, yt[yt.length - 1]);
    const Y = v => H - m.b - v / top * (H - m.t - m.b);
    svg = s('svg', { class: 'chart', viewBox: `0 0 ${W} ${H}`, height: H, role: 'img', 'aria-label': opts.label || 'bar chart' });
    for (const v of yt) { svg.append(s('line', { x1: m.l, x2: W - m.r, y1: Y(v), y2: Y(v), stroke: 'var(--grid)' })); svg.append(st(fmt(v), { x: m.l - 6, y: Y(v) + 4, 'text-anchor': 'end' })); }
    const every = Math.ceil(items.length / Math.max(4, Math.floor((W - m.l) / 46)));
    items.forEach((it, i) => {
      const x = m.l + i * bw, gap = bw > 6 ? 2 : (bw > 3 ? 1 : 0), y = Y(it.value);
      const r = s('rect', { x: x + gap / 2, y: y, width: Math.max(1, bw - gap), height: Math.max(0, H - m.b - y), rx: Math.min(3, bw / 3), fill: it.color || 'var(--s1)' });
      const hit = s('rect', { x: x, y: m.t, width: bw, height: H - m.t - m.b, fill: 'transparent' });
      hit.addEventListener('pointermove', ev => { r.setAttribute('opacity', .7); Tip.show(ev, (opts.labelPrefix || '') + it.label, [{ name: opts.unit || 'value', value: (opts.tipFmt || Fmt.full)(it.value) }]); });
      hit.addEventListener('pointerleave', () => { r.setAttribute('opacity', 1); Tip.hide(); });
      svg.append(r, hit); if (i % every === 0) svg.append(st(it.label, { x: x + bw / 2, y: H - 6, 'text-anchor': 'middle' }));
    });
    svg.append(s('line', { x1: m.l, x2: W - m.r, y1: H - m.b, y2: H - m.b, stroke: 'var(--axis)' }));
  }
  el.append(svg);
  if (opts.table !== false) el.append(tableView([opts.category || 'Item', opts.unit || 'Value'], items.map(i => [i.label, Fmt.full(i.value)])));
}

// A value with its range per row, around zero. opts: rows [{label, value, low, high, note}], unit
function rangeChart(el, opts) {
  const rows = opts.rows.filter(r => r.value != null), W = Math.max(260, el.clientWidth || 500), row = 34, m = { l: Math.min(230, W * .38), r: 46, t: 6, b: 24 }, H = rows.length * row + m.t + m.b; el.replaceChildren();
  if (!rows.length) { el.append(h('p', { class: 'note' }, 'No window has produced a number yet.')); return; }
  const lo = Math.min(0, ...rows.map(r => r.low == null ? r.value : r.low)), hi = Math.max(0, ...rows.map(r => r.high == null ? r.value : r.high)), tk = niceTicks(lo, hi, 5), a = Math.min(lo, tk[0]), b = Math.max(hi, tk[tk.length - 1]);
  const X = v => m.l + (v - a) / (b - a) * (W - m.l - m.r), svg = s('svg', { class: 'chart', viewBox: `0 0 ${W} ${H}`, height: H, role: 'img', 'aria-label': opts.label || 'ranges' });
  for (const v of tk) { svg.append(s('line', { x1: X(v), x2: X(v), y1: m.t, y2: H - m.b, stroke: v === 0 ? 'var(--axis)' : 'var(--grid)' })); svg.append(st((v > 0 ? '+' : '') + v + '%', { x: X(v), y: H - 7, 'text-anchor': 'middle' })); }
  rows.forEach((r, i) => { const y = m.t + i * row + row / 2;
    svg.append(st(r.label.length > 34 ? r.label.slice(0, 33) + '…' : r.label, { x: m.l - 10, y: y + 4, 'text-anchor': 'end', class: 'lbl' }));
    if (r.low != null) svg.append(s('line', { x1: X(r.low), x2: X(r.high), y1: y, y2: y, stroke: 'var(--s1)', 'stroke-width': 2, 'stroke-linecap': 'round' }));
    svg.append(s('circle', { cx: X(r.value), cy: y, r: 5, fill: 'var(--s1)', stroke: 'var(--surface)', 'stroke-width': 2 }), st((r.value > 0 ? '+' : '') + r.value + '%', { x: X(r.high == null ? r.value : r.high) + 8, y: y + 4 }));
    const hit = s('rect', { x: 0, y: y - row / 2, width: W, height: row, fill: 'transparent' });
    hit.addEventListener('pointermove', ev => Tip.show(ev, r.label, [{ name: 'Advised against Lua', value: (r.value > 0 ? '+' : '') + r.value + '%' }].concat(r.low != null ? [{ name: 'Range', value: r.low + '% to ' + (r.high > 0 ? '+' : '') + r.high + '%' }] : []).concat(r.note ? [{ name: 'Verdict', value: r.note }] : [])));
    hit.addEventListener('pointerleave', () => Tip.hide()); svg.append(hit); });
  el.append(svg, tableView(['Window', 'Value', 'Low', 'High'], rows.map(r => [r.label, r.value + '%', r.low == null ? '–' : r.low + '%', r.high == null ? '–' : r.high + '%'])));
}

// Events on rows over time. opts: rows [{label, color, points [{t, name, detail}]}]
function stripChart(el, opts) {
  const W = Math.max(280, el.clientWidth || 600), rowH = 34, lw = Math.min(150, W * 0.3), H = opts.rows.length * rowH + 26; el.replaceChildren();
  const all = opts.rows.flatMap(r => r.points); if (!all.length) { el.append(h('p', { class: 'note' }, 'Nothing yet.')); return; }
  let t0 = Math.min(...all.map(p => p.t)), t1 = Math.max(...all.map(p => p.t)); const pad = Math.max(600, (t1 - t0) * 0.03); t0 -= pad; t1 += pad;
  const X = t => lw + (t - t0) / (t1 - t0) * (W - lw - 14);
  const svg = s('svg', { class: 'chart', viewBox: `0 0 ${W} ${H}`, height: H, role: 'img', 'aria-label': opts.label || 'timeline' });
  const tt = timeTicks(t0, t1, Math.max(3, Math.floor((W - lw) / 90)));
  for (const t of tt.ticks) { svg.append(s('line', { x1: X(t), x2: X(t), y1: 0, y2: H - 20, stroke: 'var(--grid)' })); svg.append(st(Fmt.hm(t) === '00:00' || tt.step >= 86400 ? Fmt.day(t) : Fmt.hm(t), { x: X(t), y: H - 6, 'text-anchor': 'middle' })); }
  opts.rows.forEach((r, i) => {
    const y = i * rowH + rowH / 2; svg.append(st(r.label, { x: lw - 10, y: y + 4, 'text-anchor': 'end', class: 'lbl' })); svg.append(s('line', { x1: lw, x2: W - 14, y1: y, y2: y, stroke: 'var(--axis)' }));
    for (const p of r.points) {
      const c = s('circle', { cx: X(p.t), cy: y, r: 5, fill: r.color, stroke: 'var(--surface)', 'stroke-width': 2 }), hit = s('circle', { cx: X(p.t), cy: y, r: 13, fill: 'transparent' });
      hit.addEventListener('pointermove', ev => { c.setAttribute('r', 7); Tip.show(ev, Fmt.dt(p.t), [{ name: p.name, value: p.detail || '' }]); });
      hit.addEventListener('pointerleave', () => { c.setAttribute('r', 5); Tip.hide(); });
      svg.append(c, hit);
    }
  });
  el.append(svg);
}

// A sortable table. cols [{k, t, n (numeric), f (format)}], rows [obj], opts {onPick, limit}
function dataTable(el, cols, rows, opts) {
  opts = opts || {}; let sortK = opts.sort || null, dir = opts.dir || -1, sel = null, all = false; const first = opts.first || 15;
  const draw = () => {
    let r = rows.slice(); if (sortK) r.sort((a, b) => { const x = a[sortK], y = b[sortK]; return (x == null ? 1 : y == null ? -1 : x < y ? -1 : x > y ? 1 : 0) * dir; });
    const total = r.length; if (!all) r = r.slice(0, first);
    const body = h('tbody', {}, r.map(row => { const tr = h('tr', opts.onPick ? { class: 'pick' + (row === sel ? ' sel' : '') } : {}, cols.map(c => { const v = c.f ? c.f(row[c.k], row) : row[c.k]; return h('td', c.n ? { class: 'n' } : c.w ? { class: 'w' } : {}, v == null ? '–' : v); })); if (opts.onPick) tr.addEventListener('click', () => { sel = row; draw(); opts.onPick(row); }); return tr; }));
    const head = h('thead', {}, h('tr', {}, cols.map(c => h('th', { class: c.n ? 'n' : '', title: 'Sort', onclick: () => { if (sortK === c.k) dir = -dir; else { sortK = c.k; dir = c.n ? -1 : 1; } draw(); } }, c.t + (sortK === c.k ? (dir < 0 ? ' ↓' : ' ↑') : '')))));
    el.replaceChildren(h('div', { class: 'scroll' }, h('table', {}, head, body)));
    if (total > first) el.append(h('button', { class: 'chip more', type: 'button', onclick: () => { all = !all; draw(); } }, all ? 'Show the first ' + first : 'Show all ' + total));
  };
  draw();
}

// Both old-world continents as dots. pts [[map, x, y, level, side, name, class]]; opts {mode: 'level'|'side', towns, hover, one, alpha, r}
// Town positions are those of each town's innkeeper in the public world data; the four starting camps have none and are placed by hand.
const TOWNS = [[0, -8868, 674, 'Stormwind'], [0, -4841, -857, 'Ironforge'], [0, 1635, 223, 'Undercity'], [1, 1634, -4439, 'Orgrimmar'], [1, -1300, 38, 'Thunder Bluff'], [1, 10128, 2225, 'Darnassus'], [0, -14458, 495, 'Booty Bay'], [1, -7159, -3842, 'Gadgetzan'], [1, 6695, -4673, 'Everlook'], [0, 2301, -5345, "Light's Hope"], [1, -407, -2645, 'Crossroads'], [0, -857, -571, 'Southshore'], [0, -9463, 16, 'Goldshire'], [0, -3828, -832, 'Menethil'], [1, 6407, 515, 'Auberdine'], [1, -3166, -2912, 'Theramore'], [0, -10653, 1167, 'Sentinel Hill'], [0, -9224, -2157, 'Lakeshire'], [0, -10516, -1161, 'Darkshire'], [0, -6, -942, 'Tarren Mill'], [0, 2270, 245, 'Brill'], [0, -5602, -531, 'Kharanos'], [0, -6240, 330, 'Coldridge'], [0, -5378, -2974, 'Thelsamar'], [1, -1050, -3665, 'Ratchet'], [1, 2781, -433, 'Astranaar'], [1, 340, -4686, 'Razor Hill'], [1, -2900, -250, 'Camp Narache'], [1, -600, -4250, 'Valley of Trials'], [1, 10330, 830, 'Shadowglen'], [1, -2376, -1996, 'Camp Taurajo']];
function dotMap(canvas, pts, opts) {
  opts = opts || {}; const dpr = window.devicePixelRatio || 1, W = canvas.clientWidth || 600, narrow = W < 640, H = Math.round(narrow ? W * 3.1 : Math.min(W * 0.66, 820));
  canvas.width = W * dpr; canvas.height = H * dpr; canvas.style.height = H + 'px'; const g = canvas.getContext('2d'); g.setTransform(dpr, 0, 0, dpr, 0, 0); g.clearRect(0, 0, W, H);
  // world x runs north, world y runs west. Wide: Kalimdor left, Eastern Kingdoms right. Narrow: one above the other.
  const pw = narrow ? W : W / 2, ph = narrow ? H / 2 : H;
  const box = { 1: { x0: -11200, x1: 11700, y0: -8600, y1: 3900, ox: 0, oy: 0, name: 'KALIMDOR' }, 0: { x0: -14900, x1: 4600, y0: -5900, y1: 4000, ox: narrow ? 0 : pw, oy: narrow ? ph : 0, name: 'EASTERN KINGDOMS' } };
  for (const k in box) { const b = box[k]; b.sc = Math.min((pw - 24) / (b.y1 - b.y0), (ph - 40) / (b.x1 - b.x0)); b.px = b.ox + 12 + ((pw - 24) - (b.y1 - b.y0) * b.sc) / 2; b.py = b.oy + 28; }
  const P = (mp, x, y) => { const b = box[mp]; return b ? [b.px + (b.y1 - y) * b.sc, b.py + (b.x1 - x) * b.sc] : null; };
  const ink2 = cssVar('--ink2'), ink = cssVar('--ink'), mono = cssVar('--mono'), sans = cssVar('--sans');
  g.fillStyle = ink2; g.font = '600 11px ' + mono; for (const k in box) g.fillText(box[k].name, box[k].ox + 12, box[k].oy + 16);
  const lvCols = [cssVar('--q1'), cssVar('--q2'), cssVar('--q3')], sideCols = [cssVar('--s1'), cssVar('--s8')], rad = opts.r || (narrow ? 2.2 : 2.8), placed = [];
  g.globalAlpha = opts.alpha || .78;
  for (const p of pts) { const q = P(p[0], p[1], p[2]); if (!q) continue; g.fillStyle = opts.one || (opts.mode === 'side' ? sideCols[p[4] || 0] : lvCols[p[3] < 20 ? 0 : p[3] < 50 ? 1 : 2]); g.beginPath(); g.arc(q[0], q[1], rad, 0, 6.3); g.fill(); placed.push([q[0], q[1], p]); }
  g.globalAlpha = 1;
  if (opts.towns) { g.font = '11px ' + sans; g.textBaseline = 'middle';
    const taken = [];
    for (const t of TOWNS) { const q = P(t[0], t[1], t[2]); if (!q) continue;
      const w = g.measureText(t[3]).width, left = q[0] + 8 + w > (box[t[0]].ox + pw - 4), bx = [left ? q[0] - 11 - w : q[0] - 5, q[1] - 9, w + 18, 18];
      if (taken.some(o => bx[0] < o[0] + o[2] && o[0] < bx[0] + bx[2] && bx[1] < o[1] + o[3] && o[1] < bx[1] + bx[3])) continue;
      taken.push(bx); g.strokeStyle = ink2; g.lineWidth = 1; g.beginPath(); g.arc(q[0], q[1], 3.5, 0, 6.3); g.stroke(); g.fillStyle = cssVar('--surface'); g.globalAlpha = .7; g.fillRect(left ? q[0] - 9 - w : q[0] + 6, q[1] - 7, w + 4, 14); g.globalAlpha = 1; g.fillStyle = ink; g.fillText(t[3], left ? q[0] - 7 - w : q[0] + 8, q[1]); } }
  const other = pts.filter(p => !box[p[0]]).length;
  if (other && opts.towns) { g.fillStyle = ink2; g.font = '11px ' + sans; g.fillText(other + ' more are on the starting isles of the blood elves and draenei, off this map.', 12, H - 10); }
  if (opts.hover) {
    canvas._pl = placed;
    if (!canvas._h) { canvas._h = true;
      canvas.addEventListener('pointermove', ev => { const r = canvas.getBoundingClientRect(), x = ev.clientX - r.left, y = ev.clientY - r.top; let best = null, bd = 18 * 18, n = 0;
        for (const q of canvas._pl) { const d = (q[0] - x) * (q[0] - x) + (q[1] - y) * (q[1] - y); if (d < 64) n++; if (d < bd) { bd = d; best = q; } }
        if (!best) { Tip.hide(); return; } const p = best[2];
        Tip.show(ev, n > 1 ? n + ' characters here; nearest:' : '', [{ name: p[5] || 'A character', value: 'level ' + p[3] }, { name: p[6] || '', value: p[4] ? 'Horde' : 'Alliance', color: p[4] ? 'var(--s8)' : 'var(--s1)' }]); });
      canvas.addEventListener('pointerleave', () => Tip.hide()); }
  }
}
