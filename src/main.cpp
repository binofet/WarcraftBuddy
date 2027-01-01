// wb — one World of Warcraft 3.3.5a character as a small native process.
#include <dirent.h>
#include <signal.h>
#include <sys/epoll.h>
#include <sys/signalfd.h>
#include <unistd.h>

#include <algorithm>
#include <atomic>
#include <chrono>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <memory>
#include <string>
#include <thread>
#include <vector>

#include "base/log.h"
#include "base/loop.h"
#include "bus/bus.h"
#include "bus/relay.h"
#include "net/way.h"
#include "game/character.h"
#include "game/config.h"
#include "data/transports.h"
#include "nav/nav.h"
#include "nav/vmap.h"
#include "spectator/spectator.h"

using namespace wb;

namespace {

int usage() {
  fputs("usage:\n"
        "  wb run <config>...        play each configured character (one loop, one thread)\n"
        "  wb chars <config>         list the characters on the configured account\n"
        "  wb create <config> <name> <race> <class> [male|female]\n"
        "                            create a character (one request, with readback)\n"
        "  wb ps                     list running characters\n"
        "  wb discover               one JSON line per character for a spectator director\n"
        "  wb way [port ...]         carry TCP connections between two machines in one compressed stream\n"
        "  wb relay                  join the characters of two machines: one on each, their pipes tied together\n"
        "  wb watch <character> [seconds]\n"
        "                            print the character's spectator stream as text\n"
        "  wb dump <recording> [-q]  print a spectator recording, or just its summary\n"
         "  wb route <map> <x y z> <x y z>\n                            an offline route between two points (needs WB_NAV_DIR)\n"
        "  wb outdoors <map> <x y z>  would the server call that spot outdoors? (needs WB_NAV_DIR, WB_DBC_DIR)\n"
        "  wb sight <map> <x y z> <x y z>\n                            is the line between two points clear of buildings? (needs WB_NAV_DIR)\n"
        "  wb sights <map>           the same for each stdin line \"x y z x y z\" (two players' feet): 1, 0 or ?\n"
        "  wb transport <entry> [path_ms]\n"
        "                            a boat or zeppelin's loop, its stops and where it is at a time\n"
        "                            (needs WB_DBC_DIR and the tools/transports.py index)\n"
        "  wb ctl <character> <command...>\n"
        "                            status | world | near | outdoors | sight | goto | path | approach | stop |\n"
        "                            face | cast | presses | spells | auras | combat | attack | peers |\n"
        "                            say | party | whisper | tell | quit\n"
        "options: -v (debug log)   environment: WB_RUNTIME_DIR\n",
        stderr);
  return 2;
}

struct CreateArgs {
  std::string name;
  uint8_t race = 0, cls = 0, gender = 0;
};

// Matches "nightelf", "Night Elf", "death-knight" and the like.
uint8_t lookup(const char* (*name_of)(uint8_t), const std::string& wanted) {
  auto fold = [](std::string_view s) {
    std::string out;
    for (char c : s)
      if (c != ' ' && c != '-' && c != '_') out.push_back(static_cast<char>(tolower(c)));
    return out;
  };
  for (uint8_t id = 1; id < 12; ++id)
    if (fold(name_of(id)) == fold(wanted) && fold(wanted) != "?") return id;
  return 0;
}

int run(const std::vector<std::string>& paths, bool list_only, const CreateArgs* create = nullptr) {
  Loop loop;
  std::vector<std::unique_ptr<Character>> characters;
  size_t running = 0;
  for (const std::string& path : paths) {
    Config config;
    std::string error;
    if (!load_config(path, &config, &error)) {
      fprintf(stderr, "wb: %s\n", error.c_str());
      return 1;
    }
    if (create) config.character = create->name;
    auto character = std::make_unique<Character>(loop, std::move(config));
    character->set_list_only(list_only);
    if (create) character->set_create(create->race, create->cls, create->gender);
    character->on_stopped([&] {
      if (--running == 0) loop.stop();
    });
    if (!character->start(&error)) {
      fprintf(stderr, "wb: %s\n", error.c_str());
      return 1;
    }
    ++running;
    characters.push_back(std::move(character));
  }

  // Signals arrive as ordinary loop events. The first asks every character
  // to log out cleanly; a second one stops waiting.
  sigset_t mask;
  sigemptyset(&mask);
  sigaddset(&mask, SIGINT);
  sigaddset(&mask, SIGTERM);
  sigprocmask(SIG_BLOCK, &mask, nullptr);
  signal(SIGPIPE, SIG_IGN);
  int sfd = signalfd(-1, &mask, SFD_NONBLOCK | SFD_CLOEXEC);
  bool asked = false;
  loop.add(sfd, EPOLLIN, [&](uint32_t) {
    signalfd_siginfo info;
    while (read(sfd, &info, sizeof info) == sizeof info)
      fprintf(stderr, "wb: asked to end by signal %u from process %u\n", info.ssi_signo, info.ssi_pid);
    if (asked) return loop.stop();
    asked = true;
    for (auto& character : characters) character->stop();
  });

  loop.run();
  fprintf(stderr, "wb: ending: %s, %d of %zu still running\n", asked ? "as asked" : "nobody asked", running, characters.size());
  close(sfd);

  int rc = 0;
  for (auto& character : characters) {
    if (character->failed()) rc = 1;
    if (create) printf("%s\n", character->create_result().c_str());
    if (!list_only || character->failed()) continue;
    for (const CharacterSummary& c : character->roster())
      printf("%-12s level %-2u %-9s %-12s map %-4u guid %llu\n", c.name.c_str(), c.level,
             race_name(c.race), class_name(c.cls), c.map, static_cast<unsigned long long>(c.guid));
  }
  return rc;
}

int ctl(const std::string& character, const std::string& command) {
  std::string reply, error;
  std::string path = bus::socket_path(bus::default_runtime_dir(), character);
  if (!bus_ctl(path, command, 3000, &reply, &error)) {
    fprintf(stderr, "wb: %s: %s\n", character.c_str(), error.c_str());
    return 1;
  }
  fputs(reply.c_str(), stdout);
  return 0;
}

std::string field(const std::string& status, const std::string& key) {
  size_t at = status.find(key + "=");
  if (at == std::string::npos || (at != 0 && status[at - 1] != '\n')) return "-";
  at += key.size() + 1;
  return status.substr(at, status.find('\n', at) - at);
}

// Every running character's reply to one command, asked 32 at a time: one
// after another took over a minute with 2,000 characters on a busy machine.
std::vector<std::string> ask_all(const std::string& command) {
  std::string dir_path = bus::default_runtime_dir();
  std::vector<std::string> names;
  if (DIR* dir = opendir(dir_path.c_str())) {
    while (dirent* entry = readdir(dir)) {
      std::string name = entry->d_name;
      if (name.size() > 5 && name.compare(name.size() - 5, 5, ".sock") == 0) names.push_back(name);
    }
    closedir(dir);
  }
  std::vector<std::string> replies(names.size());
  std::atomic<size_t> next{0};
  std::vector<std::thread> workers;
  for (size_t w = 0; w < std::min<size_t>(32, names.size()); ++w)
    workers.emplace_back([&] {
      for (size_t i = next++; i < names.size(); i = next++) {
        std::string reply, error;
        if (bus_ctl(dir_path + "/" + names[i], command, 1000, &reply, &error)) replies[i] = std::move(reply);
      }
    });
  for (std::thread& t : workers) t.join();
  return replies;
}

int ps() {
  printf("%-14s %-15s %-5s %-13s %-6s %-8s %s\n", "CHARACTER", "STATE", "LEVEL", "CLASS", "MAP",
         "RSS_KB", "LATENCY_MS");
  for (const std::string& reply : ask_all("status")) {
    if (reply.empty()) continue;
    printf("%-14s %-15s %-5s %-13s %-6s %-8s %s\n", field(reply, "character").c_str(),
           field(reply, "state").c_str(), field(reply, "level").c_str(),
           field(reply, "class").c_str(), field(reply, "map").c_str(),
           field(reply, "rss_kb").c_str(), field(reply, "latency_ms").c_str());
  }
  return 0;
}

// One JSON object per running character, a line each: what a spectator
// director needs to pick cameras. Numbers stay numbers; the rest are strings.
int discover() {
  std::vector<std::string> replies = ask_all("discover");
  for (const std::string& reply : replies) {
    if (reply.empty()) continue;
    std::string out = "{";
    size_t at = 0;
    while (at < reply.size()) {
      size_t end = reply.find('\n', at);
      if (end == std::string::npos) end = reply.size();
      std::string line = reply.substr(at, end - at);
      at = end + 1;
      size_t eq = line.find('=');
      if (eq == std::string::npos) continue;
      std::string key = line.substr(0, eq), value = line.substr(eq + 1);
      bool number = !value.empty() && key != "group_members" && key != "position" && key != "owner_position" && key != "session" &&
                    value.find_first_not_of("-0123456789.") == std::string::npos;
      std::string quoted;
      for (char c : value) {
        if (c == '"' || c == '\\') quoted += '\\';
        quoted += c;
      }
      if (key == "group_members" || key == "position" || key == "owner_position") {
        for (char& c : quoted)
          if (c == ' ') c = ',';
        quoted = "[" + quoted + "]";
        number = true;
      }
      out += (out.size() > 1 ? "," : "") + ("\"" + key + "\":") + (number ? quoted : "\"" + quoted + "\"");
    }
    printf("%s}\n", out.c_str());
  }
  return 0;
}

}  // namespace

