#!/usr/bin/env python3
"""The director's log as people read it: when, how long, what, where, why; and how the airtime was spent.

  stream_director_list.py <log.jsonl> [--short]"""
import collections, json, sys

L = [json.loads(l) for l in open(sys.argv[1])]
for a, b in zip(L, L[1:] + [None]):
    a["for"] = b["lasted"] if b else 0
if "--short" not in sys.argv:
    for x in L:
        where = list(dict.fromkeys(x["where"]))
        print("%s  %3.0f s  %-5s  %s\n%22s %s [%s; %s]" % (x["clock"], x["for"], x["layout"], " | ".join(
            s + (" (%s)" % x["roles"][n] if n in x["roles"] else "") for n, s in zip(x["names"], x["says"])), "", ", ".join(where), x["why"], x["before"]))
if L:
    total = sum(x["for"] for x in L) or 1
    for key in ("layout", "kind", "share", "before"):
        t, n = collections.Counter(), collections.Counter()
        for x in L:
            k = x[key].split(" ", 1)[1] if key == "before" and x[key][0].isupper() else x[key]
            t[k] += x["for"]
            n[k] += 1
        print(key + ":", "; ".join("%s %d%% (%d, %.0f s each)" % (k, 100 * s / total, n[k], s / n[k]) for k, s in t.most_common()))
    print("%d choices in %.0f minutes, %d faces, %d of them loaded beforehand" % (len(L), total / 60, len({n for x in L for n in x["names"]}), sum(x["loaded"] for x in L)))
