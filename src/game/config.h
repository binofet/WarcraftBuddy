#pragma once
#include <cstdint>
#include <string>
#include <vector>

namespace wb {

struct Config {
  std::string character;
  std::string account;
  std::string password;
  std::string realm;  // Empty: the first online realm.
  std::string auth_host = "127.0.0.1";
  uint16_t auth_port = 3724;
  std::string runtime_dir;  // Empty: bus::default_runtime_dir().
  std::string brain = "none";   // none | external:<socket path>
  uint32_t brain_interval_ms = 250;
  uint32_t heartbeat_ms = 100;   // Position reports while moving. A game client hitches visibly at 500.
  std::vector<uint32_t> bar;    // Spells whose cooldowns the brain observes.
  std::string dbc_dir;      // The client's DBC files (Spell.dbc...). Empty: $WB_DBC_DIR, else beside nav_dir.
  std::string nav_dir;      // The realm's mmaps directory. Empty: $WB_NAV_DIR, else no navigation.
};

// Plain `key = value` lines, `#` comments. Keys: character, account,
// password, realm, auth_host, auth_port, runtime_dir, nav_dir, and `credentials`, the
// path of a JSON file holding "username" and "password" (the agent-wow
// auth.json layout), so existing profiles need no copied secrets.
bool load_config(const std::string& path, Config* config, std::string* error);

}  // namespace wb
