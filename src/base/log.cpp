#include "base/log.h"

#include <sys/stat.h>

#include <cstdarg>
#include <cstdio>
#include <ctime>
#include <mutex>

#include "base/disk.h"

namespace wb {
namespace {
LogLevel g_level = LogLevel::info;

// A log in a file is written by the disk's thread, a terminal or a pipe at once as ever.
bool in_a_file() {
  static const bool file = [] {
    struct stat st {};
    return fstat(2, &st) == 0 && S_ISREG(st.st_mode);
  }();
  return file;
}
}  // namespace

void set_log_level(LogLevel level) { g_level = level; }
LogLevel log_level() { return g_level; }

void logf(LogLevel level, const std::string& who, const char* fmt, ...) {
  if (level < g_level) return;
  static const char* const names[] = {"DBG", "INF", "WRN", "ERR"};
  timespec ts{};
  clock_gettime(CLOCK_REALTIME, &ts);
  tm local{};
  localtime_r(&ts.tv_sec, &local);
  // Logs are appended across days and lines carry only a time: say the date at the first line of
  // each day (and of each process), in the ordinary line shape so readers need no change.
  static std::mutex lock;   // The disk's thread logs too.
  static int said_day = -1;
  std::string out;
  {
    std::lock_guard<std::mutex> hold(lock);
    if (said_day != local.tm_yday) {
      said_day = local.tm_yday;
      out = strf("%02d:%02d:%02d.%03ld INF date %04d-%02d-%02d\n", local.tm_hour, local.tm_min,
                 local.tm_sec, ts.tv_nsec / 1000000, local.tm_year + 1900, local.tm_mon + 1, local.tm_mday);
    }
  }
  char line[1024];
  int n = snprintf(line, sizeof line, "%02d:%02d:%02d.%03ld %s %s%s", local.tm_hour, local.tm_min,
                   local.tm_sec, ts.tv_nsec / 1000000, names[static_cast<int>(level)], who.c_str(),
                   who.empty() ? "" : ": ");
  va_list ap;
  va_start(ap, fmt);
  if (n > 0 && n < static_cast<int>(sizeof line))
    vsnprintf(line + n, sizeof line - static_cast<size_t>(n), fmt, ap);
  va_end(ap);
  out += line;
  out += '\n';
  if (in_a_file()) Disk::get().log(std::move(out));
  else fputs(out.c_str(), stderr);
}

std::string strf(const char* fmt, ...) {
  char buf[512];
  va_list ap;
  va_start(ap, fmt);
  int n = vsnprintf(buf, sizeof buf, fmt, ap);
  va_end(ap);
  if (n < 0) return {};
  if (static_cast<size_t>(n) < sizeof buf) return std::string(buf, static_cast<size_t>(n));
  std::string out(static_cast<size_t>(n), '\0');
  va_start(ap, fmt);
  vsnprintf(out.data(), out.size() + 1, fmt, ap);
  va_end(ap);
  return out;
}

}  // namespace wb
