// Single-threaded epoll reactor with timers. Everything in wb runs on one
// Loop: sockets, timers, the peer bus and (later) the Lua policy tick. A
// process sleeps in epoll_wait until the next packet or deadline, so an idle
// character costs no CPU at all.
#pragma once
#include <mutex>
#include <vector>
#include <cstdint>
#include <functional>
#include <map>
#include <unordered_map>

namespace wb {

class Loop {
 public:
  using FdHandler = std::function<void(uint32_t epoll_events)>;
  using TimerId = uint64_t;

  Loop();
  ~Loop();
  Loop(const Loop&) = delete;
  Loop& operator=(const Loop&) = delete;

  // One handler per fd. A handler may remove any fd, including its own.
  void add(int fd, uint32_t events, FdHandler handler);
  void modify(int fd, uint32_t events);
  void remove(int fd);

  // Timers fire once unless `repeat_ms` is nonzero. Cancelling an unknown or
  // already-fired id is a no-op, so owners can cancel unconditionally.
  TimerId after(uint64_t delay_ms, std::function<void()> fn, uint64_t repeat_ms = 0);
  void cancel(TimerId id);

  // The one call that is safe from another thread: runs `fn` on the loop's
  // thread, soon. Used to hand a worker's result back.
  void post(std::function<void()> fn);

  void run();
  void stop() { running_ = false; }

  // Monotonic milliseconds, refreshed once per wakeup.
  uint64_t now_ms() const { return now_ms_; }
  static uint64_t clock_ms();

 private:
  struct Watch {
    uint32_t generation;
    FdHandler handler;
  };
  struct Timer {
    TimerId id;
    uint64_t repeat_ms;
    std::function<void()> fn;
  };
  void run_timers();

  void run_posted();

  int epfd_ = -1;
  int wake_fd_ = -1;
  std::mutex posted_lock_;
  std::vector<std::function<void()>> posted_;
  bool running_ = false;
  uint64_t now_ms_ = 0;
  uint32_t next_generation_ = 1;
  TimerId next_timer_ = 1;
  std::unordered_map<int, Watch> watches_;
  using Timers = std::multimap<uint64_t, Timer>;  // keyed by deadline
  Timers timers_;
  std::unordered_map<TimerId, Timers::iterator> timer_index_;
};

}  // namespace wb
