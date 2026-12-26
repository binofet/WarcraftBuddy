#include "base/loop.h"

#include <sys/epoll.h>
#include <sys/eventfd.h>
#include <unistd.h>

#include <cerrno>
#include <cstdio>
#include <cstdlib>
#include <ctime>
#include <utility>

namespace wb {

uint64_t Loop::clock_ms() {
  timespec ts{};
  clock_gettime(CLOCK_MONOTONIC, &ts);
  return static_cast<uint64_t>(ts.tv_sec) * 1000 + static_cast<uint64_t>(ts.tv_nsec) / 1000000;
}

Loop::Loop() : epfd_(epoll_create1(EPOLL_CLOEXEC)), now_ms_(clock_ms()) {
  if (epfd_ < 0) {
    perror("epoll_create1");
    abort();
  }
  wake_fd_ = eventfd(0, EFD_CLOEXEC | EFD_NONBLOCK);
  if (wake_fd_ >= 0) add(wake_fd_, EPOLLIN, [this](uint32_t) { run_posted(); });
}

void Loop::post(std::function<void()> fn) {
  {
    std::lock_guard<std::mutex> hold(posted_lock_);
    posted_.push_back(std::move(fn));
  }
  uint64_t one = 1;
  if (write(wake_fd_, &one, sizeof one) < 0) {}  // Full counter: a wakeup is already due.
}

void Loop::run_posted() {
  uint64_t count = 0;
  if (read(wake_fd_, &count, sizeof count) < 0) {}
  std::vector<std::function<void()>> batch;
  {
    std::lock_guard<std::mutex> hold(posted_lock_);
    batch.swap(posted_);
  }
  for (auto& fn : batch) fn();
}

Loop::~Loop() {
  if (wake_fd_ >= 0) close(wake_fd_);
  if (epfd_ >= 0) close(epfd_);
}

void Loop::add(int fd, uint32_t events, FdHandler handler) {
  uint32_t generation = next_generation_++;
  watches_[fd] = Watch{generation, std::move(handler)};
  epoll_event ev{};
  ev.events = events;
  // The generation detects an fd number reused within one batch of events.
  ev.data.u64 = (static_cast<uint64_t>(generation) << 32) | static_cast<uint32_t>(fd);
  if (epoll_ctl(epfd_, EPOLL_CTL_ADD, fd, &ev) != 0) perror("epoll_ctl add");
}

void Loop::modify(int fd, uint32_t events) {
  auto it = watches_.find(fd);
  if (it == watches_.end()) return;
  epoll_event ev{};
  ev.events = events;
  ev.data.u64 = (static_cast<uint64_t>(it->second.generation) << 32) | static_cast<uint32_t>(fd);
  if (epoll_ctl(epfd_, EPOLL_CTL_MOD, fd, &ev) != 0) perror("epoll_ctl mod");
}

void Loop::remove(int fd) {
  if (watches_.erase(fd)) epoll_ctl(epfd_, EPOLL_CTL_DEL, fd, nullptr);
}

Loop::TimerId Loop::after(uint64_t delay_ms, std::function<void()> fn, uint64_t repeat_ms) {
  TimerId id = next_timer_++;
  timer_index_[id] = timers_.emplace(clock_ms() + delay_ms, Timer{id, repeat_ms, std::move(fn)});
  return id;
}

void Loop::cancel(TimerId id) {
  auto it = timer_index_.find(id);
  if (it == timer_index_.end()) return;
  timers_.erase(it->second);
  timer_index_.erase(it);
}

void Loop::run_timers() {
  // Only timers due at entry run in this pass, so a zero-delay timer that
  // re-arms itself cannot starve socket events.
  now_ms_ = clock_ms();
  const uint64_t cutoff = now_ms_;
  while (!timers_.empty() && timers_.begin()->first <= cutoff) {
    auto node = timers_.extract(timers_.begin());
    Timer timer = std::move(node.mapped());
    if (timer.repeat_ms) {
      // Re-arm before running so the callback can cancel its own timer. The next
      // deadline counts from this one, not from now: counted from now, all timers
      // that ever ran in one pass shared every later deadline, and the fifty
      // characters of a program came to think in one burst of 130 ms that kept
      // their movement reports waiting (25 Dec 2026). Missed turns are skipped.
      uint64_t due = node.key() + timer.repeat_ms;
      if (due <= cutoff) due += (cutoff - due) / timer.repeat_ms * timer.repeat_ms + timer.repeat_ms;
      timer_index_[timer.id] = timers_.emplace(due, Timer{timer.id, timer.repeat_ms, timer.fn});
    } else {
      timer_index_.erase(timer.id);
    }
    timer.fn();
  }
}

void Loop::run() {
  running_ = true;
  epoll_event events[64];
  while (running_) {
    run_timers();
    if (!running_) break;
    int timeout = -1;
    if (!timers_.empty()) {
      uint64_t now = clock_ms();
      uint64_t due = timers_.begin()->first;
      timeout = due <= now ? 0 : static_cast<int>(due - now > 3600000 ? 3600000 : due - now);
    }
    int n = epoll_wait(epfd_, events, 64, timeout);
    if (n < 0) {
      if (errno == EINTR) continue;
      perror("epoll_wait");
      return;
    }
    now_ms_ = clock_ms();
    for (int i = 0; i < n && running_; ++i) {
      int fd = static_cast<int>(events[i].data.u64 & 0xffffffffu);
      auto generation = static_cast<uint32_t>(events[i].data.u64 >> 32);
      auto it = watches_.find(fd);
      if (it == watches_.end() || it->second.generation != generation) continue;
      // Copy: the handler may remove its own watch while running.
      FdHandler handler = it->second.handler;
      handler(events[i].events);
    }
  }
}

}  // namespace wb
