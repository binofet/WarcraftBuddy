#!/usr/bin/env python3
"""Renders local/stats/stats.json as one static HTML page: no scripts, no outside
files, inline styles only (the site's content policy allows nothing else).

  tools/stats_page.py            writes local/stats/index.html
"""
import html, json, os, time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))) + '/'
E = html.escape

CSS = """
:root{color-scheme:dark;--bg:#0b0d10;--fg:#f5f7fa;--mu:#a9b0ba;--ln:#242a31;--card:#11151a;--a:#5b9bd5;--h:#d2604f;--ok:#7fbf7f}
*{box-sizing:border-box}
body{margin:0;background:var(--bg);color:var(--fg);font:15px/1.5 ui-monospace,SFMono-Regular,Menlo,Consolas,monospace}
main{width:min(1040px,calc(100% - 32px));margin:0 auto;padding:48px 0 64px}
.eyebrow{color:var(--mu);font-size:.78rem;letter-spacing:.18em;text-transform:uppercase}
h1{font-size:clamp(2.2rem,7vw,4rem);line-height:.95;letter-spacing:-.05em;margin:12px 0 14px}
h2{font-size:1.05rem;margin:44px 0 12px;padding-top:18px;border-top:1px solid var(--ln)}
p{color:var(--mu);max-width:70ch;margin:8px 0}
.tiles{display:grid;grid-template-columns:repeat(auto-fit,minmax(150px,1fr));gap:10px;margin-top:24px}
.tile{background:var(--card);border:1px solid var(--ln);padding:14px 16px}
.tile b{display:block;font-size:1.7rem;letter-spacing:-.03em}
.tile span{color:var(--mu);font-size:.8rem}
.scroll{overflow-x:auto}
table{border-collapse:collapse;width:100%;font-size:.86rem}
th,td{text-align:left;padding:7px 10px;border-bottom:1px solid var(--ln);white-space:nowrap}
th{color:var(--mu);font-weight:400;font-size:.76rem;text-transform:uppercase;letter-spacing:.08em}
td.n,th.n{text-align:right}
.bar{display:flex;height:12px;min-width:140px;background:var(--ln)}
.bar i{display:block;height:100%}
.al{color:var(--a)}.ho{color:var(--h)}.mu{color:var(--mu)}.ok{color:var(--ok)}
.chips{display:flex;flex-wrap:wrap;gap:6px;margin:8px 0}
.chip{border:1px solid var(--ln);padding:2px 8px;font-size:.8rem;color:var(--mu)}
.chip b{color:var(--fg);font-weight:400}
svg{display:block;width:100%;height:60px}
footer{margin-top:48px;color:var(--mu);font-size:.8rem;border-top:1px solid var(--ln);padding-top:16px}
"""


def tile(value, label):
    return '<div class="tile"><b>%s</b><span>%s</span></div>' % (E(str(value)), E(label))


def spark(points, color):
    points = [p for p in points if p is not None]
    if len(points) < 2: return ''
    lo, hi = min(points), max(points)
    span = (hi - lo) or 1
    xy = ' '.join('%.1f,%.1f' % (i * 600 / (len(points) - 1), 54 - (p - lo) * 48 / span) for i, p in enumerate(points))
    return '<svg viewBox="0 0 600 60" preserveAspectRatio="none" role="img"><polyline fill="none" stroke="%s" stroke-width="1.5" points="%s"/></svg>' % (color, xy)


