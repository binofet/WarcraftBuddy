#include "brain/policy_files.h"

#include <dirent.h>
#include <sys/stat.h>
#include <time.h>

#include <cstdio>
#include <cstdlib>

#include "base/log.h"
#include "crypto/crypto.h"

namespace wb {
namespace {

std::string short_sha1(const std::string& text) {
  Sha1Digest digest = sha1({ByteView{reinterpret_cast<const uint8_t*>(text.data()), text.size()}});
  return to_hex({digest.data(), 6});
}

int64_t ns(const timespec& t) { return static_cast<int64_t>(t.tv_sec) * 1'000'000'000 + t.tv_nsec; }

// The clock the kernel stamps files with. It stands still for a tick: a file written twice in one tick keeps its
// stamp, so a stamp is only trusted once this clock has passed it.
int64_t file_clock_ns() {
  timespec t{};
  clock_gettime(CLOCK_REALTIME_COARSE, &t);
  return ns(t);
}

bool is_lua(const std::string& name) { return name.size() > 4 && name.compare(name.size() - 4, 4, ".lua") == 0; }

// The names in a folder; true when a Lua file is among them.
bool names_in(const std::string& folder, std::vector<std::string>* out) {
  out->clear();
  DIR* d = opendir(folder.c_str());
  if (!d) return false;
  bool lua = false;
  while (const dirent* e = readdir(d)) {
    std::string name = e->d_name;
    if (name == "." || name == "..") continue;
    lua = lua || is_lua(name);
    out->push_back(std::move(name));
  }
  closedir(d);
  return lua;
}

bool read_text(const std::string& path, std::string* out) {
  FILE* f = fopen(path.c_str(), "rb");
  if (!f) return false;
  char buffer[8192];
  out->clear();
  while (size_t n = fread(buffer, 1, sizeof(buffer), f)) out->append(buffer, n);
  bool ok = !ferror(f);
  fclose(f);
  return ok;
}

}  // namespace

std::map<std::string, PolicyFiles::Known>& PolicyFiles::known() {
  static std::map<std::string, Known> all;   // Policies load on the one loop thread.
  return all;
}

void PolicyFiles::list(const std::string& folder, const std::string& own, Listing* out) {
  std::vector<std::string> names;
  if (!names_in(folder, &names)) return;
  for (const std::string& name : names) {
    std::string path = folder + "/" + name;
    struct stat st {};
    if (stat(path.c_str(), &st) != 0) continue;
    if (S_ISDIR(st.st_mode)) {
      // _agent/ holds single characters' own copies: only its own policy reads it.
      bool ours = own == path || own.compare(0, path.size() + 1, path + "/") == 0;
      struct stat link {};
      if (ours || (name[0] != '.' && name[0] != '_' && lstat(path.c_str(), &link) == 0 && !S_ISLNK(link.st_mode)))
        list(path, own, out);
    } else if (is_lua(name)) {
      (*out)[path] = Stamp{ns(st.st_mtim), ns(st.st_ctim), static_cast<uint64_t>(st.st_size), static_cast<uint64_t>(st.st_ino)};
    }
  }
}

PolicyFiles PolicyFiles::read(const std::string& dir) {
  PolicyFiles out;
  char* real = realpath(dir.c_str(), nullptr);
  out.own_ = real ? real : dir;
  free(real);
  out.levels_ = {out.own_};
  for (int up = 1; up <= 2; ++up) {
    const std::string& below = out.levels_.back();
    size_t slash = below.rfind('/');
    std::vector<std::string> names;
    if (slash == std::string::npos || slash == 0 || !names_in(below.substr(0, slash), &names)) break;
    out.levels_.push_back(below.substr(0, slash));
  }
  const std::string root = out.levels_.back();
  list(root, out.own_, &out.listing_);
  for (int pass = 1;; ++pass) {
    out.files_.clear();
    const int64_t started = file_clock_ns();
    for (const auto& [path, stamp] : out.listing_) {
      Known& k = known()[path];
      std::shared_ptr<const Text> text = k.text.lock();
      if (!text || !(k.stamp == stamp) || stamp.ctime_ns >= k.read_ns) {
        auto fresh = std::make_shared<Text>();
        if (!read_text(path, &fresh->text)) continue;   // Gone again: the next listing says so.
        fresh->sha1 = short_sha1(fresh->text);
        k = Known{stamp, started, fresh};
        text = fresh;
      }
      out.files_[path] = text;
    }
    // Nothing may have changed from before the first file was read until after the last.
    Listing after;
    list(root, out.own_, &after);
    const int64_t ended = file_clock_ns();
    bool settled = true;   // A stamp from the future (the clock was set back) is no reason to wait.
    for (const auto& [path, stamp] : after) settled = settled && (stamp.ctime_ns < started || stamp.ctime_ns > ended);
    if (after == out.listing_ && settled) {
      if (pass > 1) WB_INFO("policy", "%s changed while it was read: %d passes", root.c_str(), pass);
      break;
    }
    out.listing_ = std::move(after);
  }
  std::string all;
  for (const auto& [path, text] : out.files_) all += path.substr(root.size()) + " " + text->sha1 + "\n";
  if (!all.empty()) out.sha1_ = short_sha1(all);
  return out;
}

const std::string* PolicyFiles::find(const std::string& name, int up) const {
  if (up < 0 || static_cast<size_t>(up) >= levels_.size()) return nullptr;
  auto it = files_.find(levels_[static_cast<size_t>(up)] + "/" + name + ".lua");
  return it == files_.end() ? nullptr : &it->second->text;
}

size_t PolicyFiles::changed_on_disk() const {
  if (levels_.empty()) return 0;
  Listing now;
  list(levels_.back(), own_, &now);
  size_t changed = 0;
  for (const auto& [path, stamp] : now) {
    auto it = listing_.find(path);
    changed += it == listing_.end() || !(it->second == stamp);
  }
  for (const auto& [path, stamp] : listing_) changed += !now.contains(path);
  return changed;
}

}  // namespace wb
