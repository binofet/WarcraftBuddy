#include "net/auth.h"

#include <cstdlib>
#include <cstring>

#include "base/log.h"

namespace wb {
namespace {

constexpr uint8_t kLogonChallenge = 0x00;
constexpr uint8_t kLogonProof = 0x01;
constexpr uint8_t kRealmList = 0x10;
constexpr uint16_t kBuild = 12340;
constexpr uint8_t kRealmInvalid = 0x01, kRealmOffline = 0x02, kRealmSpecifyBuild = 0x04;

Bytes logon_challenge(const std::string& username, const std::array<uint8_t, 4>& ip) {
  Writer w(34 + username.size());
  w.u8(kLogonChallenge).u8(8).u16(static_cast<uint16_t>(30 + username.size()));
  w.str(std::string_view("WoW\0", 4)).u8(3).u8(3).u8(5).u16(kBuild);
  w.str(std::string_view("68x\0", 4)).str(std::string_view("niW\0", 4)).str("SUne");
  w.u32(0);  // Timezone bias.
  w.bytes(ip).u8(static_cast<uint8_t>(username.size())).str(username);
  return std::move(w.data());
}

}  // namespace

bool Realm::online() const {
  if (flags & (kRealmInvalid | kRealmOffline)) return false;
  if ((flags & kRealmSpecifyBuild) && build != kBuild) return false;
  return !locked;
}

std::string upper_ascii(std::string value) {
  for (char& c : value)
    if (c >= 'a' && c <= 'z') c = static_cast<char>(c - 'a' + 'A');
  return value;
}

const char* auth_error_text(uint8_t code) {
  switch (code) {
    case 0x03: return "account or IP is banned";
    case 0x04: return "incorrect account name or password";
    case 0x05: return "incorrect password";
    case 0x06: return "account is already online";
    case 0x07: return "no game time remaining";
    case 0x08: return "authserver database is busy";
    case 0x09: return "client version rejected (needs 3.3.5a build 12340)";
    case 0x0a: return "client update required";
    case 0x0c: return "account is suspended";
    case 0x0d: return "account access denied";
    case 0x10: return "account is locked to another IP address";
    case 0x18: return "account is locked";
    default: return "authentication rejected";
  }
}

bool parse_realm_list(ByteView body, std::vector<Realm>* realms, std::string* error) {
  Reader r(body);
  r.u32();
  uint16_t count = r.u16();
  for (uint16_t i = 0; i < count && r.ok(); ++i) {
    Realm realm;
    realm.type = r.u8();
    realm.locked = r.u8() != 0;
    realm.flags = r.u8();
    realm.name = r.cstr();
    std::string address(r.cstr());
    r.f32();  // Population.
    realm.characters = r.u8();
    r.u8();  // Timezone.
    realm.id = r.u8();
    if (realm.flags & kRealmSpecifyBuild) {
      r.skip(3);
      realm.build = r.u16();
    }
    size_t colon = address.rfind(':');
    long port = colon == std::string::npos ? 0 : strtol(address.c_str() + colon + 1, nullptr, 10);
    if (!r.ok() || realm.name.empty() || colon == 0 || port < 1 || port > 65535) {
      *error = "malformed realm record";
      return false;
    }
    realm.host = address.substr(0, colon);
    realm.port = static_cast<uint16_t>(port);
    realms->push_back(std::move(realm));
  }
  r.u16();  // Trailer.
  if (!r.done()) {
    *error = "malformed realm list";
    return false;
  }
  return true;
}

void AuthClient::start(const std::string& host, uint16_t port, const std::string& username,
                       const std::string& password, Done done) {
  loop_.cancel(timeout_);
  stream_.close();
  done_ = std::move(done);
  step_ = Step::challenge;
  result_ = {};
  result_.username = upper_ascii(username);
  password_ = upper_ascii(password);
  if (result_.username.empty() || result_.username.size() > 17 || password_.empty()) {
    loop_.after(0, [this] { finish("account name must be 1-17 bytes and the password nonempty"); });
    return;
  }
  TcpStream::Events events;
  events.open = [this] { stream_.write(logon_challenge(result_.username, stream_.local_ipv4())); };
  events.data = [this] { on_data(); };
  events.closed = [this](const std::string& reason) { finish("authserver: " + reason); };
  std::string error;
  if (!stream_.connect(host, port, std::move(events), &error)) {
    loop_.after(0, [this, error] { finish(error); });
    return;
  }
  timeout_ = loop_.after(15000, [this] {
    timeout_ = 0;
    finish("authserver timed out");
  });
}

void AuthClient::finish(const std::string& error) {
  loop_.cancel(timeout_);
  timeout_ = 0;
  stream_.close();
  password_.assign(password_.size(), '\0');
  password_.clear();
  if (!done_) return;
  Done done = std::move(done_);
  done_ = nullptr;
  done(result_, error);
}

void AuthClient::on_data() {
  for (;;) {
    ByteView in = stream_.in();
    switch (step_) {
      case Step::challenge: {
        // op, protocol, result, B[32], glen, g, nlen, N[32], salt[32], crc[16], security
        if (in.size() < 3) return;
        if (in[0] != kLogonChallenge) return finish("unexpected authserver reply");
        if (in[2] != 0) return finish(auth_error_text(in[2]));
        if (in.size() < 119) return;
        Reader r(in.subspan(3));
        Srp6Challenge c{};
        ByteView b = r.take(32);
        std::memcpy(c.server_public.data(), b.data(), 32);
        uint8_t g_len = r.u8(), g = r.u8(), n_len = r.u8();
        ByteView n = r.take(32);
        ByteView salt = r.take(32);
        std::memcpy(c.salt.data(), salt.data(), 32);
        r.skip(16);
        uint8_t security = r.u8();
        if (g_len != 1 || g != 7 || n_len != 32 ||
            std::memcmp(n.data(), srp6_modulus_le().data(), 32) != 0)
          return finish("unsupported SRP6 group");
        if (security != 0) return finish("account requires a PIN or authenticator");
        auto proof = srp6_prove(result_.username, password_, c);
        if (!proof) return finish("authserver sent an invalid SRP6 challenge");
        proof_ = *proof;
        stream_.consume(119);
        Writer w(75);
        w.u8(kLogonProof).bytes(proof_.client_public).bytes(proof_.client_proof);
        w.zeros(20).u8(0).u8(0);  // CRC hash, key count, security flags.
        stream_.write(w);
        step_ = Step::proof;
        break;
      }
      case Step::proof: {
        if (in.size() < 2) return;
        if (in[0] != kLogonProof) return finish("unexpected authserver reply");
        if (in[1] != 0) return finish(auth_error_text(in[1]));
        if (in.size() < 32) return;  // op, result, M2[20], flags, survey, login flags
        if (std::memcmp(in.data() + 2, proof_.server_proof.data(), 20) != 0)
          return finish("authserver failed to prove knowledge of the password");
        result_.key = proof_.key;
        stream_.consume(32);
        const uint8_t request[5] = {kRealmList, 0, 0, 0, 0};
        stream_.write(request);
        step_ = Step::realms;
        break;
      }
      case Step::realms: {
        if (in.size() < 3) return;
        if (in[0] != kRealmList) return finish("unexpected authserver reply");
        size_t size = static_cast<size_t>(in[1]) | static_cast<size_t>(in[2]) << 8;
        if (in.size() < 3 + size) return;
        std::string error;
        if (!parse_realm_list(in.subspan(3, size), &result_.realms, &error)) return finish(error);
        return finish("");
      }
    }
  }
}

}  // namespace wb