def render(s, history):
    t = s['totals']
    o = ['<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">',
         '<meta http-equiv="refresh" content="300"><title>WarcraftBuddy realm statistics</title><style>%s</style></head><body><main>' % CSS,
         '<div class="eyebrow">WarcraftBuddy &middot; live realm statistics</div>',
         '<h1>%d characters, no humans required</h1>' % t['characters_online'],
         '<p>Every character counted here is played by software: a small C++ client per character, with its decisions written in Lua '
         'and, for a few, a neural net. They quest, run dungeons and fight battlegrounds on a private World of Warcraft 3.3.5 realm, '
         'all from one desktop computer. This page is rebuilt every five minutes.</p>',
         '<div class="tiles">',
         tile(t['characters_online'], 'characters in the world'),
         tile('%.2f' % t['cpu_cores'], 'CPU cores for all of them'),
         tile('%.1f GB' % (t['memory_mb'] / 1024), 'memory for all of them'),
         tile('%s ms' % t['latency_median_ms'], 'median latency to the realm'),
         tile(t['battleground_matches'], 'battleground matches logged'),
         tile(t['dungeon_runs'], 'dungeon runs finished'),
         '</div>']
    if len(history) > 2:
        o += ['<h2>Last %d hours</h2>' % max(1, round(len(history) * 5 / 60)),
              '<p>Characters in the world (%d&ndash;%d)</p>' % (min(h['n'] for h in history), max(h['n'] for h in history)),
              spark([h['n'] for h in history], '#f5f7fa'),
              '<p>CPU cores used by every client together (%.2f&ndash;%.2f)</p>' % (min(h['cpu'] for h in history), max(h['cpu'] for h in history)),
              spark([h['cpu'] for h in history], '#7fbf7f'),
              '<p>Median latency, ms</p>', spark([h.get('lat') for h in history], '#a9b0ba')]

    o += ['<h2>Battlegrounds</h2><p>Fixed teams that play the same battleground again and again, so a change to their tactics can be measured. '
          'Wins are counted from the logs since each group last started.</p><div class="scroll"><table><tr><th>Group</th><th class="n">Players</th>'
          '<th class="n">Levels</th><th class="n">Matches</th><th class="n al">Alliance</th><th>Wins</th><th class="n ho">Horde</th><th>Latest</th></tr>']
    for e in s['groups']:
        b = e.get('battleground')
        if not b: continue
        m = max(1, b['alliance_wins'] + b['horde_wins'])
        latest = ' '.join('<span class="%s">%s</span>' % ('al' if r['won'] == 'alliance' else 'ho', 'A' if r['won'] == 'alliance' else 'H') for r in b['recent'])
        o.append('<tr><td>%s</td><td class="n">%d</td><td class="n">%s&ndash;%s</td><td class="n">%d</td><td class="n al">%d</td>'
                 '<td><div class="bar"><i style="width:%.1f%%;background:var(--a)"></i><i style="width:%.1f%%;background:var(--h)"></i></div></td>'
                 '<td class="n ho">%d</td><td>%s</td></tr>' % (E(e['title']), e['online'], e['level_min'], e['level_max'], b['matches'], b['alliance_wins'],
                                                              100 * b['alliance_wins'] / m, 100 * b['horde_wins'] / m, b['horde_wins'], latest))
    o.append('</table></div>')

    o.append('<h2>Dungeons</h2><p>Five-character parties that clear an instance, walk out, reset it and go again. '
             '&ldquo;Between pulls&rdquo; is the average wait from the end of one fight to the start of the next; '
             '&ldquo;dry&rdquo; is time a caster spent with nothing to drink.</p>')
    for e in s['groups']:
        d = e.get('dungeon')
        if not d: continue
        now = ', '.join(b['boss'] for b in d['current_bosses']) or 'none yet'
        o.append('<p><span class="ok">%s</span> &middot; levels %s&ndash;%s &middot; %d runs finished &middot; this run so far: %s</p>'
                 % (E(e['title']), e['level_min'], e['level_max'], d['runs_total'], E(now)))
        if d['runs']:
            o.append('<div class="scroll"><table><tr><th>Ended</th><th>Instance</th><th class="n">Minutes</th><th class="n">Pulls</th><th class="n">Kills</th>'
                     '<th class="n">Bosses</th><th class="n">Deaths</th><th class="n">Wipes</th><th class="n">Between pulls</th><th class="n">Mana wait</th><th class="n">Dry</th></tr>')
            for r in reversed(d['runs']):
                opt = lambda v: '&ndash;' if v is None else '%s min' % v
                o.append('<tr><td>%s</td><td>%s</td><td class="n">%d</td><td class="n">%d</td><td class="n">%d</td><td class="n">%d</td><td class="n">%d</td>'
                         '<td class="n">%d</td><td class="n">%.0f s</td><td class="n">%s</td><td class="n">%s</td></tr>'
                         % (r['at'][:5], E(r['instance']), r['minutes'], r['pulls'], r['kills'], r['bosses'], r['deaths'], r['wipes'],
                            r['between_pulls_s'], opt(r['mana_wait_min']), opt(r['dry_min'])))
            o.append('</table></div>')

    o.append('<h2>The world</h2><p>Characters living outside instances. The questers started at level 1 with nothing and earn everything themselves.</p>')
    for e in s['groups']:
        if e['kind'] != 'world': continue
        o.append('<p><span class="ok">%s</span> &middot; %d online &middot; levels %s&ndash;%s</p>' % (E(e['title']), e['online'], e['level_min'], e['level_max']))
        if e.get('characters'):
            o.append('<div class="chips">' + ''.join('<span class="chip"><b>%s</b> %s %d</span>' % (E(c['name']), E(c['class']), c['level']) for c in e['characters']) + '</div>')

    classes = {}
    for e in s['groups']:
        for k, v in e['classes'].items(): classes[k] = classes.get(k, 0) + v
    o.append('<h2>Who they are</h2><div class="chips">' + ''.join('<span class="chip"><b>%d</b> %s</span>' % (v, E(k)) for k, v in sorted(classes.items(), key=lambda x: -x[1])) + '</div>')
    o.append('<footer>Generated %s %s. Times are the realm computer&rsquo;s local time. Counts come from the clients&rsquo; own logs.</footer></main></body></html>'
             % (E(s['generated']), E(time.strftime('%Z'))))
    return '\n'.join(o)


if __name__ == '__main__':
    s = json.load(open(ROOT + 'local/stats/stats.json'))
    hp = ROOT + 'local/stats/history.jsonl'
    t = s['totals']
    with open(hp, 'a') as f:
        f.write(json.dumps({'at': s['generated'], 'n': t['characters_online'], 'cpu': t['cpu_cores'], 'lat': t['latency_median_ms']}) + '\n')
    history = [json.loads(l) for l in open(hp)][-288:]
    tmp = ROOT + 'local/stats/index.html.tmp'
    open(tmp, 'w').write(render(s, history)); os.replace(tmp, ROOT + 'local/stats/index.html')
