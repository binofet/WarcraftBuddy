// The post and the auction house: what a mailbox and an auctioneer last
// showed. These are facts as the server stated them; the requests that fetch
// and change them are Errands methods (post.cpp).
#pragma once
#include <array>
#include <cstdint>
#include <string>
#include <utility>
#include <vector>

namespace wb {

constexpr int kEnchantSlots = 7;      // Every item sent by mail or auction carries this many (id, duration, charges).
constexpr size_t kMailAttachments = 12;   // The most items one mail carries.
constexpr size_t kAuctionWire = 148;  // Bytes of one auction on the wire.

struct ItemEnchant {
  uint32_t id = 0, duration = 0, charges = 0;
};

struct MailItem {
  uint8_t slot = 0;             // Its place in the mail, from 0.
  uint32_t guid_low = 0;        // What CMSG_MAIL_TAKE_ITEM names.
  uint32_t entry = 0;
  std::array<ItemEnchant, kEnchantSlots> enchants;
  int32_t random_property = 0;
  uint32_t suffix_factor = 0, count = 0, charges = 0, max_durability = 0, durability = 0;
};

struct Mail {
  uint32_t id = 0;
  uint8_t type = 0;             // 0 from a player, 2 the auction house, 3 a creature, 4 a game object, 5 the calendar.
  uint64_t sender = 0;          // Type 0: the player's guid. Otherwise an entry (the auction house id for type 2).
  uint32_t cod = 0;             // Copper owed on taking an item.
  uint32_t stationery = 0;
  uint32_t money = 0;           // Copper attached.
  uint32_t flags = 0;           // 1 read, 2 returned, 4 copied, 8 a payment for something sent cash on delivery, 16 has a body.
  float days_left = 0;          // Until it expires.
  uint32_t template_id = 0;
  std::string subject, body;
  std::vector<MailItem> items;
};

struct Inbox {
  uint64_t mailbox = 0, at_ms = 0;   // at_ms 0: no list received yet.
  uint32_t total = 0;                // What the server holds, which may be more than it showed.
  std::vector<Mail> mails;
  const Mail* find(uint32_t id) const {
    for (const Mail& m : mails)
      if (m.id == id) return &m;
    return nullptr;
  }
};

// What the server volunteers about mail waiting.
struct MailNotice {
  uint64_t received_ms = 0;     // When SMSG_RECEIVED_MAIL last came; 0 never.
  uint64_t asked_ms = 0;        // When MSG_QUERY_NEXT_MAIL_TIME was last answered.
  float next_s = 0;             // From that answer: 0 or less with senders listed means unread mail is waiting.
  uint32_t senders = 0;         // How many unread senders it listed (at most 2).
};

struct Auction {
  uint32_t id = 0, entry = 0;
  std::array<ItemEnchant, kEnchantSlots> enchants;
  int32_t random_property = 0;
  uint32_t suffix_factor = 0, count = 0, charges = 0, item_flags = 0;
  uint64_t owner = 0;
  uint32_t start_bid = 0;
  uint32_t min_increment = 0;   // What a new bid must add to the current one; 0 while nobody has bid.
  uint32_t buyout = 0;          // 0: none.
  uint32_t time_left_ms = 0;
  uint64_t bidder = 0;          // 0: nobody yet.
  uint32_t bid = 0;             // The current bid.
};

struct AuctionPage {
  uint64_t npc = 0, at_ms = 0;  // at_ms 0: none received yet.
  uint32_t total = 0;           // Every match, of which this page is at most 50.
  uint32_t search_delay_ms = 0; // How long the server asks the client to wait before searching again.
  std::vector<Auction> items;
};

// A search of the auction house. 0xffffffff in a filter means any.
struct AuctionQuery {
  uint32_t start = 0;           // Offset of the first result; pages are 50.
  std::string name;             // Part of an item's name; empty for any.
  uint8_t min_level = 0, max_level = 0;   // 0: no bound.
  uint32_t inventory_type = 0xffffffff, item_class = 0xffffffff, subclass = 0xffffffff, quality = 0xffffffff;
  bool usable = false;
  bool get_all = false;         // The whole house in one packet (megabytes): beyond what the connection accepts.
  std::vector<std::pair<uint8_t, bool>> sort;   // Column (0 level, 1 quality, 2 buyout, 3 time left, 5 name,
                                                // 6 lowest of bid and buyout, 7 owner, 8 bid, 9 stack), descending.
};

struct AuctionLot {             // One stack to put up for sale.
  uint64_t item = 0;
  uint32_t count = 0;
};

// The last SMSG_AUCTION_COMMAND_RESULT.
struct AuctionReply {
  uint64_t at_ms = 0;
  uint32_t auction = 0, action = 0, error = 0;   // Action: 0 sell, 1 cancel, 2 bid.
  uint32_t inventory_error = 0;   // With error 1.
  uint64_t bidder = 0;            // With error 5 (a higher bid stands): who holds it,
  uint32_t bid = 0;               //   what it is,
  uint32_t min_increment = 0;     //   and what a new one must add. Also given when our own bid is accepted.
};

// Something the server said unasked about an auction we own or bid on.
struct AuctionNotice {
  uint64_t at_ms = 0;
  bool ours = false;            // True: about an auction we put up (it sold, or expired with bid 0).
  uint32_t auction = 0, item = 0, house = 0;
  uint64_t bidder = 0;          // Bidding: who outbid us.
  uint32_t bid = 0;             // Bidding: the new bid, or 0 when we won. Ours: what it sold for.
  uint32_t min_increment = 0;
};

const char* mail_error_name(uint32_t code);
const char* auction_error_name(uint32_t code);

}  // namespace wb
