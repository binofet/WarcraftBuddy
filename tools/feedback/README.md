# Offline Party Line feedback

From this directory with Python 3 and Lua 5.4, use fresh private output paths.

    python3 -B -m unittest -v
    python3 -B -c 'from test_feedback import *; print(json.dumps(fixture()))' > sample.json
    python3 -B feedback.py sample.json new-output
    lua5.4 review.lua new-output/lua.tsv

The input is an already deidentified projection, never a game log. Only use
approved opportunity inventories collected independently of presentation.
Freeze held_out match IDs before inspecting outcomes. Include every control
and failure even if no angle exists. Do not sample highlights. One batch
must use one provenance class, fixture or native-v7. See fixture() for the
exact schema. Use opaque tokens, no names or account identifiers.

* Assign match and moment once upstream across all angles. Map, source
  time_ms, clock and source generation must agree exactly across copies.
  Missing time and clock use null. Missing angle is unknown. Available
  is true, false or null. Only angles.jsonl carries camera data. Keep
  director scores, popularity, edits and audience information outside.
* Provide a stable match-local actor token, nonwrapping observation tick
  and action ordinal across all batches in that tick. Preserve intentional
  repeats. Conflicting identities fail the batch. Do not renumber after a
  source reset. Reject unresolvable resets upstream. Use distinct policy
  or model versions per revision. No predictions are computed here.
* hp_pct is witnessed pre-action ally health for healing or carrier health
  for flag opportunities. Use null if missing. Supply success or failure
  only for an independently attributable later effect at effect_tick
  (observed heal landed or definitively failed, flag defended or lost,
  escort delivered or lost). Unknown, competing attribution, launch alone,
  missing follow-up and ambiguous native tags require null. A press stage
  is not an observed heal. cost_us and override are nullable audit fields.
  This projection cannot verify upstream attribution, button order,
  source completeness or independence of match aliases.
* audit.jsonl retains provenance and decisions. Inspect Lua review buckets
  by version and context. For action outcome datasets use only x as input,
  skip null y for supervision and keep test entirely separate. IDs are
  audit keys. Identical feature values can recur in independent matches.
  Never train on these fixtures. No policy or model is loaded.
* review.jsonl compares exact map, role, opportunity, health and action
  within held-out matches. Flag only replicated all-failure vs all-success
  with equal counts per match in the same matches. A single match cannot
  show replication. This is a descriptive prompt for human investigation,
  with no causal claim, promotion, retirement or automatic action.

Use warsong() instead of fixture() for the shared return example. WSG
maps to 489, fixture_capture is the synthetic capture clock. The opportunity
means a dropped friendly flag was observed within reach. Health is unused
for return. Only a separately witnessed attributable return or definitive
failure resolves the label. No visual combat change qualifies. A and B are
angle aliases at the event stamp. Export a new availability snapshot on
withdrawal. Neither consumer needs an eligible angle.