// Prints a character's spectator stream as text until interrupted or for
// `seconds`. Also the smallest example of a consumer.
static int watch(const std::string& character, int seconds) {
  std::string dir = bus::default_runtime_dir();
  std::string target = bus::socket_path(dir, character);
  Loop loop;
  Bus socket(loop);
  SpectatorMirror mirror;
  std::string error;
  bool ok = socket.open(dir + "/spectators", strf("watch-%d", getpid()),
                        [&](const bus::Message& m, const sockaddr_un&, socklen_t) {
                          if (m.kind != bus::kSpectate) return;
                          std::string text;
                          if (!mirror.apply(m.body, &text)) text = "malformed batch\n";
                          fputs(text.c_str(), stdout);
                          fflush(stdout);
                        },
                        &error);
  if (!ok) return fprintf(stderr, "wb: %s\n", error.c_str()), 1;
  std::string reply;
  if (!bus_ctl(target, "spectate on " + socket.path(), 2000, &reply, &error))
    return fprintf(stderr, "wb: %s: %s\n", character.c_str(), error.c_str()), 1;
  // SIGINT and SIGTERM end the watch cleanly.
  sigset_t mask;
  sigemptyset(&mask);
  sigaddset(&mask, SIGINT);
  sigaddset(&mask, SIGTERM);
  sigprocmask(SIG_BLOCK, &mask, nullptr);
  int sfd = signalfd(-1, &mask, SFD_NONBLOCK | SFD_CLOEXEC);
  loop.add(sfd, EPOLLIN, [&](uint32_t) { loop.stop(); });
  if (seconds > 0) loop.after(static_cast<uint64_t>(seconds) * 1000, [&] { loop.stop(); });
  loop.run();
  bus_ctl(target, "spectate off " + socket.path(), 2000, &reply, &error);
  std::string path = socket.path();
  socket.close();
  unlink(path.c_str());
  close(sfd);
  fprintf(stderr, "watched %zu entities, %llu records, %llu lost batches%s\n", mirror.entities().size(),
          static_cast<unsigned long long>(mirror.records()),
          static_cast<unsigned long long>(mirror.gaps()), mirror.synced() ? "" : " (never synced)");
  return 0;
}

