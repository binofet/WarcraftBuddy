#include "game/errands.h"
#include "data/taxi.h"

#include "base/log.h"
#include "game/items.h"
#include "game/update_fields.h"
#include "net/opcodes.h"

namespace wb {
namespace {
constexpr size_t kKeep = 32;
constexpr uint64_t kTimeoutMs = 5000;

Writer npc_quest(uint64_t npc, uint32_t quest) {
  Writer w(16);
  w.u64(npc).u32(quest);
  return w;
}

// The quest rows shared by the gossip menu and the plain quest list.
bool read_quests(Reader& r, uint32_t count, std::vector<DialogQuest>* out) {
  if (count > 64) return false;
  for (uint32_t i = 0; i < count; ++i) {
    DialogQuest q;
    q.id = r.u32();
    q.icon = r.u32();
    q.level = static_cast<int32_t>(r.u32());
    r.u32();  // Flags.
    r.u8();   // Repeatable.
    q.title = std::string(r.cstr());
    out->push_back(std::move(q));
  }
  return r.ok();
}

// Count-prefixed (item, count, display) triples.
bool read_items(Reader& r, uint32_t limit, std::vector<uint32_t>* out) {
  uint32_t count = r.u32();
  if (count > limit) return false;
  for (uint32_t i = 0; i < count; ++i) {
    uint32_t item = r.u32();
    r.u32(), r.u32();
    if (out) out->push_back(item);
  }
  return r.ok();
}
}  // namespace

const char* errand_kind_name(Errand::Kind kind) {
  static const char* const names[] = {"none", "equip", "vendor_list", "sell", "buy",
                                      "repair", "quest_hello", "quest_accept", "quest_turn_in",
                                      "trainer_list", "learn", "release", "reclaim", "spirit_healer",
                                      "bg_join", "bg_enter", "bg_leave", "spirit_queue", "bind",
                                      "mail_list", "mail_send", "mail_take", "mail_delete", "mail_return",
                                      "auction_hello", "auction_list", "auction_mine", "auction_bids",
                                      "auction_sell", "auction_bid", "auction_cancel", "gossip_select", "taxi_ask", "taxi_go", "unequip", "self_raise",
                                      "bank", "deposit", "withdraw", "buy_bank_slot", "bank_bag"};
  static_assert(sizeof(names) / sizeof(names[0]) == kErrandKinds);
  return names[kind < Errand::Kind::count_ ? static_cast<int>(kind) : 0];
}
const char* errand_stage_name(Errand::Stage stage) {
  static const char* const names[] = {"not_sent", "sent", "done", "failed", "unknown"};
  return names[static_cast<int>(stage)];
}

Errand& Errands::begin(Errand::Kind kind, uint64_t guid, uint32_t arg, uint32_t count, uint64_t now_ms) {
  poll(now_ms);
  Errand e;
  e.id = next_id_++;
  e.kind = kind;
  e.guid = guid;
  e.arg = arg;
  e.count = count;
  e.started_ms = now_ms;
  errands_.push_back(std::move(e));
  // Old answered errands go; an unanswered one is never dropped.
  for (auto it = errands_.begin(); errands_.size() > kKeep && it != errands_.end() - 1;)
    it = it->pending() ? it + 1 : errands_.erase(it);
  return errands_.back();
}

uint64_t Errands::post(Errand& e, uint32_t opcode, ByteView body) {
  if (send_(opcode, body)) {
    e.stage = Errand::Stage::sent;
  } else {
    e.note = "no connection";
    e.resolved_ms = e.started_ms;
  }
  return e.id;
}

Errand* Errands::pending(Errand::Kind kind, uint64_t guid, uint32_t arg) {
  for (Errand& e : errands_)  // Oldest first: replies come in the order asked.
    if (e.pending() && e.kind == kind && (!guid || e.guid == guid) && (!arg || e.arg == arg)) return &e;
  return nullptr;
}

void Errands::settle(Errand& e, Errand::Stage stage, uint64_t now_ms) {
  e.stage = stage;
  e.resolved_ms = now_ms;
}

bool Errands::any_pending() const {
  for (const Errand& e : errands_)
    if (e.pending()) return true;
  return false;
}

void Errands::reset(uint64_t now_ms) {
  for (Errand& e : errands_)
    if (e.pending()) {
      e.note = "connection ended";
      settle(e, Errand::Stage::unknown, now_ms);
    }
  vendor_ = {};
  banker_ = 0;
  dialog_ = {};
  trainer_ = {};
  bg_slots_ = {};
  scores_ = {};
  world_states_.clear();
  corpse_ = {};
  giver_status_.clear();
  inbox_ = {};
  auction_house_ = {};
  auctions_ = auctions_mine_ = auctions_bid_ = {};
}

uint8_t Errands::giver_status(uint64_t guid) const {
  auto it = giver_status_.find(guid);
  return it == giver_status_.end() ? 0 : it->second;
}

bool Errands::ghost() const {
  const Entity* me = world_.find(*self_);
  return me && (me->u32(field::PLAYER_FLAGS) & 0x10);
}

namespace {
constexpr uint32_t kReleasedHealth = 1;  // Player::BuildPlayerRepop.
}

bool Errands::dead() const {
  const Entity* me = world_.find(*self_);
  return me && (me->dead() || (me->health() == kReleasedHealth && !ghost() && corpse_.known));
}

bool Errands::wants_corpse() const {
  const Entity* me = world_.find(*self_);
  return me && !corpse_.known && (ghost() || me->health() == kReleasedHealth);
}

bool Errands::corpse_outlived() const {
  const Entity* me = world_.find(*self_);
  return me && corpse_.known && !ghost() && me->health() > kReleasedHealth;
}

void Errands::ask_corpse() { send_(op::MSG_CORPSE_QUERY, {}); }

uint64_t Errands::trainer_list(uint64_t npc, uint64_t now_ms) {
  Errand& e = begin(Errand::Kind::trainer_list, npc, 0, 0, now_ms);
  Writer w(8);
  w.u64(npc);
  return post(e, op::CMSG_TRAINER_LIST, w);
}

uint64_t Errands::learn(uint32_t spell, uint64_t now_ms) {
  Errand& e = begin(Errand::Kind::learn, trainer_.npc, spell, 0, now_ms);
  if (!trainer_.npc) {
    e.note = "no trainer list received yet";
    e.resolved_ms = now_ms;
    return e.id;
  }
  Writer w(12);
  w.u64(trainer_.npc).u32(spell);
  return post(e, op::CMSG_TRAINER_BUY_SPELL, w);
}

uint64_t Errands::release(uint64_t now_ms) {
  Errand& e = begin(Errand::Kind::release, 0, 0, 0, now_ms);
  Writer w(1);
  w.u8(0);
  return post(e, op::CMSG_REPOP_REQUEST, w);
}

uint32_t Errands::self_raise() const {
  const Entity* me = world_.find(*self_);
  return me ? me->u32(field::PLAYER_SELF_RES_SPELL) : 0;
}

uint64_t Errands::raise_self(uint64_t now_ms) {
  Errand& e = begin(Errand::Kind::self_raise, 0, self_raise(), 0, now_ms);
  return post(e, op::CMSG_SELF_RES, Writer(1));
}

uint64_t Errands::reclaim(uint64_t now_ms) {
  // The packet names the corpse object when it is in view; the server finds
  // the character's corpse either way.
  uint64_t corpse = 0;
  for (const Entity& e : world_.entities())
    if (e.type == ObjectType::corpse && e.u64(field::CORPSE_OWNER) == *self_) corpse = e.guid;
  Errand& e = begin(Errand::Kind::reclaim, corpse, 0, 0, now_ms);
  Writer w(8);
  w.u64(corpse);
  return post(e, op::CMSG_RECLAIM_CORPSE, w);
}

uint64_t Errands::spirit_healer(uint64_t npc, uint64_t now_ms) {
  Errand& e = begin(Errand::Kind::spirit_healer, npc, 0, 0, now_ms);
  Writer w(8);
  w.u64(npc);
  return post(e, op::CMSG_SPIRIT_HEALER_ACTIVATE, w);
}

void Errands::ask_giver_status() { send_(op::CMSG_QUESTGIVER_STATUS_MULTIPLE_QUERY, {}); }

uint64_t Errands::equip(uint64_t item, uint64_t now_ms, int slot) {
  Errand& e = begin(Errand::Kind::equip, item, 0, 0, now_ms);
  // The packet names a bag position, so the item has to be found first.
  Holdings held = holdings(world_, *self_);
  const HeldItem* at = held.find(item);
  if (!at) {
    e.note = "not holding that item";
    e.resolved_ms = now_ms;
    return e.id;
  }
  e.arg = at->entry;
  // Worn slots 0-18, bag places 19-22: there the server swaps a bigger bag in and moves what the old one held.
  if (slot >= 0 && slot < 23) {
    Writer w(9);
    w.u64(item).u8(static_cast<uint8_t>(slot));
    return post(e, op::CMSG_AUTOEQUIP_ITEM_SLOT, w);
  }
  Writer w(2);
  w.u8(at->bag).u8(at->slot);
  return post(e, op::CMSG_AUTOEQUIP_ITEM, w);
}

uint64_t Errands::unequip(uint64_t item, uint64_t now_ms) {
  Errand& e = begin(Errand::Kind::unequip, item, 0, 0, now_ms);
  Holdings held = holdings(world_, *self_);
  const HeldItem* at = held.find(item);
  if (!at || !at->worn()) {
    e.note = at ? "not worn" : "not holding that item";
    e.resolved_ms = now_ms;
    return e.id;
  }
  e.arg = at->entry;
  Writer w(3);
  w.u8(at->bag).u8(at->slot).u8(0);   // Bag 0: wherever there is room.
  return post(e, op::CMSG_AUTOSTORE_BAG_ITEM, w);
}

uint64_t Errands::vendor_list(uint64_t npc, uint64_t now_ms) {
  Errand& e = begin(Errand::Kind::vendor_list, npc, 0, 0, now_ms);
  Writer w(8);
  w.u64(npc);
  return post(e, op::CMSG_LIST_INVENTORY, w);
}

uint64_t Errands::sell(uint64_t item, uint32_t count, uint64_t now_ms) {
  Errand& e = begin(Errand::Kind::sell, item, 0, count, now_ms);
  if (!vendor_.npc) {
    e.note = "no vendor list received yet";
    e.resolved_ms = now_ms;
    return e.id;
  }
  Holdings held = holdings(world_, *self_);
  if (const HeldItem* at = held.find(item)) {
    e.arg = at->entry;
    e.held_before = at->count;
    if (!e.count) e.count = at->count;
  }
  Writer w(20);
  w.u64(vendor_.npc).u64(item).u32(count);  // 0 sells the whole stack.
  return post(e, op::CMSG_SELL_ITEM, w);
}

uint64_t Errands::buy(uint32_t entry, uint32_t count, uint64_t now_ms) {
  Errand& e = begin(Errand::Kind::buy, vendor_.npc, entry, count ? count : 1, now_ms);
  const VendorItem* row = nullptr;
  for (const VendorItem& item : vendor_.items)
    if (item.entry == entry) row = &item;
  if (!row) {
    e.note = vendor_.npc ? "the vendor's list does not have that item" : "no vendor list received yet";
    e.resolved_ms = now_ms;
    return e.id;
  }
  Writer w(21);
  w.u64(vendor_.npc).u32(entry).u32(row->slot).u32(e.count).u8(0);
  return post(e, op::CMSG_BUY_ITEM, w);
}

uint64_t Errands::bind(uint64_t npc, uint64_t now_ms) {
  Errand& e = begin(Errand::Kind::bind, npc, 0, 0, now_ms);
  Writer w(8);
  w.u64(npc);
  return post(e, op::CMSG_BINDER_ACTIVATE, w);
}

uint64_t Errands::bank(uint64_t npc, uint64_t now_ms) {
  Errand& e = begin(Errand::Kind::bank, npc, 0, 0, now_ms);
  Writer w(8);
  w.u64(npc);
  return post(e, op::CMSG_BANKER_ACTIVATE, w);
}

uint64_t Errands::deposit(uint64_t item, uint64_t now_ms) {
  Errand& e = begin(Errand::Kind::deposit, item, 0, 0, now_ms);
  Holdings held = holdings(world_, *self_);
  const HeldItem* at = held.find(item);
  if (!at || !banker_) {
    e.note = at ? "no bank opened yet" : "not holding that item";
    e.resolved_ms = now_ms;
    return e.id;
  }
  e.arg = at->entry;
  e.count = at->count;
  e.held_before = banked(world_, *self_).count_of(at->entry);
  Writer w(2);
  w.u8(at->bag).u8(at->slot);
  return post(e, op::CMSG_AUTOBANK_ITEM, w);
}

uint64_t Errands::withdraw(uint64_t item, uint64_t now_ms) {
  Errand& e = begin(Errand::Kind::withdraw, item, 0, 0, now_ms);
  // Only a place in the bank may be named: given one of ours, the server would put the thing in instead.
  Banked stored = banked(world_, *self_);
  const HeldItem* at = stored.find(item);
  if (!at || !banker_) {
    e.note = at ? "no bank opened yet" : "not in the bank";
    e.resolved_ms = now_ms;
    return e.id;
  }
  e.arg = at->entry;
  e.count = at->count;
  e.held_before = holdings(world_, *self_).count_of(at->entry);
  Writer w(2);
  w.u8(at->bag).u8(at->slot);
  return post(e, op::CMSG_AUTOSTORE_BANK_ITEM, w);
}

uint64_t Errands::buy_bank_slot(uint64_t now_ms) {
  Errand& e = begin(Errand::Kind::buy_bank_slot, banker_, 0, 0, now_ms);
  uint32_t have = banked(world_, *self_).bag_places;
  // The price list goes on beyond the seventh place, but no slot is there for a bag to hang in.
  if (!banker_ || have >= kBankBagPlaces) {
    e.note = banker_ ? "every place for a bag is bought" : "no bank opened yet";
    e.resolved_ms = now_ms;
    return e.id;
  }
  e.arg = have + 1;
  Writer w(8);
  w.u64(banker_);
  return post(e, op::CMSG_BUY_BANK_SLOT, w);
}

uint64_t Errands::bank_bag(uint64_t item, int slot, uint64_t now_ms) {
  Errand& e = begin(Errand::Kind::bank_bag, item, 0, 0, now_ms);
  Holdings held = holdings(world_, *self_);
  Banked stored = banked(world_, *self_);
  const HeldItem* at = held.find(item);
  if (!at) at = stored.find(item);
  const bool full = slot < 0 && !stored.next_bag_slot;
  if (slot < 0) slot = stored.next_bag_slot;   // Not bought yet: the server says so.
  bool hangs = at && at->bag == 255 && at->slot >= kBankBagStart && at->slot < kBankBagStart + kBankBagPlaces;
  const char* no = !banker_ ? "no bank opened yet" : !at ? "neither held nor in the bank" : hangs ? "hangs in the bank already"
                   : full ? "every place has a bag" : slot < kBankBagStart || slot >= kBankBagStart + kBankBagPlaces ? "not a bag place of the bank (67-73)"
                                                                                                                        : nullptr;
  if (no) {
    e.note = no;
    e.resolved_ms = now_ms;
    return e.id;
  }
  e.arg = at->entry;
  e.count = static_cast<uint32_t>(slot);
  Writer w(4);
  w.u8(255).u8(static_cast<uint8_t>(slot)).u8(at->bag).u8(at->slot);   // Where to, then where from.
  return post(e, op::CMSG_SWAP_ITEM, w);
}

uint64_t Errands::taxi_ask(uint64_t npc, uint64_t now_ms) {
  Errand& e = begin(Errand::Kind::taxi_ask, npc, 0, 0, now_ms);
  Writer w(8);
  w.u64(npc);
  return post(e, op::CMSG_TAXIQUERYAVAILABLENODES, w);
}

uint64_t Errands::taxi_go(uint64_t npc, uint32_t node, uint64_t now_ms) {
  Errand& e = begin(Errand::Kind::taxi_go, npc, node, 0, now_ms);
  auto refuse = [&](const char* why) {
    e.note = why;
    settle(e, Errand::Stage::failed, now_ms);
    return e.id;
  };
  const Taxi* taxi = Taxi::get();
  if (!taxi) return refuse("no flight path data");
  if (taxi_.npc != npc || !taxi_.here) return refuse("this flight master was not asked first");
  if (taxi_.here == node) return refuse("we stand at that node");
  if (!Taxi::in_mask(taxi_.known, node)) return refuse("that node is not known to us");
  uint32_t cost = 0;
  std::vector<uint32_t> way = taxi->route(taxi_.here, node, taxi_.known, &cost);
  if (way.size() < 2) return refuse("no way there over the nodes we know");
  e.count = static_cast<uint32_t>(way.size() - 1);   // legs
  e.money = cost;
  Writer w(12 + way.size() * 4);
  w.u64(npc).u32(static_cast<uint32_t>(way.size()));
  for (uint32_t n : way) w.u32(n);
  return post(e, op::CMSG_ACTIVATETAXIEXPRESS, w);
}

uint64_t Errands::repair(uint64_t npc, uint64_t now_ms, uint64_t item) {
  Errand& e = begin(Errand::Kind::repair, npc, 0, 0, now_ms);
  e.count = holdings(world_, *self_).damaged();
  e.arg = item ? 1 : 0;   // One item asked for: done when one fewer is damaged.
  Writer w(17);
  w.u64(npc).u64(item).u8(0);  // One item or (0) every item, from the character's own purse.
  return post(e, op::CMSG_REPAIR_ITEM, w);
}

uint64_t Errands::quest_hello(uint64_t npc, uint64_t now_ms) {
  Errand& e = begin(Errand::Kind::quest_hello, npc, 0, 0, now_ms);
  Writer w(8);
  w.u64(npc);
  return post(e, op::CMSG_QUESTGIVER_HELLO, w);
}

uint64_t Errands::gossip_select(uint64_t npc, uint32_t index, uint64_t now_ms) {
  Errand& e = begin(Errand::Kind::gossip_select, npc, 0, index, now_ms);
  if (dialog_.npc != npc || dialog_.closed) {
    e.note = "no open menu from this creature (quest_hello first)";
    settle(e, Errand::Stage::failed, now_ms);
    return e.id;
  }
  Writer w(16);
  w.u64(npc).u32(dialog_.menu).u32(index);
  return post(e, op::CMSG_GOSSIP_SELECT_OPTION, w);
}

uint64_t Errands::quest_accept(uint64_t npc, uint32_t quest, uint64_t now_ms) {
  Errand& e = begin(Errand::Kind::quest_accept, npc, quest, 0, now_ms);
  Writer w = npc_quest(npc, quest);
  w.u32(0);
  return post(e, op::CMSG_QUESTGIVER_ACCEPT_QUEST, w);
}

uint64_t Errands::quest_turn_in(uint64_t npc, uint32_t quest, uint32_t choice, uint64_t now_ms) {
  Errand& e = begin(Errand::Kind::quest_turn_in, npc, quest, choice, now_ms);
  return post(e, op::CMSG_QUESTGIVER_COMPLETE_QUEST, npc_quest(npc, quest));
}

void Errands::poll(uint64_t now_ms) {
  if (!any_pending()) return;
  Holdings held;
  bool have_held = false;
  auto look = [&]() -> const Holdings& {
    if (!have_held) held = holdings(world_, *self_), have_held = true;
    return held;
  };
  for (Errand& e : errands_) {
    if (!e.pending()) continue;
    bool late = now_ms - e.started_ms > kTimeoutMs;
    switch (e.kind) {
      case Errand::Kind::equip:
        if (const HeldItem* at = look().find(e.guid); at && (at->worn() || at->is_bag())) settle(e, Errand::Stage::done, now_ms);
        break;
      case Errand::Kind::unequip:
        if (const HeldItem* at = look().find(e.guid); at && !at->worn()) settle(e, Errand::Stage::done, now_ms);
        break;
      case Errand::Kind::deposit:
      case Errand::Kind::withdraw: {
        // Changed sides: gone from the one, and on the other either itself or as more of its kind
        // (a stack that joined another is no longer a thing of its own).
        Banked stored = banked(world_, *self_);
        bool in = e.kind == Errand::Kind::deposit;
        if (in ? look().find(e.guid) != nullptr : stored.find(e.guid) != nullptr) break;
        bool there = in ? stored.find(e.guid) != nullptr : look().find(e.guid) != nullptr;
        uint32_t now_there = in ? stored.count_of(e.arg) : look().count_of(e.arg);
        if (there || (e.arg && now_there > e.held_before)) settle(e, Errand::Stage::done, now_ms);
        break;
      }
      case Errand::Kind::bank_bag: {
        Banked stored = banked(world_, *self_);
        if (const HeldItem* at = stored.find(e.guid); at && at->bag == 255 && at->slot == e.count) settle(e, Errand::Stage::done, now_ms);
        break;
      }
      case Errand::Kind::sell: {
        // Sold when the stack we saw has shrunk or gone. An item never seen
        // proves nothing by being absent.
        const HeldItem* at = look().find(e.guid);
        if (e.held_before && (!at || at->count < e.held_before)) settle(e, Errand::Stage::done, now_ms);
        break;
      }
      case Errand::Kind::repair: {
        uint32_t damaged = look().damaged();
        if (!damaged || (e.arg && damaged < e.count)) {
          settle(e, Errand::Stage::done, now_ms);
        } else if (late) {
          e.note = strf("%u item(s) still damaged", damaged);
          settle(e, Errand::Stage::failed, now_ms);
        }
        break;
      }
      case Errand::Kind::release:
        if (ghost()) {
          settle(e, Errand::Stage::done, now_ms);
          ask_corpse();
        }
        break;
      case Errand::Kind::reclaim:
      case Errand::Kind::self_raise:
      case Errand::Kind::spirit_healer:
        if (const Entity* me = world_.find(*self_); me && me->health() > 0 && !ghost()) {
          settle(e, Errand::Stage::done, now_ms);
          corpse_ = {};
        }
        break;
      case Errand::Kind::quest_accept:
        for (const LoggedQuest& q : quest_log(world_, *self_))
          if (q.id == e.arg) settle(e, Errand::Stage::done, now_ms);
        break;
      default:
        break;
    }
    if (e.pending() && late) {
      e.note = "no answer from the server";
      settle(e, Errand::Stage::unknown, now_ms);
    }
  }
}

bool Errands::handle(uint16_t opcode, ByteView body, uint64_t now_ms) {
  Reader r(body);
  switch (opcode) {
    case op::SMSG_LIST_INVENTORY: {
      uint64_t npc = r.u64();
      uint8_t count = r.u8();
      Vendor v;
      v.npc = npc;
      v.at_ms = now_ms;
      uint8_t error = count ? 0 : r.u8();
      for (uint8_t i = 0; i < count; ++i) {
        VendorItem item;
        item.slot = r.u32();
        item.entry = r.u32();
        r.u32();  // Display.
        item.available = static_cast<int32_t>(r.u32());
        item.price = r.u32();
        r.u32();  // Durability.
        item.buy_count = r.u32();
        item.extended_cost = r.u32();
        v.items.push_back(item);
      }
      Errand* e = pending(Errand::Kind::vendor_list, npc);
      if (!r.ok()) {
        if (e) e->note = "malformed list", settle(*e, Errand::Stage::unknown, now_ms);
        return true;
      }
      vendor_ = std::move(v);
      if (e) {
        e->count = count;
        e->code = error;
        // An empty list with an error means the creature will not trade.
        settle(*e, count || !error ? Errand::Stage::done : Errand::Stage::failed, now_ms);
      }
      return true;
    }
    case op::SMSG_TRAINER_LIST: {
      Trainer t;
      t.npc = r.u64();
      t.at_ms = now_ms;
      r.u32();  // Trainer type.
      uint32_t count = r.u32();
      if (count > 2048) return true;
      for (uint32_t i = 0; i < count; ++i) {
        TrainerSpell s;
        s.spell = r.u32();
        s.state = r.u8();
        s.cost = r.u32();
        r.u32(), r.u32();  // Profession slots.
        s.required_level = r.u8();
        r.skip(5 * 4);     // Skill, skill value, two earlier ranks, unused.
        t.spells.push_back(s);
      }
      Errand* e = pending(Errand::Kind::trainer_list, t.npc);
      if (!r.ok()) {
        if (e) e->note = "malformed list", settle(*e, Errand::Stage::unknown, now_ms);
        return true;
      }
      trainer_ = std::move(t);
      if (e) e->count = count, settle(*e, Errand::Stage::done, now_ms);
      return true;
    }
    case op::SMSG_BINDPOINTUPDATE: {   // At login and whenever home changes.
      Home h;
      h.x = r.f32(), h.y = r.f32(), h.z = r.f32();
      h.map = r.u32(), h.area = r.u32();
      if (r.ok()) h.known = true, home_ = h;
      return true;
    }
    case op::SMSG_SHOWTAXINODES: {   // u32 1, the flight master, the node he stands at, the mask of nodes known.
      r.u32();
      TaxiBoard b;
      b.npc = r.u64();
      b.here = r.u32();
      while (r.ok() && !r.done()) b.known.push_back(r.u32());
      if (!r.ok()) return true;
      b.at_ms = now_ms;
      Errand* e = pending(Errand::Kind::taxi_ask, b.npc);
      if (e) {
        e->arg = b.here;
        e->count = 0;
        for (uint32_t word : b.known) e->count += static_cast<uint32_t>(__builtin_popcount(word));
      }
      taxi_ = std::move(b);
      if (e) settle(*e, Errand::Stage::done, now_ms);
      return true;
    }
    case op::SMSG_NEW_TAXI_PATH: {   // His node was new to us and is learned; he shows nothing, so ask again.
      if (Errand* e = pending(Errand::Kind::taxi_ask)) {
        e->note = "learned this node";
        Writer w(8);
        w.u64(e->guid);
        if (e->code == 0 && send_(op::CMSG_TAXIQUERYAVAILABLENODES, w)) e->code = 1;   // once
        else settle(*e, Errand::Stage::done, now_ms);
      }
      return true;
    }
    case op::SMSG_ACTIVATETAXIREPLY: {
      uint32_t reply = r.u32();
      if (Errand* e = r.ok() ? pending(Errand::Kind::taxi_go) : nullptr) {
        e->code = reply;
        settle(*e, reply == 0 ? Errand::Stage::done : Errand::Stage::failed, now_ms);
      }
      return true;
    }
    case op::SMSG_SHOW_BANK: {
      uint64_t npc = r.u64();
      if (!r.ok()) return true;
      banker_ = npc;
      if (Errand* e = pending(Errand::Kind::bank, npc)) settle(*e, Errand::Stage::done, now_ms);
      return true;
    }
    case op::SMSG_BUY_BANK_SLOT_RESULT: {
      uint32_t result = r.u32();   // AzerothCore, Player.h: ERR_BANKSLOT_FAILED_TOO_MANY 0, _INSUFFICIENT_FUNDS 1, _NOTBANKER 2, _OK 3.
      if (Errand* e = r.ok() ? pending(Errand::Kind::buy_bank_slot) : nullptr) {
        e->code = result == 3 ? 0 : result;
        if (result != 3) e->note = result == 0 ? "no more places to buy" : result == 1 ? "not enough money" : result == 2 ? "not at the banker" : "refused";
        settle(*e, result == 3 ? Errand::Stage::done : Errand::Stage::failed, now_ms);
      }
      return true;
    }
    case op::SMSG_PLAYERBOUND: {
      uint64_t npc = r.u64();
      if (Errand* e = r.ok() ? pending(Errand::Kind::bind, npc) : nullptr) settle(*e, Errand::Stage::done, now_ms);
      return true;
    }
    case op::SMSG_PLAYERBINDERROR: {
      uint32_t reason = r.u32();   // 0 not bindable here, 1 already bound here.
      if (Errand* e = pending(Errand::Kind::bind)) {
        e->code = reason;
        settle(*e, reason == 1 ? Errand::Stage::done : Errand::Stage::failed, now_ms);
      }
      return true;
    }
    case op::SMSG_TRAINER_BUY_SUCCEEDED: {
      r.u64();
      uint32_t spell = r.u32();
      if (Errand* e = r.ok() ? pending(Errand::Kind::learn, 0, spell) : nullptr) settle(*e, Errand::Stage::done, now_ms);
      for (TrainerSpell& s : trainer_.spells)
        if (s.spell == spell) s.state = 2;
      return true;
    }
    case op::SMSG_TRAINER_BUY_FAILED: {
      r.u64();
      uint32_t spell = r.u32(), reason = r.u32();
      if (Errand* e = r.ok() ? pending(Errand::Kind::learn, 0, spell) : nullptr) {
        e->code = reason;
        settle(*e, Errand::Stage::failed, now_ms);
      }
      return true;
    }
    case op::MSG_CORPSE_QUERY: {
      Corpse c;
      c.known = r.u8() != 0;
      if (c.known) {
        c.map = r.u32();
        c.position.x = r.f32(), c.position.y = r.f32(), c.position.z = r.f32();
        if (!r.ok()) return true;
        c.reclaim_after_ms = corpse_.reclaim_after_ms;
      }
      corpse_ = c;
      return true;
    }
    case op::SMSG_CORPSE_RECLAIM_DELAY: {
      uint32_t wait_ms = r.u32();
      if (r.ok()) corpse_.reclaim_after_ms = now_ms + wait_ms;
      return true;
    }
    case op::SMSG_SELL_ITEM: {
      r.u64();
      uint64_t item = r.u64();
      uint8_t code = r.u8();
      if (Errand* e = r.ok() ? pending(Errand::Kind::sell, item) : nullptr) {
        e->code = code;
        settle(*e, Errand::Stage::failed, now_ms);
      }
      return true;
    }
    case op::SMSG_BUY_ITEM: {
      uint64_t npc = r.u64();
      r.u32(), r.u32();
      uint32_t count = r.u32();
      if (Errand* e = r.ok() ? pending(Errand::Kind::buy, npc) : nullptr) {
        e->count = count;
        settle(*e, Errand::Stage::done, now_ms);
      }
      return true;
    }
    case op::SMSG_BUY_FAILED: {
      r.u64();
      uint32_t item = r.u32();
      if (r.remaining() > 1) r.u32();
      uint8_t code = r.u8();
      if (Errand* e = r.ok() ? pending(Errand::Kind::buy, 0, item) : nullptr) {
        e->code = code;
        settle(*e, Errand::Stage::failed, now_ms);
      }
      return true;
    }
    case op::SMSG_INVENTORY_CHANGE_FAILURE: {
      uint8_t code = r.u8();
      if (!code || !r.ok()) return false;
      uint64_t item = r.u64();
      Errand* worn = r.ok() && item ? pending(Errand::Kind::equip, item) : nullptr;
      for (Errand::Kind kind : {Errand::Kind::unequip, Errand::Kind::deposit, Errand::Kind::withdraw, Errand::Kind::bank_bag})
        if (!worn && r.ok() && item) worn = pending(kind, item);
      if (Errand* e = worn) {
        e->code = code;
        settle(*e, Errand::Stage::failed, now_ms);
        return true;
      }
      // No item named: the bags refused something on its way in.
      if (Errand* e = pending(Errand::Kind::buy)) {
        e->code = code;
        e->note = "the bags refused it";
        settle(*e, Errand::Stage::failed, now_ms);
        return true;
      }
      return false;  // Loot and item use look at it next.
    }
    case op::SMSG_GOSSIP_MESSAGE: {
      Dialog d;
      d.npc = r.u64();
      d.at_ms = now_ms;
      d.menu = r.u32();
      r.u32();  // Text id.
      uint32_t options = r.u32();
      if (options > 64) return true;
      for (uint32_t i = 0; i < options; ++i) {
        GossipOption o;
        o.index = r.u32();
        o.icon = r.u8();
        o.coded = r.u8() != 0;
        r.u32();  // Money asked for.
        o.text = std::string(r.cstr());
        r.cstr();  // Confirmation text.
        d.options.push_back(std::move(o));
      }
      if (!read_quests(r, r.u32(), &d.quests)) return true;
      Errand* e = pending(Errand::Kind::quest_hello, d.npc);
      Errand* chosen = pending(Errand::Kind::gossip_select, d.npc);
      dialog_ = std::move(d);
      if (e) e->count = static_cast<uint32_t>(dialog_.quests.size()), settle(*e, Errand::Stage::done, now_ms);
      if (chosen) chosen->note = "next menu shown", settle(*chosen, Errand::Stage::done, now_ms);
      return true;
    }
    case op::SMSG_GOSSIP_COMPLETE: {
      dialog_.closed = true;
      if (Errand* chosen = pending(Errand::Kind::gossip_select)) chosen->note = "menu closed", settle(*chosen, Errand::Stage::done, now_ms);
      return true;
    }
    case op::SMSG_QUESTGIVER_QUEST_LIST: {
      Dialog d;
      d.npc = r.u64();
      d.at_ms = now_ms;
      r.cstr();          // Greeting.
      r.u32(), r.u32();  // Emote.
      if (!read_quests(r, r.u8(), &d.quests)) return true;
      Errand* e = pending(Errand::Kind::quest_hello, d.npc);
      dialog_ = std::move(d);
      if (e) e->count = static_cast<uint32_t>(dialog_.quests.size()), settle(*e, Errand::Stage::done, now_ms);
      return true;
    }
    case op::SMSG_QUESTGIVER_QUEST_DETAILS: {
      uint64_t npc = r.u64();
      r.u64();
      uint32_t quest = r.u32();
      std::string title(r.cstr());
      r.cstr();
      std::string objectives(r.cstr());
      if (!r.ok()) return true;
      if (dialog_.npc != npc) dialog_ = {}, dialog_.npc = npc;
      dialog_.at_ms = now_ms;
      dialog_.detail_quest = quest;
      dialog_.detail_title = std::move(title);
      dialog_.detail_objectives = std::move(objectives);
      if (Errand* e = pending(Errand::Kind::quest_hello, npc)) {
        e->arg = quest;
        e->note = "offered one quest";
        settle(*e, Errand::Stage::done, now_ms);
      }
      return true;
    }
    case op::SMSG_QUESTGIVER_REQUEST_ITEMS: {
      uint64_t npc = r.u64();
      uint32_t quest = r.u32();
      r.cstr(), r.cstr();
      r.skip(6 * 4);  // Unknown, emote, close on cancel, flags, suggested players, money.
      if (!read_items(r, 6, nullptr)) return true;
      uint32_t completion = r.u32();
      if (!r.ok()) return true;
      bool ready = completion == 3;
      if (Errand* e = pending(Errand::Kind::quest_turn_in, npc, quest)) {
        if (ready) {
          send_(op::CMSG_QUESTGIVER_REQUEST_REWARD, npc_quest(npc, quest));
        } else {
          e->note = "the quest giver says it is not finished";
          settle(*e, Errand::Stage::failed, now_ms);
        }
      } else if (Errand* hello = pending(Errand::Kind::quest_hello, npc)) {
        hello->arg = quest;
        hello->note = ready ? "ready to pay out" : "waiting on one unfinished quest";
        if (dialog_.npc != npc) dialog_ = {}, dialog_.npc = npc;
        dialog_.at_ms = now_ms;
        dialog_.reward_quest = ready ? quest : 0;
        settle(*hello, Errand::Stage::done, now_ms);
      }
      return true;
    }
    case op::SMSG_QUESTGIVER_OFFER_REWARD: {
      uint64_t npc = r.u64();
      uint32_t quest = r.u32();
      r.cstr(), r.cstr();
      r.u8(), r.u32(), r.u32();
      uint32_t emotes = r.u32();
      if (emotes > 4) return true;
      r.skip(size_t{emotes} * 8);
      std::vector<uint32_t> choices;
      if (!read_items(r, 6, &choices)) return true;
      if (dialog_.npc != npc) dialog_ = {}, dialog_.npc = npc;
      dialog_.at_ms = now_ms;
      dialog_.reward_quest = quest;
      dialog_.reward_choices = choices;
      if (Errand* e = pending(Errand::Kind::quest_turn_in, npc, quest)) {
        Writer w = npc_quest(npc, quest);
        w.u32(e->count);
        send_(op::CMSG_QUESTGIVER_CHOOSE_REWARD, w);
        if (!choices.empty()) e->note = strf("chose reward %u of %zu", e->count + 1, choices.size());
      } else if (Errand* hello = pending(Errand::Kind::quest_hello, npc)) {
        hello->arg = quest;
        hello->note = "ready to pay out";
        settle(*hello, Errand::Stage::done, now_ms);
      }
      return true;
    }
    case op::SMSG_QUESTGIVER_QUEST_COMPLETE: {
      uint32_t quest = r.u32(), xp = r.u32(), money = r.u32();
      if (Errand* e = r.ok() ? pending(Errand::Kind::quest_turn_in, 0, quest) : nullptr) {
        e->xp = xp;
        e->money = money;
        settle(*e, Errand::Stage::done, now_ms);
      }
      if (dialog_.reward_quest == quest) dialog_.reward_quest = 0, dialog_.reward_choices.clear();
      return true;
    }
    case op::SMSG_QUESTGIVER_QUEST_INVALID: {
      uint32_t reason = r.u32();
      Errand* e = pending(Errand::Kind::quest_accept);
      if (!e) e = pending(Errand::Kind::quest_turn_in);
      if (e && r.ok()) {
        e->code = reason;
        settle(*e, Errand::Stage::failed, now_ms);
      }
      return true;
    }
    case op::SMSG_QUESTGIVER_QUEST_FAILED: {
      uint32_t quest = r.u32(), reason = r.u32();
      Errand* e = pending(Errand::Kind::quest_accept, 0, quest);
      if (!e) e = pending(Errand::Kind::quest_turn_in, 0, quest);
      if (e && r.ok()) {
        e->code = reason;
        settle(*e, Errand::Stage::failed, now_ms);
      }
      return true;
    }
    case op::SMSG_QUESTLOG_FULL:
      if (Errand* e = pending(Errand::Kind::quest_accept)) {
        e->note = "quest log full";
        settle(*e, Errand::Stage::failed, now_ms);
      }
      return true;
    case op::SMSG_QUESTGIVER_STATUS: {
      uint64_t guid = r.u64();
      uint8_t status = r.u8();
      if (r.ok()) giver_status_[guid] = status;
      return true;
    }
    case op::SMSG_QUESTGIVER_STATUS_MULTIPLE: {
      uint32_t count = r.u32();
      if (count > 1024) return true;
      std::unordered_map<uint64_t, uint8_t> fresh;
      for (uint32_t i = 0; i < count; ++i) {
        uint64_t guid = r.u64();
        fresh[guid] = r.u8();
      }
      if (r.ok()) giver_status_ = std::move(fresh);
      return true;
    }
    default:
      return handle_battlefield(opcode, body, now_ms) || handle_post(opcode, body, now_ms);
  }
}

}  // namespace wb
