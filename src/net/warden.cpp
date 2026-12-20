#include "net/warden.h"

#include <cstring>
#include <string_view>
#include <vector>

#include "base/log.h"
#include "net/warden_profile.h"

namespace wb {
namespace {

constexpr size_t kMaxPayload = 4096;

// Payload commands (AzerothCore src/server/game/Warden/Warden.h).
constexpr uint8_t kSmsgModuleUse = 0x00, kSmsgCheatChecks = 0x02, kSmsgModuleInitialize = 0x03,
                  kSmsgHashRequest = 0x05;
constexpr uint8_t kCmsgModuleOk = 0x01, kCmsgCheatChecksResult = 0x02, kCmsgHashResult = 0x04;
// Check kinds, XORed on the wire with the first byte of the client key.
constexpr uint8_t kCheckTiming = 0x57, kCheckDriver = 0x71, kCheckLuaEval = 0x8b,
                  kCheckPageA = 0xb2, kCheckPageB = 0xbf, kCheckModule = 0xd9, kCheckMemory = 0xf3;

const Bytes& module_id() { static const Bytes v = from_hex("79C0768D657977D697E10BAD956CCED1"); return v; }
const Bytes& module_key() { static const Bytes v = from_hex("AE25BC51063B77BD363C3EFE0FC173F9"); return v; }
const Bytes& module_seed() { static const Bytes v = from_hex("4D808D2C77D905C41A6380EC08586AFE"); return v; }
const Bytes& module_hash() { static const Bytes v = from_hex("568C054C781A972A6037A2290C22B52571A06F4E"); return v; }
const Bytes& client_key() { static const Bytes v = from_hex("7F96EEFDA5B63D20A4DF8E00CBF48304"); return v; }
const Bytes& server_key() { static const Bytes v = from_hex("C2B7ADEDFCCCA9C2BFB3F85602BA809B"); return v; }
const std::vector<Bytes>& initializers() {
  static const std::vector<Bytes> v = {from_hex("01000100804F0200C01802003025020010290200"),
                                       from_hex("0400001092410001"), from_hex("01010020AE460001")};
  return v;
}

bool equal(ByteView a, const Bytes& b) {
  return a.size() == b.size() && std::memcmp(a.data(), b.data(), b.size()) == 0;
}

uint32_t checksum(ByteView data) {
  Sha1Digest sum = sha1({data});
  uint32_t result = 0;
  for (size_t i = 0; i < sum.size(); i += 4) {
    uint32_t word;
    std::memcpy(&word, sum.data() + i, 4);
    result ^= word;
  }
  return result;
}

bool supported_lua(std::string_view source) {
  constexpr std::string_view prefix = "local S,T,R=SendAddonMessage,function()";
  constexpr std::string_view middle = " end R=S and T()if R then S('_TW',";
  constexpr std::string_view suffix = ",'GUILD')end";
  if (!source.starts_with(prefix) || !source.ends_with(suffix)) return false;
  source.remove_prefix(prefix.size());
  source.remove_suffix(suffix.size());
  if (source.size() < middle.size() + 4) return false;
  for (char c : source.substr(source.size() - 4))
    if (c < '0' || c > '9') return false;
  source.remove_suffix(4);
  if (!source.ends_with(middle)) return false;
  source.remove_suffix(middle.size());
  for (const char* known : warden_profile::kLuaPredicates)
    if (source == known) return true;
  return false;
}

}  // namespace

Warden::Warden(const SessionKey& key, uint64_t started_ms) : started_ms_(started_ms) {
  // SHA1Randx keystream seeded from the two halves of the session key.
  Sha1Digest left = sha1({ByteView(key).first(20)}), right = sha1({ByteView(key).subspan(20)});
  Sha1Digest previous{};
  Bytes material;
  while (material.size() < 32) {
    previous = sha1({left, previous, right});
    material.insert(material.end(), previous.begin(), previous.end());
  }
  send_.init(ByteView(material).first(16));
  recv_.init(ByteView(material).subspan(16, 16));
}

std::optional<Bytes> Warden::handle(ByteView payload, uint64_t now_ms, std::string* error) {
  auto fail = [&](const char* message) -> std::optional<Bytes> {
    *error = message;
    return std::nullopt;
  };
  if (payload.empty() || payload.size() > kMaxPayload) return fail("invalid Warden payload size");
  Bytes plain(payload.begin(), payload.end());
  recv_.apply(plain.data(), plain.size());
  ByteView body(plain);
  Bytes response;
  bool rekey = false;

  switch (body[0]) {
    case kSmsgModuleUse: {
      if (phase_ != Phase::module || body.size() != 37) return fail("invalid Warden module request");
      uint32_t size;
      std::memcpy(&size, body.data() + 33, 4);
      if (!equal(body.subspan(1, 16), module_id()) || !equal(body.subspan(17, 16), module_key()) ||
          size != 18756)
        return fail("unsupported Warden module (only stock AzerothCore 12340 is known)");
      response = {kCmsgModuleOk};  // The known module needs no download.
      phase_ = Phase::hash;
      break;
    }
    case kSmsgHashRequest: {
      if (phase_ != Phase::hash || body.size() != 17) return fail("invalid Warden hash request");
      if (!equal(body.subspan(1), module_seed())) return fail("unsupported Warden module seed");
      response = {kCmsgHashResult};
      response.insert(response.end(), module_hash().begin(), module_hash().end());
      rekey = true;
      phase_ = Phase::initialize;
      break;
    }
    case kSmsgModuleInitialize: {
      if (phase_ != Phase::initialize) return fail("unexpected Warden initialization");
      // Several records may share one packet.
      while (!body.empty()) {
        if (body.size() < 7 || body[0] != kSmsgModuleInitialize ||
            initialized_ >= initializers().size())
          return fail("invalid Warden initialization record");
        size_t n = static_cast<size_t>(body[1]) | static_cast<size_t>(body[2]) << 8;
        uint32_t sum;
        std::memcpy(&sum, body.data() + 3, 4);
        if (n > body.size() - 7 || checksum(body.subspan(7, n)) != sum)
          return fail("invalid Warden initialization checksum");
        if (!equal(body.subspan(7, n), initializers()[initialized_]))
          return fail("unsupported Warden initialization functions");
        ++initialized_;
        body = body.subspan(7 + n);
      }
      if (initialized_ == initializers().size()) phase_ = Phase::active;
      break;
    }
    case kSmsgCheatChecks: {
      if (phase_ != Phase::active) return fail("Warden checks before module initialization");
      Bytes result;
      if (!checks(body.subspan(1), static_cast<uint32_t>(now_ms - started_ms_), &result, error))
        return std::nullopt;
      Writer w(result.size() + 7);
      w.u8(kCmsgCheatChecksResult).u16(static_cast<uint16_t>(result.size()));
      w.u32(checksum(result)).bytes(result);
      response = std::move(w.data());
      break;
    }
    default:
      return fail("unsupported Warden command");
  }
  if (!response.empty()) send_.apply(response.data(), response.size());
  if (rekey) {
    send_.init(client_key());
    recv_.init(server_key());
  }
  return response;
}

bool Warden::checks(ByteView body, uint32_t ticks, Bytes* result, std::string* error) {
  auto fail = [&](const char* message) {
    *error = message;
    return false;
  };
  Reader r(body);
  std::vector<std::string_view> table{""};
  for (;;) {
    uint8_t n = r.u8();
    if (!r.ok()) return fail("truncated Warden string table");
    if (n == 0) break;
    ByteView s = r.take(n);
    table.emplace_back(reinterpret_cast<const char*>(s.data()), s.size());
  }
  auto lookup = [&](uint8_t index) -> const std::string_view* {
    return index == 0 || index >= table.size() ? nullptr : &table[index];
  };
  const uint8_t mask = client_key()[0];
  if ((r.u8() ^ mask) != kCheckTiming || !r.ok()) return fail("missing Warden timing check");
  Writer out;
  out.u8(1).u32(ticks);
  while (r.remaining() > 1 && r.ok()) {
    uint8_t kind = r.u8() ^ mask;
    switch (kind) {
      case kCheckMemory: {  // Bytes of the stock executable at a known address.
        uint8_t library = r.u8();
        uint32_t address = r.u32();
        uint8_t length = r.u8();
        if (!r.ok()) return fail("truncated Warden check");
        const char* hex = nullptr;
        for (const auto& entry : warden_profile::kMemory)
          if (entry.address == address) hex = entry.hex;
        Bytes expected = hex ? from_hex(hex) : Bytes{};
        if (library != 0 || !hex || expected.size() != length) {
          *error = strf("unsupported Warden memory check: module %u, address 0x%x, length %u",
                        library, address, length);
          return false;
        }
        out.u8(0).bytes(expected);
        break;
      }
      case kCheckPageA:
      case kCheckPageB:  // Scans for injected pages; a stock client has none.
        r.skip(28);
        if (r.u8() == 0 && r.ok()) return fail("invalid Warden page length");
        out.u8(0xe9);
        break;
      case kCheckModule:  // No foreign DLLs loaded.
        r.skip(24);
        out.u8(0xe9);
        break;
      case kCheckDriver:  // No foreign drivers.
        r.skip(24);
        if (!lookup(r.u8())) return fail("invalid Warden string index");
        out.u8(0xe9);
        break;
      case kCheckLuaEval: {
        const std::string_view* source = lookup(r.u8());
        if (!source) return fail("invalid Warden string index");
        if (!supported_lua(*source)) return fail("unsupported Warden Lua check");
        out.u8(0).u8(0);  // Evaluated, returned an empty string.
        break;
      }
      default:
        *error = strf("unsupported Warden check type 0x%02x", kind);
        return false;
    }
    if (out.data().size() > kMaxPayload - 7) return fail("Warden response too large");
  }
  if (!r.ok()) return fail("truncated Warden check");
  if (r.remaining() != 1 || r.u8() != mask) return fail("invalid Warden check terminator");
  *result = std::move(out.data());
  return true;
}

}  // namespace wb
