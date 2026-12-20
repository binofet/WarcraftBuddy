#pragma once
#include <string>

namespace wb {

enum class LogLevel { debug, info, warn, error };

void set_log_level(LogLevel level);
LogLevel log_level();

// `who` tags the line with the character it concerns ("" for the process).
void logf(LogLevel level, const std::string& who, const char* fmt, ...)
    __attribute__((format(printf, 3, 4)));

std::string strf(const char* fmt, ...) __attribute__((format(printf, 1, 2)));

}  // namespace wb

#define WB_DEBUG(who, ...)                                    \
  do {                                                        \
    if (::wb::log_level() <= ::wb::LogLevel::debug)           \
      ::wb::logf(::wb::LogLevel::debug, who, __VA_ARGS__);    \
  } while (0)
#define WB_INFO(who, ...) ::wb::logf(::wb::LogLevel::info, who, __VA_ARGS__)
#define WB_WARN(who, ...) ::wb::logf(::wb::LogLevel::warn, who, __VA_ARGS__)
#define WB_ERROR(who, ...) ::wb::logf(::wb::LogLevel::error, who, __VA_ARGS__)
