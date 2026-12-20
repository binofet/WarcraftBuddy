#pragma once
#include <cstdint>
#include <string>

namespace wb {

struct Config {
  std::string character;
  std::string account;
  std::string password;
  std::string realm;  // Empty: the first online realm.
  std::string auth_host = "127.0.0.1";
  uint16_t auth_port = 3724;
  std::string runtime_dir;  // Empty: bus::default_runtime_dir().
  std::string nav_dir;      // The realm's mmaps directory. Empty: $WB_NAV_DIR, else no navigation.
};

// Plain `key = value` lines, `#` comments. Keys: character, account,
// password, realm, auth_host, auth_port, runtime_dir, nav_dir, and `credentials`, the
// path of a JSON file holding "username" and "password" (the agent-wow
// auth.json layout), so existing profiles need no copied secrets.
bool load_config(const std::string& path, Config* config, std::string* error);

}  // namespace wb
