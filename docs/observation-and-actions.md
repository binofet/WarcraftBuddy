# Observation and actions

[Back to the front page](../README.md)

[`src/brain/contract.h`](../src/brain/contract.h) is the whole interface between
a character and whatever decides for it. The structs are packed, little-endian,
fixed in size and free of pointers.

![The 8400-byte observation drawn to scale: units take 3648 bytes, items 2048, quests 960.](img/observation-layout.svg)

## What an observation says

| Part | Slots | Contents |
| --- | --- | --- |
| Header | 1 | Position, health, power, movement, combat state, money, tick, map |
| `bar` | 12 | Watched spells: known, cooldown, cost, cast time, range |
| `presses` | 4 | The most recent presses and their stage, newest first |
| `loot` | 1 | The most recent loot attempt |
| `corpse` | 1 | Where the body lies and the wait before it can be reclaimed |
| `battlefields` | 3 | Battleground queue slots |
| `errands` | 4 | Recent errands, newest first |
| `quests` | 12 | Quest log entries, up to 6 objectives each |
| `items` | 64 | Worn items first, then bags |
| `objects` | 16 | Game objects, those marked for a quest first |
| `auras` | 16 | On ourselves |
| `party` | 4 | Other party members, in view or not |
| `units` | 24 | Units within 60 yards, nearest first, 4 auras each |

Observations state what the server said: raw flags, faction ids, entry ids. One
convenience is `hostile`, worked out from the client's faction data. What is
worth doing is left to the brain.

**In a crowd** 24 slots are not enough. `build_observation` in
[`src/brain/brain.cpp`](../src/brain/brain.cpp) fills them in this order, nearest
first within each group, then sorts the result by distance:

1. enemies and whoever targets us, up to 16 slots
2. our own party or raid
3. creatures that offer a service
4. enemies left over
5. bystanders

Lua can go past the slots with calls such as `wb.items()`, `wb.auras(guid)` and
`wb.group()`. An outside service gets a second block, `Senses`, behind each
observation. It holds up to 64 spellbook buttons, 12 auras per unit, combo
points, the pet and 96 world states.

## What a brain can ask for

An `Action` is 48 bytes: a kind, flags, a tag, a spell or other number, a
parameter, two guids and a position. There are more than fifty kinds:

| Group | Kinds |
| --- | --- |
| Movement | `kMoveTo`, `kApproach`, `kStop`, `kFace`, `kFaceUnit`, `kDismount` |
| Combat | `kCast`, `kCancelCast`, `kAttack`, `kStopAttack`, `kCancelAura`, `kPetCommand` |
| Things | `kLoot`, `kUseItem`, `kUseObject`, `kEquip`, `kDestroyItem`, `kRoll` |
| Services | `kVendorList`, `kSell`, `kBuy`, `kRepair`, `kTrainerList`, `kLearn`, `kBind` |
| Quests | `kQuestHello`, `kQuestAccept`, `kQuestTurnIn`, `kDropQuest` |
| Death | `kRelease`, `kReclaim`, `kSpiritHealer`, `kSpiritQueue` |
| Group and battleground | `kAcceptInvite`, `kLeaveParty`, `kBgJoin`, `kBgEnter`, `kBgLeave` |
| Post and auction | `kMailList`, `kMailTake`, `kAuctionMine`, `kAuctionBid` and others |

Requests that carry text do not fit in 48 bytes. Sending mail, searching or
selling at auction and inviting by name are separate calls on `ActionSink`.

## The life of a press

A press is a command. [`Caster`](../src/game/caster.h) sends each one as asked.
It does not refuse, delay or merge a press because of a cooldown, range, power,
movement or a cast already in flight. The server judges those, and the brain
reacts to the answer.

```mermaid
stateDiagram-v2
  [*] --> not_sent: no connection
  [*] --> sent
  sent --> started: SMSG_SPELL_START
  sent --> launched: SMSG_SPELL_GO, an instant spell
  sent --> failed: SMSG_CAST_FAILED
  started --> launched: SMSG_SPELL_GO
  started --> failed: refused or interrupted
  sent --> unknown: no answer in 15 s
  started --> unknown: no answer in 15 s plus the cast time
```

![Two overlapping presses of one spell. The first starts and launches, the second is refused, and neither changes the other.](img/press-timeline.svg)

- `launched` means the server fired the spell. It does not prove an effect. Those
  are read from the combat log and auras.
- Replies are matched by a one-byte counter and the spell id. When the counter
  comes round to a press that is still waiting, the older press becomes
  `unknown`. If both were the same spell, the reply to the newer one cannot be
  trusted either, and it becomes `unknown` too.
- `failed` keeps the server's reason code, and the facing and distance to the
  target at the press and again at the refusal.
- The `tag` a brain puts on an action comes back on the press.

`wb ctl <name> presses` prints this ledger.

A *policy* may still choose not to press. The class library skips spells it
expects to be refused. That is a decision in Lua, where it can be read and
changed.

## Errands and loot

An errand is any request with a slower or less direct answer: wearing an item,
selling, repairing, talking to a quest giver, sending mail. Each has an id and
one of the stages `not_sent`, `sent`, `done`, `failed` or `unknown`.

An errand is `done` when the server says so or when the character's own fields
show it. A sale is done when the stack has shrunk or gone. After five seconds of
silence it is settled as `unknown` or by whatever evidence there is. See
[`src/game/errands.h`](../src/game/errands.h).

A loot attempt opens a corpse, takes the money and every free item and closes
it. The record says what was offered, taken and left.

## Reading it from another language

[`examples/brains/hunter.py`](../examples/brains/hunter.py) is a complete outside
brain. It checks magic, version and size before trusting a datagram:

```python
def parse(body):
    h = HEAD.unpack_from(body, 0)   # Senses follow the observation; this policy has no use for them.
    if h[0] != OBS_MAGIC or h[1] != VERSION or h[3] != OBS_SIZE or len(body) < OBS_SIZE:
        return None
```

Changing a layout means raising `kVersion`. Static assertions at the end of
`contract.h` hold the sizes.
