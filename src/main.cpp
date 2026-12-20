// wb — one World of Warcraft 3.3.5a character as a small native process.
#include <dirent.h>
#include <signal.h>
#include <sys/epoll.h>
#include <sys/signalfd.h>
#include <unistd.h>

#include <cstdio>
#include <cstring>
#include <memory>
#include <string>
#include <vector>

#include "base/log.h"
#include "base/loop.h"
#include "bus/bus.h"
#include "game/character.h"
#include "game/config.h"

using namespace wb;

namespace {

int usage() {
  fputs("usage:\n"
        "  wb run <config>...        play each configured character (one loop, one thread)\n"
        "  wb chars <config>         list the characters on the configured account\n"
        "  wb create <config> <name> <race> <class> [male|female]\n"
        "                            create a character (one request, with readback)\n"
        "  wb ps                     list running characters\n"
        "  wb ctl <character> <command...>\n"
        "                            status | world | near | goto | path | approach | stop | face |\n"
        "                            cast | presses | spells | auras | combat | attack | peers |\n"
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
    while (read(sfd, &info, sizeof info) == sizeof info) {
    }
    if (asked) return loop.stop();
    asked = true;
    for (auto& character : characters) character->stop();
  });

  loop.run();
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

int ps() {
  std::string dir_path = bus::default_runtime_dir();
  DIR* dir = opendir(dir_path.c_str());
  if (!dir) return 0;
  printf("%-14s %-15s %-5s %-13s %-6s %-8s %s\n", "CHARACTER", "STATE", "LEVEL", "CLASS", "MAP",
         "RSS_KB", "LATENCY_MS");
  while (dirent* entry = readdir(dir)) {
    std::string name = entry->d_name;
    if (name.size() <= 5 || name.compare(name.size() - 5, 5, ".sock") != 0) continue;
    std::string reply, error;
    if (!bus_ctl(dir_path + "/" + name, "status", 1000, &reply, &error)) continue;
    printf("%-14s %-15s %-5s %-13s %-6s %-8s %s\n", field(reply, "character").c_str(),
           field(reply, "state").c_str(), field(reply, "level").c_str(),
           field(reply, "class").c_str(), field(reply, "map").c_str(),
           field(reply, "rss_kb").c_str(), field(reply, "latency_ms").c_str());
  }
  closedir(dir);
  return 0;
}

}  // namespace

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
  if (verb == "ctl" && args.size() >= 2) {
    std::string command;
    for (size_t i = 1; i < args.size(); ++i) command += (i > 1 ? " " : "") + args[i];
    return ctl(args[0], command);
  }
  return usage();
}
