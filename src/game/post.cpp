// The post and the auction house. These are Errands methods: each request is
// sent as asked and settled by what the server then says, or left unknown
// when it says nothing (it stays silent for a character that is not beside
// the mailbox or the auctioneer).
//
// Layouts are those of AzerothCore's handlers for build 12340
// (MailHandler.cpp, AuctionHouseHandler.cpp, AuctionHouseSearcher.cpp).
#include "game/post.h"

#include "base/bytes.h"
#include "base/log.h"
#include "game/errands.h"
#include "game/items.h"
#include "net/opcodes.h"

namespace wb {
namespace {
constexpr uint32_t kMailsShown = 255;       // The count is a byte.
constexpr uint32_t kMailItemSlots = 16;     // The game client's own limit; the server sends at most 12.
constexpr size_t kNotices = 16;
constexpr uint32_t kMailEquipError = 1, kAuctionInventory = 1, kAuctionHigherBid = 5;
enum MailAction : uint32_t { kMailSent = 0, kMoneyTaken = 1, kItemTaken = 2, kReturned = 3, kDeleted = 4 };
enum AuctionAction : uint32_t { kAuctionSold = 0, kAuctionCancelled = 1, kAuctionBidPlaced = 2 };

Writer box_mail(uint64_t mailbox, uint32_t mail) {
  Writer w(20);
  w.u64(mailbox).u32(mail);
  return w;
}

void read_enchants(Reader& r, std::array<ItemEnchant, kEnchantSlots>* out) {
  for (ItemEnchant& e : *out) e.id = r.u32(), e.duration = r.u32(), e.charges = r.u32();
}

bool read_mail(Reader& r, Mail* m) {
  r.u16();                      // The entry's stated size. Server versions have disagreed on it; the fields decide.
  m->id = r.u32();
  m->type = r.u8();
  if (m->type == 0) m->sender = r.u64();
  else if (m->type >= 2 && m->type <= 5) m->sender = r.u32();
  m->cod = r.u32();
  r.u32();
  m->stationery = r.u32();
  m->money = r.u32();
  m->flags = r.u32();
  m->days_left = r.f32();
  m->template_id = r.u32();
  m->subject = std::string(r.cstr());
  m->body = std::string(r.cstr());
  uint8_t items = r.u8();
  if (!r.ok() || items > kMailItemSlots) return false;
  for (uint8_t i = 0; i < items; ++i) {
    MailItem it;
    it.slot = r.u8();
    it.guid_low = r.u32();
    it.entry = r.u32();
    read_enchants(r, &it.enchants);
    it.random_property = static_cast<int32_t>(r.u32());
    it.suffix_factor = r.u32();
    it.count = r.u32();
    it.charges = r.u32();
    it.max_durability = r.u32();
    it.durability = r.u32();
    r.u8();
    m->items.push_back(it);
  }
  return r.ok();
}

void read_auction(Reader& r, Auction* a) {
  a->id = r.u32();
  a->entry = r.u32();
  read_enchants(r, &a->enchants);
  a->random_property = static_cast<int32_t>(r.u32());
  a->suffix_factor = r.u32();
  a->count = r.u32();
  a->charges = r.u32();
  a->item_flags = r.u32();
  a->owner = r.u64();
  a->start_bid = r.u32();
  a->min_increment = r.u32();
  a->buyout = r.u32();
  a->time_left_ms = r.u32();
  a->bidder = r.u64();
  a->bid = r.u32();
}
}  // namespace

const char* mail_error_name(uint32_t code) {
  switch (code) {
    case 0: return "ok";
    case 1: return "the bags or the item refused it";
    case 2: return "cannot send to self";
    case 3: return "not enough money";
    case 4: return "recipient not found";
    case 5: return "recipient is on the other side";
    case 6: return "internal error";
    case 14: return "disabled for trial accounts";
    case 15: return "the recipient's mailbox is full";
    case 16: return "wrapped items cannot go cash on delivery";
    case 17: return "mail and chat suspended";
    case 18: return "too many attachments";
    case 19: return "an attachment is not valid";
    case 21: return "the item has expired";
    default: return "an error this client has no name for";
  }
}

const char* auction_error_name(uint32_t code) {
  switch (code) {
    case 0: return "ok";
    case 1: return "the bags or the item refused it";
    case 2: return "refused (the server's database error)";
    case 3: return "not enough money";
    case 4: return "item or auction not found";
    case 5: return "a higher bid stands";
    case 7: return "the bid adds too little";
    case 10: return "cannot bid on our own auction";
    case 13: return "restricted account";
    default: return "an error this client has no name for";
  }
}

// ---------------------------------------------------------------------------
// Mail

uint64_t Errands::mail_list(uint64_t mailbox, uint64_t now_ms) {
  Errand& e = begin(Errand::Kind::mail_list, mailbox, 0, 0, now_ms);
  Writer w(8);
  w.u64(mailbox);
  return post(e, op::CMSG_GET_MAIL_LIST, w);
}

uint64_t Errands::mail_send(uint64_t mailbox, std::string_view to, std::string_view subject, std::string_view body,
                            uint32_t money, uint32_t cod, const std::vector<uint64_t>& items, uint64_t now_ms) {
  Errand& e = begin(Errand::Kind::mail_send, mailbox, money, static_cast<uint32_t>(items.size()), now_ms);
  if (items.size() > 255) {   // The packet's count is one byte. Past 12 the server itself answers "too many".
    e.note = "more items than the packet can name";
    e.resolved_ms = now_ms;
    return e.id;
  }
  Writer w(64 + to.size() + subject.size() + body.size() + items.size() * 9);
  w.u64(mailbox).cstr(to).cstr(subject).cstr(body);
  w.u32(41);   // Stationery: the plain sheet the game client uses.
  w.u32(0);
  w.u8(static_cast<uint8_t>(items.size()));
  for (size_t i = 0; i < items.size(); ++i) w.u8(static_cast<uint8_t>(i)).u64(items[i]);
  w.u32(money).u32(cod);
  w.u64(0).u8(0);
  return post(e, op::CMSG_SEND_MAIL, w);
}

uint64_t Errands::mail_take(uint64_t mailbox, uint32_t mail, uint64_t now_ms) {
  Errand& e = begin(Errand::Kind::mail_take, mailbox, mail, 0, now_ms);
  // Taking an item names it, so the mail has to have been listed.
  const Mail* m = inbox_.find(mail);
  if (!m || (!m->money && m->items.empty())) {
    e.note = !inbox_.at_ms ? "no mail list received yet" : !m ? "the last mail list does not have that mail"
                                                              : "nothing is attached to that mail";
    e.resolved_ms = now_ms;
    return e.id;
  }
  if (m->money && send_(op::CMSG_MAIL_TAKE_MONEY, box_mail(mailbox, mail))) ++e.count;
  for (const MailItem& it : m->items) {
    Writer w = box_mail(mailbox, mail);
    w.u32(it.guid_low);
    if (send_(op::CMSG_MAIL_TAKE_ITEM, w)) ++e.count;
  }
  if (e.count) {
    e.stage = Errand::Stage::sent;
  } else {
    e.note = "no connection";
    e.resolved_ms = now_ms;
  }
  return e.id;
}

uint64_t Errands::mail_delete(uint64_t mailbox, uint32_t mail, uint64_t now_ms) {
  Errand& e = begin(Errand::Kind::mail_delete, mailbox, mail, 0, now_ms);
  const Mail* m = inbox_.find(mail);
  Writer w = box_mail(mailbox, mail);
  w.u32(m ? m->template_id : 0);
  return post(e, op::CMSG_MAIL_DELETE, w);
}

uint64_t Errands::mail_return(uint64_t mailbox, uint32_t mail, uint64_t now_ms) {
  Errand& e = begin(Errand::Kind::mail_return, mailbox, mail, 0, now_ms);
  const Mail* m = inbox_.find(mail);
  Writer w = box_mail(mailbox, mail);
  w.u64(m && m->type == 0 ? m->sender : 0);   // The server finds the sender itself.
  return post(e, op::CMSG_MAIL_RETURN_TO_SENDER, w);
}

bool Errands::mail_read(uint64_t mailbox, uint32_t mail) {
  if (!send_(op::CMSG_MAIL_MARK_AS_READ, box_mail(mailbox, mail))) return false;
  for (Mail& m : inbox_.mails)
    if (m.id == mail) m.flags |= 1;
  return true;
}

void Errands::ask_mail_time() { send_(op::MSG_QUERY_NEXT_MAIL_TIME, {}); }

// ---------------------------------------------------------------------------
// Auctions

uint64_t Errands::auction_hello(uint64_t npc, uint64_t now_ms) {
  Errand& e = begin(Errand::Kind::auction_hello, npc, 0, 0, now_ms);
  Writer w(8);
  w.u64(npc);
  return post(e, op::MSG_AUCTION_HELLO, w);
}

uint64_t Errands::auction_list(uint64_t npc, const AuctionQuery& q, uint64_t now_ms) {
  Errand& e = begin(Errand::Kind::auction_list, npc, 0, 0, now_ms);
  Writer w(40 + q.name.size() + q.sort.size() * 2);
  w.u64(npc).u32(q.start).cstr(q.name);
  w.u8(q.min_level).u8(q.max_level);
  w.u32(q.inventory_type).u32(q.item_class).u32(q.subclass).u32(q.quality);
  w.u8(q.usable ? 1 : 0).u8(q.get_all ? 1 : 0);
  w.u8(static_cast<uint8_t>(q.sort.size() < 255 ? q.sort.size() : 255));
  for (size_t i = 0; i < q.sort.size() && i < 255; ++i) w.u8(q.sort[i].first).u8(q.sort[i].second ? 1 : 0);
  return post(e, op::CMSG_AUCTION_LIST_ITEMS, w);
}

uint64_t Errands::auction_mine(uint64_t npc, uint64_t now_ms) {
  Errand& e = begin(Errand::Kind::auction_mine, npc, 0, 0, now_ms);
  Writer w(12);
  w.u64(npc).u32(0);
  return post(e, op::CMSG_AUCTION_LIST_OWNER_ITEMS, w);
}

uint64_t Errands::auction_bids(uint64_t npc, uint64_t now_ms) {
  Errand& e = begin(Errand::Kind::auction_bids, npc, 0, 0, now_ms);
  Writer w(16);
  w.u64(npc).u32(0).u32(0);   // No list of auctions we were outbid on.
  return post(e, op::CMSG_AUCTION_LIST_BIDDER_ITEMS, w);
}

uint64_t Errands::auction_sell(uint64_t npc, const std::vector<AuctionLot>& lots, uint32_t bid, uint32_t buyout,
                               uint32_t minutes, uint64_t now_ms) {
  Errand& e = begin(Errand::Kind::auction_sell, lots.empty() ? 0 : lots[0].item, 0, 0, now_ms);
  Holdings held = holdings(world_, *self_);
  Writer w(24 + lots.size() * 12);
  w.u64(npc).u32(static_cast<uint32_t>(lots.size()));
  for (const AuctionLot& lot : lots) {
    uint32_t count = lot.count;
    if (const HeldItem* at = count ? nullptr : held.find(lot.item)) count = at->count;
    e.count += count;
    w.u64(lot.item).u32(count);
  }
  w.u32(bid).u32(buyout).u32(minutes);
  return post(e, op::CMSG_AUCTION_SELL_ITEM, w);
}

uint64_t Errands::auction_bid(uint64_t npc, uint32_t auction, uint32_t copper, uint64_t now_ms) {
  Errand& e = begin(Errand::Kind::auction_bid, npc, auction, copper, now_ms);
  Writer w(16);
  w.u64(npc).u32(auction).u32(copper);
  return post(e, op::CMSG_AUCTION_PLACE_BID, w);
}

uint64_t Errands::auction_cancel(uint64_t npc, uint32_t auction, uint64_t now_ms) {
  Errand& e = begin(Errand::Kind::auction_cancel, npc, auction, 0, now_ms);
  Writer w(12);
  w.u64(npc).u32(auction);
  return post(e, op::CMSG_AUCTION_REMOVE_ITEM, w);
}

// Count, that many auctions, the number of matches, the wait before the next search.
bool Errands::auction_page(Reader& r, uint64_t now_ms, Errand::Kind kind, AuctionPage* page) {
  Errand* e = pending(kind);
  AuctionPage p;
  uint32_t count = r.u32();
  if (r.ok() && count <= r.remaining() / kAuctionWire) {
    p.items.resize(count);
    for (Auction& a : p.items) read_auction(r, &a);
    p.total = r.u32();
    p.search_delay_ms = r.u32();
  } else {
    r.skip(r.remaining() + 1);   // Too short for what it claims to hold.
  }
  if (!r.ok()) {
    if (e) e->note = "malformed list", settle(*e, Errand::Stage::unknown, now_ms);
    return true;
  }
  p.npc = e ? e->guid : page->npc;
  p.at_ms = now_ms;
  *page = std::move(p);
  if (e) {
    e->count = count;
    e->arg = page->total;
    settle(*e, Errand::Stage::done, now_ms);
  }
  return true;
}

bool Errands::handle_post(uint16_t opcode, ByteView body, uint64_t now_ms) {
  Reader r(body);
  switch (opcode) {
    case op::SMSG_MAIL_LIST_RESULT: {
      Inbox in;
      in.total = r.u32();
      uint32_t count = r.u8();
      bool ok = r.ok() && count <= kMailsShown;
      for (uint32_t i = 0; ok && i < count; ++i) {
        Mail m;
        ok = read_mail(r, &m);
        in.mails.push_back(std::move(m));
      }
      Errand* e = pending(Errand::Kind::mail_list);
      if (!ok) {
        if (e) e->note = "malformed list", settle(*e, Errand::Stage::unknown, now_ms);
        return true;
      }
      in.mailbox = e ? e->guid : inbox_.mailbox;   // The server also sends the list unasked when mail is delivered.
      in.at_ms = now_ms;
      inbox_ = std::move(in);
      if (e) {
        e->count = count;
        e->arg = inbox_.total;
        settle(*e, Errand::Stage::done, now_ms);
      }
      return true;
    }
    case op::SMSG_SEND_MAIL_RESULT: {
      uint32_t mail = r.u32(), action = r.u32(), error = r.u32();
      uint32_t equip_error = 0, item = 0;
      if (error == kMailEquipError) equip_error = r.u32();
      else if (action == kItemTaken) item = r.u32(), r.u32();   // And how many of it.
      if (!r.ok()) return true;
      Errand* e = nullptr;
      switch (action) {
        case kMailSent: e = pending(Errand::Kind::mail_send); break;
        case kMoneyTaken:
        case kItemTaken: e = pending(Errand::Kind::mail_take, 0, mail); break;
        case kReturned: e = pending(Errand::Kind::mail_return, 0, mail); break;
        case kDeleted: e = pending(Errand::Kind::mail_delete, 0, mail); break;
        default: break;
      }
      if (error) {
        if (e) {
          e->code = error;
          e->note = error == kMailEquipError ? strf("%s (inventory error %u)", mail_error_name(error), equip_error)
                                             : std::string(mail_error_name(error));
          settle(*e, Errand::Stage::failed, now_ms);
        }
        return true;
      }
      // What we hold of the list follows what the server confirmed.
      for (auto m = inbox_.mails.begin(); m != inbox_.mails.end(); ++m) {
        if (m->id != mail) continue;
        if (action == kMoneyTaken) {
          if (e) e->money += m->money;
          m->money = 0;
        } else if (action == kItemTaken) {
          for (auto it = m->items.begin(); it != m->items.end(); ++it)
            if (it->guid_low == item) {
              m->items.erase(it);
              break;
            }
        } else if (action == kReturned || action == kDeleted) {
          inbox_.mails.erase(m);
          if (inbox_.total) --inbox_.total;
        }
        break;
      }
      if (!e) return true;
      if (e->kind == Errand::Kind::mail_take && e->count && --e->count) return true;   // More answers to come.
      settle(*e, Errand::Stage::done, now_ms);
      return true;
    }
    case op::SMSG_RECEIVED_MAIL:
      mail_notice_.received_ms = now_ms;
      return true;
    case op::MSG_QUERY_NEXT_MAIL_TIME: {
      float next_s = r.f32();
      uint32_t senders = r.u32();
      if (senders > 64) return true;
      r.skip(size_t{senders} * 24);   // Sender guid, entry, mail type, stationery, seconds until delivery.
      if (!r.ok()) return true;
      mail_notice_.asked_ms = now_ms;
      mail_notice_.next_s = next_s;
      mail_notice_.senders = senders;
      return true;
    }
    case op::MSG_AUCTION_HELLO: {
      AuctionHouse h;
      h.npc = r.u64();
      h.house = r.u32();
      h.enabled = r.u8() != 0;
      h.at_ms = now_ms;
      if (!r.ok()) return true;
      auction_house_ = h;
      if (Errand* e = pending(Errand::Kind::auction_hello, h.npc)) {
        e->arg = h.house;
        settle(*e, h.enabled ? Errand::Stage::done : Errand::Stage::failed, now_ms);
      }
      return true;
    }
    case op::SMSG_AUCTION_LIST_RESULT: return auction_page(r, now_ms, Errand::Kind::auction_list, &auctions_);
    case op::SMSG_AUCTION_OWNER_LIST_RESULT: return auction_page(r, now_ms, Errand::Kind::auction_mine, &auctions_mine_);
    case op::SMSG_AUCTION_BIDDER_LIST_RESULT: return auction_page(r, now_ms, Errand::Kind::auction_bids, &auctions_bid_);
    case op::SMSG_AUCTION_COMMAND_RESULT: {
      AuctionReply a;
      a.at_ms = now_ms;
      a.auction = r.u32(), a.action = r.u32(), a.error = r.u32();
      if (a.error == kAuctionInventory) {
        a.inventory_error = r.u32();
      } else if (a.error == kAuctionHigherBid) {
        a.bidder = r.u64();
        a.bid = r.u32();
        a.min_increment = r.u32();
      } else if (!a.error && a.action == kAuctionBidPlaced && r.remaining() >= 4) {
        a.min_increment = r.u32();
      }
      if (!r.ok()) return true;
      auction_reply_ = a;
      Errand::Kind kind = a.action == kAuctionSold ? Errand::Kind::auction_sell
                          : a.action == kAuctionCancelled ? Errand::Kind::auction_cancel
                          : a.action == kAuctionBidPlaced ? Errand::Kind::auction_bid : Errand::Kind::none;
      // A refusal often names no auction, and a sale's id is new: then the oldest request of that kind.
      Errand* e = a.auction && kind != Errand::Kind::auction_sell ? pending(kind, 0, a.auction) : nullptr;
      if (!e && kind != Errand::Kind::none) e = pending(kind);
      if (!e) return true;
      if (a.error) {
        e->code = a.error;
        e->note = a.error == kAuctionInventory ? strf("%s (inventory error %u)", auction_error_name(a.error), a.inventory_error)
                  : a.error == kAuctionHigherBid ? strf("%s: %u copper, to beat by %u", auction_error_name(a.error), a.bid, a.min_increment)
                                                 : std::string(auction_error_name(a.error));
        settle(*e, Errand::Stage::failed, now_ms);
        return true;
      }
      if (kind == Errand::Kind::auction_sell) e->arg = a.auction;
      settle(*e, Errand::Stage::done, now_ms);
      return true;
    }
    case op::SMSG_AUCTION_BIDDER_NOTIFICATION:
    case op::SMSG_AUCTION_OWNER_NOTIFICATION: {
      AuctionNotice n;
      n.at_ms = now_ms;
      n.ours = opcode == op::SMSG_AUCTION_OWNER_NOTIFICATION;
      if (n.ours) {
        n.auction = r.u32();
        n.bid = r.u32();
        n.min_increment = r.u32();
        n.bidder = r.u64();
        n.item = r.u32();
        r.u32(), r.f32();
      } else {
        n.house = r.u32();
        n.auction = r.u32();
        n.bidder = r.u64();
        n.bid = r.u32();
        n.min_increment = r.u32();
        n.item = r.u32();
        r.u32();
      }
      if (!r.ok()) return true;
      auction_notices_.push_back(n);
      while (auction_notices_.size() > kNotices) auction_notices_.pop_front();
      return true;
    }
    default:
      return false;
  }
}

}  // namespace wb
