#!/bin/bash
# run.sh [brains folder]: runs every class file through random fights, offline.
# Exit 0 when nothing raised an error. Seconds to run, no game server.
here=$(cd "$(dirname "$0")" && pwd); root=$here/../..
B=$(cd "${1:-$root/examples/brains}" && pwd) || exit 2
t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
lua=$root/third_party/lua/src
cc -O1 -I "$lua" "$here/runner.c" $(ls "$lua"/*.c | grep -v -e '/lua\.c$' -e '/luac\.c$') -o "$t/runner" -lm || exit 2
# A kit for each class: every capitalised name its file mentions, so new spells are covered by themselves.
python3 - "$B" "$here/random.lua" > "$t/random.lua" <<'P'
import re,sys
B,src=sys.argv[1:]; ids={'warrior':1,'paladin':2,'hunter':3,'rogue':4,'priest':5,'shaman':7,'mage':8,'warlock':9,'druid':11}
import os
kits=[]
for f in sorted(os.listdir(B+'/classes')):
    c=ids.get(f[:-4]); 
    if not c: print('no class id for',f,file=sys.stderr); continue
    names=[n for n in dict.fromkeys(re.findall(r'"([A-Z][A-Za-z\':\- ]{2,40})"',re.sub(r'--.*','',open(B+'/classes/'+f).read())))]
    kits.append('[%d]={%s}'%(c,','.join('"%s"'%n for n in names)))
s=open(src).read(); i=s.index('local KITS = {'); j=s.index('local AURAS',i)
print(s[:i]+'local KITS = {'+',\n'.join(kits)+'}\n'+s[j:])
P
bad=0
# Names no file assigns and the sandbox does not give: a local used above its declaration, a typo.
cc -O1 -I "$lua" "$here/globals.c" $(ls "$lua"/*.c | grep -v -e '/lua\.c$' -e '/luac\.c$') -o "$t/globals" -lm 2>/dev/null || exit 2
if "$t/globals" $(find "$B" -name '*.lua') > "$t/out" 2>&1; then echo "ok    no undeclared names"
else echo "FAIL  undeclared names"; head -12 "$t/out"; bad=1; fi
# No file has two functions of one name: the second hides the first from all who call it further down. A second `settle` in
# world/quest.lua left some 2,000 finished quests unnoted (28 Dec).
if python3 "$here/one_name.py" "$B" > "$t/names.out" 2>&1; then echo "ok    no two functions of one name in a file"
else echo "FAIL  no two functions of one name in a file"; head -12 "$t/names.out"; bad=1; fi
# dungeon/party.lua keeps room under Lua's 200 local names: a copy with ten more must still compile.
mkdir "$t/room" && cp -r "$B/." "$t/room/" && python3 - "$t/room/dungeon/party.lua" <<'P'
import sys
s=open(sys.argv[1]).read(); i=s.index('\nfunction decide(obs)')
open(sys.argv[1],'w').write(s[:i]+'\n'+''.join('local room_%d = 0\n'%k for k in range(10))+s[i:])
P
if "$t/runner" "$here/locals_room.lua" "$t/room" > "$t/room.out" 2>&1; then echo "ok    party.lua has room for ten more local names"
else echo "FAIL  party.lua has room for ten more local names"; head -3 "$t/room.out"; bad=1; fi
# Every file these policies can ask for is where the client looks for it.
for policy in raid/raid dungeon/party dungeon/lockpick; do
  if python3 "$here/includes.py" "$B" $policy > "$t/includes.out" 2>&1; then echo "ok    $policy.lua finds every file it asks for"
  else echo "FAIL  $policy.lua finds every file it asks for"; head -12 "$t/includes.out"; bad=1; fi
done
# Eight at a time, reported in the order written; a check's own output and exit code are kept apart.
n=0
check() {   # check <name> <script>
  while [ "$(jobs -rp | wc -l)" -ge "${CHECK_JOBS:-8}" ]; do wait -n; done
  n=$((n+1)); printf '%s' "$1" > "$t/c$n.name"
  ( timeout 120 "$t/runner" "$2" "$B" > "$t/c$n.out" 2>&1; echo $? > "$t/c$n.rc" ) &
}
report() {
  wait
  local i
  for i in $(seq 1 $n); do
    if [ "$(cat "$t/c$i.rc" 2>/dev/null)" = 0 ]; then echo "ok    $(cat "$t/c$i.name")"
    else echo "FAIL  $(cat "$t/c$i.name")"; grep -E 'ERROR|WRONG|failed|\.lua:' "$t/c$i.out" | head -8; bad=1; fi
  done
}
check "random fights, all classes" "$t/random.lua"
check "random fights, low levels" "$here/random_low.lua"
check "druid forms and Ghost Wolf" "$here/forms.lua"
check "warlock demons, shards, healthstone" "$here/lock.lua"
check "healers: hold still, shield, drink" "$here/heal.lua"
check "Sap, Freezing Trap, getting away" "$here/control.lua"
check "healing potions" "$here/potion.lua"
check "new spell ranks replace old ones" "$here/ranks.lua"
check "swinging again after the server stops it" "$here/swing.lua"
check "outnumbered at low level: hunter, rogue" "$here/outnumbered.lua"
check "a hunter with no pet tames one" "$here/tame.lua"
check "the hunter's level 10 quests, from any policy" "$here/tame_lesson.lua"
check "outside, a pet leaves alone what is far above us" "$here/pet_above.lua"
check "a pet is fed what its kind eats" "$here/pet_food.lua"
check "a hunter of ours taming a pet by the door is waited for, five minutes at most" "$here/tame_door.lua"
check "a hunter with no way to a pet does the level 10 quests while the leader waits, an hour and a half at most" "$here/hunter_lesson.lua"
check "trading first outside: a smith in reach before water and upkeep; with full bags, any vendor" "$here/trade_first.lua"
check "fresh: the run ends, the party disbands and forms again for a new copy" "$here/fresh.lua"
check "standstill: the leader on one spot, nothing waited for: said at 90 s, afresh at 3 min, PLACE US at 6" "$here/standstill.lua"
check "alterac: the general beyond the twenty-four shown is fought, idle guards are not" "$here/alterac_sight.lua"
check "advice waits while closing in" "$here/advice.lua"
check "the adviser's hook, as wb_selftest runs it" "$here/selftest_advice.lua"
check "dungeon party: arrows, shot and water on the way" "$here/dungeon.lua"
check "dungeon party: walks to a goal, and says when it stalls" "$here/dungeon_party.lua"
check "water by trade: asking the mage, her two stacks, nothing given back" "$here/water.lua"
check "locked doors: the rogue picks, the route goes on; a restart takes the run up" "$here/locks.lua"
check "a place that fills again: not pulled, the stops beyond it left" "$here/refill.lua"
check "the Lyceum gauntlet: torches from the Flame Keepers, braziers lit, the way on" "$here/lyceum.lua"
check "locked doors: no bare click without the key or the skill" "$here/doors_honest.lua"
check "mana waits are kept by who and to what bar" "$here/mana_wait.lua"
check "late joiners: on whom, from where, counted per run" "$here/latejoin.lua"
check "the mage's sheep stays a sheep: one sleeper, never the kill target" "$here/sheep.lua"
check "waiting for a pull, ranged and healer stand on the near side" "$here/near_side.lua"
check "a talk stop: hello, the door option, wait for the door" "$here/talk.lua"
check "a heal out of sight: four seconds of walking up to the tank" "$here/heal_sight.lua"
check "a target behind a wall: a few presses, a walk in, never twelve minutes of refusals" "$here/sight_stall.lua"
check "an effect gone from a target twice before its time: not pressed on it again" "$here/fell_off.lua"
check "melee and pets never follow an enemy more than 25 yards from the tank" "$here/melee_leash.lua"
check "a ghost who died inside keeps to a door that does not take it; each step back differs" "$here/ghost_door.lua"
check "a placement in the middle of a standing intent walks nobody back" "$here/placed.lua"
check "dead by a creature far above us: released to the spirit healer, no raiser waited for" "$here/dead_by.lua"
check "a spinning foe: everyone but the tank steps out, and the fight is not over while it spins" "$here/spin.lua"
check "members keep to where we fight: not after one 20 yards out; a ranged one finishes one nearly dead" "$here/member_anchor.lua"
check "the instance table: every entry whole, RFK and the Stockade added" "$here/instances_data.lua"
check "escort: the leader's invitation only, his fights, keeping up, standing by" "$here/escort.lua"
check "warsong: an escort behind a carrier on the move runs for where it will be" "$here/warsong.lua"
check "warsong: a thief behind a wall is walked to; in its base, in company" "$here/warsong_thief.lua"
check "warsong: a character waiting in the queue keeps its place" "$here/warsong_queue.lua"
check "stepping away: finish the step, then face it" "$here/step.lua"
check "out of mana: the wand; no Life Tap under blows" "$here/wand.lua"
check "shaman alone: heal first, swing, keep mana for heals" "$here/shaman.lua"
check "priest and druid alone: mana kept for heals" "$here/reserve.lua"
check "held: no press stunned, feared, dead; silenced, no mana spells" "$here/held.lua"
check "range and sight: no slow cast at a runner, a pause after no sight" "$here/reach.lua"
check "water for all groups: conjure, trade, buy for what is ahead" "$here/drink.lua"
check "a mage with full bags: conjured water over 300 thrown away, and no more" "$here/water_spill.lua"
check "a mage's answer about water is heard by both world policies" "$here/water_told.lua"
check "enchants in the trade window: ordered, cast on the piece, paid, and never over another" "$here/enchants.lua"
check "drink sold only above the mark it is bought to" "$here/drink_not_sold.lua"
check "the fishing pole, and the weapon it took the place of, are not sold" "$here/pole_not_sold.lua"
check "what is held and what an item is: asked of the client once" "$here/held_once.lua"
check "drink: one buyer at a time, and the bags shown between buys" "$here/one_drink_buyer.lua"
check "the vanity companion: never with a foe about" "$here/companion.lua"
check "the saddle: down to eat, drink or call a pet" "$here/saddle.lua"
check "a hunter's ammunition fits its weapon" "$here/ammo.lua"
check "a mage: Frostbolt at one foe, the burst for three, the finisher and the slow" "$here/mage_raid.lua"
check "a shaman's Chain Lightning: at three together, Lightning Bolt below" "$here/area.lua"
check "loot handed on by trade" "$here/raid_gift.lua"
check "refusals: disarmed, aura bounced, too close" "$here/refusals.lua"
check "rogue in a group: no creeping alone onto a fresh creature" "$here/rogue_party.lua"
check "a way out of a flight: paladin, rogue, hunter, warrior" "$here/escape.lua"
check "a warrior tanking for a group: taunt, shout and clap back what went astray" "$here/warrior_tank.lua"
check "a paladin heals like the other healers" "$here/paladin_heal.lua"
check "resident: its town's inn, bound once" "$here/resident.lua"
check "resident days: temperament, stretches, queues left" "$here/days.lua"
check "lineage: a life's record, kept across restarts" "$here/lineage.lua"
check "artisan: gathering, switched off, within skill, safe, experience kept" "$here/artisan.lua"
check "artisan: an enemy behind a wall that has us: walked off from, and fought where it comes round" "$here/artisan_lost_sight.lua"
check "artisan: brews, buys vials, trains, sells greys only, goes for what is lacking" "$here/artisan_work.lua"
check "artisan: hunts grey creatures for cloth and hides, learns and sews bags" "$here/artisan_hunt.lua"
check "an artisan dives for a plant: from the shore, one a dive, up at half the breath" "$here/artisan_dive.lua"
check "the camera is told of a plant ahead of time, and it is taken back" "$here/artisan_show.lua"
check "fishing: lesson, pole, a place at the water, the bite; the weapon back for a fight" "$here/fishing.lua"
check "artisan: its own purse floor and experience allowance, kept over a restart" "$here/artisan_purse.lua"
check "skinning: the rank we know is the one pressed, no answer is no hide" "$here/skinning.lua"
check "mining: a vein in sight, then where the next grows; what is left alone; the camera; the ore for the auction house" "$here/mine.lua"
check "the auction house: who sells there now and then fetches the money and what came back" "$here/market_post.lua"
check "the auction house: whoever has a use for a thing buys it, never above its worth" "$here/market_uses.lua"
check "trades: \"trade alchemist\" learns Herbalism and Alchemy, no skinning; kept over a restart" "$here/trades_alchemist.lua"
check "trades: a path set by hand goes far for its first lesson; what holds it back is said once" "$here/trades_far.lua"
check "crafts: chosen by need, all a teacher has learnt, parts first, an anvil, milling; an old memory filled in" "$here/workshop.lua"
check "a prize to order: learnt for, bought for at once from many, made before a camera, never worn or sold" "$here/prize.lua"
check "materials by post: bars for a jeweler, plants for a scribe, on their own boards" "$here/stuff.lua"
check "supply: price list, order, parcel with a charge, payment, and what is refused" "$here/supply.lua"
check "supply: a store from before a reload is completed" "$here/supply_reload.lua"
check "market: lots put up, one bought and fetched, no other mail opened" "$here/market.lua"
check "a caster's potions before a dungeon run: parcel, order, vendor, auction house, near and in time" "$here/stock_up.lua"
check "rally: a call for help, offers, the nearest chosen, caps" "$here/rally.lua"
check "rally: no call is answered from a flight" "$here/rally_aloft.lua"
check "rally: away from a town for the hour, no call draws us back to it" "$here/rally_shun.lua"
check "rally: the directory reads a name with nothing once, the roster is one table" "$here/rally_cost.lua"
check "skip: a battleground left alone for a while, a match under way played out" "$here/skip.lua"
check "casters on the run: one press out of a root or slow, nothing behind us" "$here/escape_casters.lua"
check "watch: a rota per town, posts, patrol, watchers first in a call" "$here/watch.lua"
check "kin: deadly quests shared in the small file, one sibling a tick" "$here/kin.lua"
check "flee: three to one, rally says run, a defender stands" "$here/flee.lua"
check "first hit: a player three levels up on us, the melee classes press what buys time at once" "$here/first_hit.lua"
check "revive: the healer with three by the body; a spot closed after a death among three" "$here/revive.lua"
check "trip: far hand-ins one trip per hub, kept through a death, given up after two, others called" "$here/trip.lua"
check "escape: a press at the chaser behind us turns only when asked" "$here/escape_turn.lua"
check "ride: a transport from dock to dock, off until allowed" "$here/ride.lua"
check "errand deaths: no errand way within 150 yd of one for half an hour" "$here/errand_deaths.lua"
check "class quests: taken at our trainer whatever the level, never grey, never dropped for room" "$here/class_quest.lua"
check "spread: each name its own spot beside a trainer; piers exact" "$here/spread.lua"
check "low ground: up to level 5 a route rounds ground four levels over us" "$here/low_ground.lua"
check "walled: up to level 5, three refusals for high ground in half an hour, the hearthstone" "$here/walled.lua"
check "upkeep: food and drink by price per point; never fewer drinks" "$here/upkeep.lua"
check "training trip: past 900 yd when lessons are overdue; our side, no lifts, capped" "$here/training_trip.lua"
check "errands: training's marks and savings kept over a restart" "$here/errands_kept.lua"
check "errands.see: cost grows with the units in view, not traders times units" "$here/errands_see_cost.lua"
check "long route: a partial leg is progress, asked again where it ends" "$here/long_route.lua"
check "rejudge: a way cut short is judged again near its end" "$here/rejudge.lua"
check "hot goals: each refused goal remembered a minute, not only the last" "$here/hot_goals.lua"
check "enemies just out of sight still close their way" "$here/foes_lately.lua"
check "a new town once set out for stays the goal past the 4,000 yards" "$here/town_line.lua"
check "flight paths: a master passed is asked once, a long walk between known places is flown" "$here/flight.lua"
check "cut off: three places cut short from one spot, the hearthstone" "$here/cut_off.lua"
check "ground judged for our own side, by race" "$here/ground_side.lua"
check "past level 5, among ground over us: the least hot way out is taken" "$here/hot_way_out.lua"
# The spells each class flees with, read from its M.escape and the warlock's fear(), for escapes.lua.
python3 - "$B" > "$t/escapes.lua" <<'Q'
import re,sys,os
B=sys.argv[1]; out=[]
for f in sorted(os.listdir(B+'/classes')):
    text=open(B+'/classes/'+f).read()
    for body in re.findall(r'\n(?:function M\.escape|local function fear)\b.*?\nend', text, re.S):
        for line in body.split('\n'):
            for name in re.findall(r'cast\("([A-Z][^"]*)"', line.split('--')[0]): out.append('{"%s","%s"}' % (f[:-4], name))
print('FOUND = {' + ','.join(out) + '}')
Q
cat "$here/escapes.lua" >> "$t/escapes.lua"
check "escape spells: every class's in training_order.ESCAPES" "$t/escapes.lua"
check "training: escapes and heals from a thin purse, a floor kept, a trip when one is reachable" "$here/errand_training.lua"
check "spare quest items: sold cheapest first when the bags are full, until six slots are free" "$here/spare_quest.lua"
check "arathi: pet hold, bench, and the module in another policy" "$here/arathi.lua"
check "arathi and warsong: who waits for a match hangs out in town, left the moment it is called" "$here/waiting_stroll.lua"
check "eots: the way down, towers by standing, the flag home" "$here/eots.lua"
check "arathi and eots: a character left waiting in the queue joins it again" "$here/queue_place.lua"
check "beside: quest givers ringed, not stacked" "$here/beside.lua"
check "explore: no look among creatures far above us" "$here/explore.lua"
check "explore: the ring held to 1020 yd and one empty look a tick" "$here/explore_bound.lua"
check "prey: the guess by name made once a kind and item, not every tick" "$here/prey_cost.lua"
check "prey: a name asked of a text twice, the text searched once, the same answers" "$here/named_once.lua"
check "round: hub first, a cost not a rule" "$here/round.lua"
check "band: one invite at a time in a crowd" "$here/band.lua"
check "horde: emotes.tick once a tick, before any return" "$here/horde_emotes.lua"
check "raid tanks: the bear, Righteous Fury, taunts; the eight parties" "$here/raid_tank.lua"
check "the raid's buffers say when reagents run low" "$here/raid_reagents.lua"
check "water in a raid: asked for by word, given by the mages" "$here/raid_water.lua"
check "the Ruins: traps, mana, eggs, crystals" "$here/raid_ruins.lua"
check "the raid: forming, tanks, kill order, curses, a wipe" "$here/raid.lua"
check "white pieces worn: empty places, worse whites, only kinds the class wears" "$here/white_gear.lua"
check "one rule for what is better to wear: errands and gear_up agree" "$here/one_wear_rule.lua"
check "item facts asked once an entry; the held list shared on the observation" "$here/item_asks.lua"
check "emotes: never in a fight, one a minute, a crowd is no chorus" "$here/emotes.lua"
check "another copy: out to be invited, never in without a group" "$here/astray.lua"
check "raising the dead, waiting for it; a netted tank fights where it stands" "$here/raise.lua"
check "a body behind a wall is walked up to" "$here/raise_sight.lua"
check "a druid as the healer" "$here/mend.lua"
check "talents by part: tank, healer, damage" "$here/talents.lua"
check "a druid healer is waited for" "$here/druid_healer.lua"
check "a refused purchase is given up" "$here/refused_buy.lua"
check "a big pull: a corner, an early sheep, the healer's potion and call, wipes counted whole" "$here/big_pull.lua"
check "after a crowd fight: back, rest, quiet; a retreat fight with the healer under half" "$here/retreat.lua"
check "one not reached three times is left alone ten minutes, said" "$here/skip_stick.lua"
check "ten minutes with no pull, kill or stop: an alarm; no spare bag without a slot; [DND] markers are no foes" "$here/progress.lua"
check "a door opened by a death is no reason to give up a stop; a shut door counts only with the stop beyond it" "$here/event_doors.lua"
check "a walk getting no nearer is given up in thirty seconds, standing or pacing; a long way round is not" "$here/nearing.lua"
check "the Wailing Caverns' upper level: the leader jumps and waits, each member jumps after him" "$here/caverns_jump.lua"
check "water from the party's mage: no room for it, not asked again until there is more, or ten minutes" "$here/water_room.lua"
check "what a run may not begin without: ammunition, durability, bag room, training" "$here/start_lacks.lua"
check "leaving by the hearthstone where the exit cannot be walked to" "$here/hearth_out.lua"
check "binding at the inn before a run left by the hearthstone" "$here/bind_inn.lua"
check "a place fills again only when one stands there: not a walker, not just after the boss falls" "$here/refill_walkers.lua"
check "on a death or a foe joining on one of us: the tank's last ten seconds of presses, its rage, whom each foe is on" "$here/tank_story.lua"
check "the instance kept across a restart; a door with no way there: the nearest that suits, or the inn" "$here/kept_instance.lua"
check "the run's first pull waits for everyone heard, wherever; three minutes on, the healer and two more go without; never the tank alone" "$here/gather.lua"
check "the party's healer carries mana potions, bought on the way like water" "$here/potions.lua"
check "training on the way, like water: a level past the last, a trainer of our class, what the purse bears" "$here/training.lua"
check "fight over: how far from the anchor the tank fought, after six seconds to get there" "$here/anchor_gap.lua"
check "one out of reach eight minutes on end is left behind ten minutes, said once" "$here/left_behind.lua"
check "a [DND] marker or an untouchable unit is no enemy in any count" "$here/real_foes.lua"
check "through a door, the word from before it does not send us back through" "$here/door_bounce.lua"
check "a thing far longer to walk to than its distance, or no nearer after two approaches, is set aside for the run" "$here/approach_aside.lua"
check "the tank walking back taunts what is on one of us, not the sheep; the walk goes on" "$here/walk_taunt.lua"
check "a unit that brings others (the server's scripts, or learned from a late joiner) is killed first, gone to when it stays back, never slept, stopped when it calls" "$here/callers.lua"
check "one of us outside while the leader is inside, past five minutes: the leader says who, the member says whether it has a route" "$here/outside_note.lua"
check "a fight outside on the way out: still on the way out, the run ends, nobody back in" "$here/leave_fight.lua"
check "idle in deep water fifteen seconds out of a fight: back to the last ground" "$here/deep_water.lua"
check "a healer short of gold for potions: the richest of us trades her a gold piece" "$here/fund.lua"
check "a place in water the way on foot falls short of: a straight swim" "$here/swim.lua"
check "a pull fought back out of reach of others that would join it" "$here/joiners.lua"
check "not fit to pull: out to mend and buy; still unfit, no pull" "$here/unfit.lua"
check "no way on foot: a partial path short of its goal, or a door cut off, not walked; placement asked" "$here/no_way_on_foot.lua"
check "a caller that brings many is not pulled while others stand within its yards; those cleared first" "$here/clear_first.lua"
check "the healer's potions from our artisans: orders, a meeting place, words and trades to supply first" "$here/party_supply.lua"
check "a ghost held on rest: the walk to the body starts afresh" "$here/ghost_hold.lua"
check "the kept run is kept outside while we carry Resurrection Sickness, after a spirit healer's res" "$here/kept_sickness.lua"
check "the tank's threat is the class file's: no Sunder of party.lua's own" "$here/tank_fight.lua"
check "a pull of four or with a boss: the sheep on one, the rogue's Sap on another; a failed sap goes on with the sheep" "$here/sap.lua"
check "one who stays far: after two minutes the leader goes to them" "$here/far_wait.lua"
check "rest by the inn when it is 100-600 yd off" "$here/rest_inn.lua"
check "at a quest object, a finished quest's hand-in comes before an offer" "$here/board.lua"
check "guards seen are kept across a restart, checked on read" "$here/guards_kept.lua"
check "slowed with nobody on us: no class escape asked" "$here/escape_nochaser.lua"
check "the trip to a class's own quest giver: once per chain, our side, capped" "$here/class_trip.lua"
# Any check file nobody listed above still runs, so a new one cannot be forgotten.
for f in "$here"/*.lua; do
  grep -q "/$(basename "$f")\"" "$0" || check "$(basename "$f" .lua) (not listed in run.sh)" "$f"
done
check "lesson order: role buttons first; a dear lesson no longer holds back cheaper ones" "$here/lesson_order.lua"
check "quests: a giver set out for is seen through, no pacing on its 500 yards" "$here/offer_through.lua"
check "life: hunting by a known town is held for half an hour" "$here/rounds_hold.lua"
check "pvp: no standing before an enemy neither can harm; band: only our own side met" "$here/standoff.lua"
check "quests: a giver no way leads to is left for longer each time" "$here/offer_ledge.lua"
check "band: no walk to a partner in ground closed to us" "$here/meet_closed.lua"
check "trades: the skinning knife seen past the 64 things obs.items holds" "$here/trades_items.lua"
check "class.burn: every damage cooldown the book has, trinkets, an elixir, mana; nothing outside a burn" "$here/burn.lua"
check "one of our own group turned against us is held, never harmed" "$here/turned.lua"
check "a party's priest with creatures on it fades first" "$here/fade.lua"
check "the stay_out word keeps a character out of new companies, over a restart" "$here/stay_out.lua"
check "no flight whose master is farther to walk to, by a lift, than the goal is" "$here/flight_by_lift.lua"
check "a resident of Outland moves on to the town with more quests open than are left at its own" "$here/onward.lua"
check "those of 58 and more go to Outland by the Dark Portal and live there" "$here/outland.lua"
report
exit $bad
