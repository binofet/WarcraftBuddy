// Authserver exchange: SRP6 logon followed by the realm list.
#pragma once
#include <functional>
#include <string>
#include <vector>

#include "base/loop.h"
#include "crypto/crypto.h"
#include "net/tcp.h"

namespace wb {

struct Realm {
  uint8_t id = 0;
  std::string name;
  std::string host;
  uint16_t port = 0;
  uint8_t type = 0;
  bool locked = false;
  uint8_t flags = 0;
  uint8_t characters = 0;
  uint16_t build = 0;  // Only when the realm specifies one.

  bool online() const;
};

struct AuthResult {
  std::string username;  // Upper-cased, as the world server expects it.
  SessionKey key{};
  std::vector<Realm> realms;
};

class AuthClient {
 public:
  // On success `error` is empty. Called at most once per start().
  using Done = std::function<void(const AuthResult& result, const std::string& error)>;

  explicit AuthClient(Loop& loop) : loop_(loop), stream_(loop) {}
  ~AuthClient() { loop_.cancel(timeout_); }

  void start(const std::string& host, uint16_t port, const std::string& username,
             const std::string& password, Done done);

 private:
  enum class Step { challenge, proof, realms };
  void on_data();
  void finish(const std::string& error);

  Loop& loop_;
  TcpStream stream_;
  Loop::TimerId timeout_ = 0;
  Step step_ = Step::challenge;
  std::string password_;
  Srp6Proof proof_{};
  AuthResult result_;
  Done done_;
};

// Exposed for the self-test.
bool parse_realm_list(ByteView body, std::vector<Realm>* realms, std::string* error);
const char* auth_error_text(uint8_t code);
std::string upper_ascii(std::string value);

}  // namespace wb