// Prints a recording made with `wb ctl <name> spectate record <file>`.
static int dump(const std::string& file, bool quiet) {
  FILE* f = fopen(file.c_str(), "rb");
  if (!f) return perror(file.c_str()), 1;
  char magic[8];
  if (fread(magic, 1, 8, f) != 8 || memcmp(magic, spectate::kFileMagic, 8) != 0)
    return fprintf(stderr, "wb: %s is not a wb recording\n", file.c_str()), fclose(f), 1;
  SpectatorMirror mirror;
  Bytes batch;
  uint32_t length = 0;
  uint64_t batches = 0, first_ms = 0;
  while (fread(&length, 4, 1, f) == 1 && length <= bus::kMaxDatagram) {
    batch.resize(length);
    if (fread(batch.data(), 1, length, f) != length) break;
    std::string text;
    if (!mirror.apply(batch, quiet ? nullptr : &text)) {
      fprintf(stderr, "wb: malformed batch %llu\n", static_cast<unsigned long long>(batches));
      break;
    }
    if (!first_ms) first_ms = mirror.now_ms();
    fputs(text.c_str(), stdout);
    ++batches;
  }
  fclose(f);
  printf("%llu batches, %llu records, %.1f s, %zu entities at the end, %llu gaps\n",
         static_cast<unsigned long long>(batches), static_cast<unsigned long long>(mirror.records()),
         static_cast<double>(mirror.now_ms() - first_ms) / 1000.0, mirror.entities().size(),
         static_cast<unsigned long long>(mirror.gaps()));
  return 0;
}

