#include "game/config.h"

#include <cstdlib>
#include <fstream>
#include <sstream>

namespace wb {
namespace {

std::string trim(std::string_view s) {
  size_t a = s.find_first_not_of(" \t\r\n");
  if (a == std::string_view::npos) return {};
  size_t b = s.find_last_not_of(" \t\r\n");
  return std::string(s.substr(a, b - a + 1));
}

// Extracts one top-level string member. Enough for a two-field credentials
// file; anything using other escapes is rejected rather than misread.
bool json_string(const std::string& json, const std::string& key, std::string* out) {
  size_t at = json.find("\"" + key + "\"");
  if (at == std::string::npos) return false;
  at = json.find(':', at + key.size() + 2);
  if (at == std::string::npos) return false;
  at = json.find_first_not_of(" \t\r\n", at + 1);
  if (at == std::string::npos || json[at] != '"') return false;
  out->clear();
  for (size_t i = at + 1; i < json.size(); ++i) {
    char c = json[i];
    if (c == '"') return true;
    if (c == '\\') {
      if (++i >= json.size()) return false;
      if (json[i] != '"' && json[i] != '\\' && json[i] != '/') return false;
      c = json[i];
    }
    out->push_back(c);
  }
  return false;
}

std::string resolve(const std::string& base_file, const std::string& path) {
  if (path.empty() || path[0] == '/') return path;
  size_t slash = base_file.rfind('/');
  return slash == std::string::npos ? path : base_file.substr(0, slash + 1) + path;
}

}  // namespace

bool load_config(const std::string& path, Config* config, std::string* error) {
  std::ifstream file(path);
  if (!file) {
    *error = "cannot read " + path;
    return false;
  }
  std::string line, credentials;
  int number = 0;
  while (std::getline(file, line)) {
    ++number;
    std::string text = trim(line);
    if (text.empty() || text[0] == '#') continue;
    size_t eq = text.find('=');
    if (eq == std::string::npos) {
      *error = path + ":" + std::to_string(number) + ": expected key = value";
      return false;
    }
    std::string key = trim(std::string_view(text).substr(0, eq));
    std::string value = trim(std::string_view(text).substr(eq + 1));
    if (key == "character") config->character = value;
    else if (key == "account") config->account = value;
    else if (key == "password") config->password = value;
    else if (key == "realm") config->realm = value;
    else if (key == "auth_host") config->auth_host = value;
    else if (key == "auth_port") config->auth_port = static_cast<uint16_t>(atoi(value.c_str()));
    else if (key == "runtime_dir") config->runtime_dir = value;
    else if (key == "brain") config->brain = value;
    else if (key == "heartbeat_ms") config->heartbeat_ms = static_cast<uint32_t>(atoi(value.c_str()));
    else if (key == "brain_interval_ms") config->brain_interval_ms = static_cast<uint32_t>(atoi(value.c_str()));
    else if (key == "bar") {
      config->bar.clear();
      const char* p = value.c_str();
      char* end = nullptr;
      for (unsigned long id = strtoul(p, &end, 10); end != p; p = end, id = strtoul(p, &end, 10))
        config->bar.push_back(static_cast<uint32_t>(id));
    }
    else if (key == "dbc_dir") config->dbc_dir = resolve(path, value);
    else if (key == "nav_dir") config->nav_dir = resolve(path, value);
    else if (key == "credentials") credentials = resolve(path, value);
    else {
      *error = path + ":" + std::to_string(number) + ": unknown key '" + key + "'";
      return false;
    }
  }
  if (!credentials.empty()) {
    std::ifstream json_file(credentials);
    std::stringstream json;
    json << json_file.rdbuf();
    if (!json_file || !json_string(json.str(), "username", &config->account) ||
        !json_string(json.str(), "password", &config->password)) {
      *error = "cannot read username and password from " + credentials;
      return false;
    }
  }
  if (config->account.empty() || config->password.empty()) {
    *error = path + ": account and password (or credentials) are required";
    return false;
  }
  if (config->auth_port == 0) {
    *error = path + ": invalid auth_port";
    return false;
  }
  return true;
}

}  // namespace wb