int main(int argc, char** argv) {
  std::vector<std::string> args;
  for (int i = 1; i < argc; ++i) {
    if (strcmp(argv[i], "-v") == 0) set_log_level(LogLevel::debug);
    else args.emplace_back(argv[i]);
  }
  if (args.empty()) return usage();
  const std::string verb = args[0];
  args.erase(args.begin());
  if (verb == "run" && !args.empty()) return run(args, false);
  if (verb == "chars" && args.size() == 1) return run(args, true);
  if (verb == "create" && (args.size() == 4 || args.size() == 5)) {
    CreateArgs create;
    create.name = args[1];
    create.race = lookup(race_name, args[2]);
    create.cls = lookup(class_name, args[3]);
    create.gender = args.size() == 5 && args[4] == "female" ? 1 : 0;
    if (!create.race || !create.cls || (args.size() == 5 && args[4] != "male" && args[4] != "female")) {
      fputs("wb: unknown race, class or gender\n", stderr);
      return 2;
    }
    return run({args[0]}, false, &create);
  }
  if (verb == "ps" && args.empty()) return ps();
  if (verb == "discover" && args.empty()) return discover();
  if (verb == "way") {
    std::vector<uint16_t> ports;
    for (const auto& a : args) ports.push_back(static_cast<uint16_t>(atoi(std::string(a).c_str())));
    return way(ports);
  }
  if (verb == "relay" && args.empty()) return relay(bus::default_runtime_dir());
  if (verb == "watch" && (args.size() == 1 || args.size() == 2))
    return watch(args[0], args.size() == 2 ? atoi(args[1].c_str()) : 0);
  if (verb == "dump" && (args.size() == 1 || (args.size() == 2 && args[1] == "-q")))
    return dump(args[0], args.size() == 2);
  if (verb == "route" && args.size() == 7) {
    // route <map> <x y z> <x y z>: an offline route between any two points (WB_NAV_DIR), no character needed.
    const char* dir = getenv("WB_NAV_DIR");
    if (!dir) { fprintf(stderr, "set WB_NAV_DIR to the mmaps directory\n"); return 1; }
    wb::NavMap nav(dir, static_cast<uint32_t>(atoi(args[0].c_str())));
    if (!nav.ok()) { fprintf(stderr, "%s\n", nav.error().c_str()); return 1; }
    auto f = [&](size_t i) { return static_cast<float>(atof(args[i].c_str())); };
    wb::Vec3 from{f(1), f(2), f(3)}, to{f(4), f(5), f(6)};
    wb::NavMap::Path path;
    std::string error;
    if (!nav.find_path(from, to, &path, &error)) { printf("no route: %s\n", error.c_str()); return 2; }
    const wb::Vec3& end = path.points.back();
    printf("%s: %.1f yd, %zu points, ends at %.1f %.1f %.1f (%.1f yd from the goal)\n", path.partial ? "partial" : path.second ? "ok by the second map" : "ok",
           path.length, path.points.size(), end.x, end.y, end.z,
           std::sqrt((end.x - to.x) * (end.x - to.x) + (end.y - to.y) * (end.y - to.y) + (end.z - to.z) * (end.z - to.z)));
    for (const wb::Vec3& q : path.points) printf("  %.1f %.1f %.1f\n", q.x, q.y, q.z);
    wb::Vec3 on = from;   // Where a body at the start would be put on the ground.
    if (nav.ground(&on, 3.0f)) printf("ground at the start: %.1f\n", on.z);
    return 0;
  }
  if (verb == "outdoors" && args.size() == 4) {
    // outdoors <map> <x y z>: the server's inside/outside answer for a spot, from its own vmaps; no character needed.
    const char* dir = getenv("WB_NAV_DIR");
    const char* dbc = getenv("WB_DBC_DIR");
    if (!dir) { fprintf(stderr, "set WB_NAV_DIR to the mmaps directory\n"); return 1; }
    auto f = [&](size_t i) { return static_cast<float>(atof(args[i].c_str())); };
    wb::OutdoorsInfo info;
    using Clock = std::chrono::steady_clock;
    auto micros = [](Clock::time_point a, Clock::time_point b) {
      return static_cast<double>(std::chrono::duration_cast<std::chrono::nanoseconds>(b - a).count()) / 1000.0;
    };
    auto t0 = Clock::now();
    wb::outdoors(std::string(dir) + "/..", dbc ? dbc : std::string(dir) + "/../dbc", static_cast<uint32_t>(atoi(args[0].c_str())),
                 f(1), f(2), f(3), nullptr, &info);
    auto t1 = Clock::now();
    for (int i = 0; i < 1000; ++i)
      wb::outdoors(std::string(dir) + "/..", dbc ? dbc : std::string(dir) + "/../dbc", static_cast<uint32_t>(atoi(args[0].c_str())),
                   f(1), f(2), f(3), nullptr, nullptr);
    auto t2 = Clock::now();
    printf("%s\n(first query %.0f us, then %.2f us each)\n", wb::outdoors_text(info).c_str(), micros(t0, t1), micros(t1, t2) / 1000.0);
    return info.known ? 0 : 2;
  }
  if (verb == "sight" && args.size() == 7) {
    // sight <map> <x y z> <x y z>: the server's line of sight between two points as given (no heights added).
    const char* dir = getenv("WB_NAV_DIR");
    if (!dir) { fprintf(stderr, "set WB_NAV_DIR to the mmaps directory\n"); return 1; }
    auto f = [&](size_t i) { return static_cast<float>(atof(args[i].c_str())); };
    float from[3] = {f(1), f(2), f(3)}, to[3] = {f(4), f(5), f(6)};
    uint32_t map = static_cast<uint32_t>(atoi(args[0].c_str()));
    wb::SightInfo info;
    using Clock = std::chrono::steady_clock;
    auto micros = [](Clock::time_point a, Clock::time_point b) {
      return static_cast<double>(std::chrono::duration_cast<std::chrono::nanoseconds>(b - a).count()) / 1000.0;
    };
    auto t0 = Clock::now();
    wb::sight(std::string(dir) + "/..", map, from, to, nullptr, &info);
    auto t1 = Clock::now();
    for (int i = 0; i < 1000; ++i) wb::sight(std::string(dir) + "/..", map, from, to, nullptr, nullptr);
    auto t2 = Clock::now();
    printf("%s\n(first query %.0f us, then %.2f us each)\n", wb::sight_text(info).c_str(), micros(t0, t1), micros(t1, t2) / 1000.0);
    return info.known ? 0 : 2;
  }
  if (verb == "sights" && args.size() == 1) {
    // sights <map>: for each stdin line "x y z x y z" (two players' feet), one output line: 1 in sight, 0 not, ? unknown.
    // Both bodies are given a player's default height, for labelling recordings offline.
    const char* dir = getenv("WB_NAV_DIR");
    if (!dir) { fprintf(stderr, "set WB_NAV_DIR to the mmaps directory\n"); return 1; }
    uint32_t map = static_cast<uint32_t>(atoi(args[0].c_str()));
    std::string data = std::string(dir) + "/..";
    char line[256];
    while (fgets(line, sizeof line, stdin)) {
      wb::SightBody us, them;
      us.player = them.player = true;
      us.height = them.height = 2.03128f;
      if (sscanf(line, "%f %f %f %f %f %f", &us.x, &us.y, &us.z, &them.x, &them.y, &them.z) != 6) {
        fputs("?\n", stdout);
        continue;
      }
      float from[3], to[3];
      wb::sight_line(us, them, from, to);
      bool known = false;
      bool clear = wb::sight(data, map, from, to, &known);
      fputs(!known ? "?\n" : clear ? "1\n" : "0\n", stdout);
    }
    return 0;
  }
  if (verb == "transport" && (args.size() == 1 || args.size() == 2)) {
    // transport <entry> [path_ms]: a scheduled transport's loop from the client's own files, no character needed.
    const wb::Transports* transports = wb::Transports::get();
    if (!transports) {
      fprintf(stderr, "set WB_DBC_DIR to the dbc directory and build the index with tools/transports.py\n");
      return 1;
    }
    const wb::TransportPath* path = transports->path(static_cast<uint32_t>(strtoul(args[0].c_str(), nullptr, 10)));
    if (!path) {
      fprintf(stderr, "no such transport; the index has:\n");
      for (const wb::TransportPath& p : transports->all()) fprintf(stderr, "  %u  %s\n", p.tmpl.entry, p.tmpl.name.c_str());
      return 2;
    }
    printf("%u %s: taxi path %u, speed %u, acceleration %u, period %u ms, %s%s\n", path->tmpl.entry,
           path->tmpl.name.c_str(), path->tmpl.taxi_path, path->tmpl.move_speed, path->tmpl.accel_rate, path->period_ms,
           path->changes_map ? "changes map" : "one map", path->tmpl.can_be_stopped ? ", a script can stop it" : "");
    for (const wb::TransportStop& stop : path->stops)
      printf("stop: map %u at %.1f %.1f %.1f facing %.2f, arrives %u ms, departs %u ms\n", stop.map, stop.pos.x,
             stop.pos.y, stop.pos.z, stop.orientation, stop.arrive_ms, stop.depart_ms);
    if (args.size() == 2) {
      uint32_t map = 0, ms = static_cast<uint32_t>(strtoul(args[1].c_str(), nullptr, 10));
      float facing = 0;
      bool moving = false;
      wb::Vec3 at = path->at(ms, &map, &facing, &moving);
      printf("at %u ms: map %u at %.1f %.1f %.1f facing %.2f, %s\n", path->period_ms ? ms % path->period_ms : 0, map,
             at.x, at.y, at.z, facing, moving ? "moving" : "waiting");
    }
    return 0;
  }
  if (verb == "ctl" && args.size() >= 2) {
    std::string command;
    for (size_t i = 1; i < args.size(); ++i) command += (i > 1 ? " " : "") + args[i];
    return ctl(args[0], command);
  }
  return usage();
}
