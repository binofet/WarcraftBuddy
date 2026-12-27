#include "base/disk.h"

#include <dirent.h>
#include <fcntl.h>
#include <signal.h>
#include <sys/stat.h>
#include <unistd.h>

#include <algorithm>
#include <cerrno>
#include <cstdlib>
#include <cstring>

#include "base/log.h"
#include "base/loop.h"

namespace wb {
namespace {

// A camera gives a character up that has not answered for 1.5 s (its viewer's own rule; Kalecgos, 27 Dec
// 2026). A single write that takes as long would have broken it before, so it is worth a line in the log.
constexpr uint64_t kLateMs = 1500;

bool write_all(int fd, const std::string& data) {
  size_t at = 0;
  while (at < data.size()) {
    ssize_t n = ::write(fd, data.data() + at, data.size() - at);
    if (n < 0 && errno == EINTR) continue;
    if (n == 0) errno = EIO;
    if (n <= 0) return false;
    at += static_cast<size_t>(n);
  }
  return true;
}

unsigned long long num(uint64_t v) { return static_cast<unsigned long long>(v); }

}  // namespace

Disk::File::~File() {
  if (fd >= 0 && !log) ::close(fd);
}

Disk& Disk::get() {
  // Never destroyed: whatever still logs while the process ends finds it. Its thread ends with the process.
  static Disk* const disk = [] {
    auto* made = new Disk;
    atexit([] { Disk::get().finish(); });
    return made;
  }();
  return *disk;
}

Disk::FilePtr Disk::create(const std::string& path, std::string* error) {
  int fd = ::open(path.c_str(), O_CREAT | O_EXCL | O_WRONLY | O_CLOEXEC, 0644);
  if (fd < 0) return *error = path + ": " + strerror(errno), nullptr;
  return std::make_shared<File>(fd, path);
}

void Disk::write(const FilePtr& file, ByteView data) {
  put({Kind::write, file, {}, std::make_shared<const std::string>(reinterpret_cast<const char*>(data.data()), data.size()), nullptr});
}

void Disk::close(FilePtr file) { put({Kind::close, std::move(file), {}, nullptr, nullptr}); }

void Disk::log(std::string line) {
  FilePtr file;
  {
    std::lock_guard<std::mutex> hold(lock_);
    if (!log_) log_ = std::make_shared<File>(2, "the log"), log_->log = true;
    file = log_;
  }
  put({Kind::write, std::move(file), {}, std::make_shared<const std::string>(std::move(line)), nullptr});
}

void Disk::append(const std::string& path, std::string line) {
  put({Kind::append, nullptr, path, std::make_shared<const std::string>(std::move(line)), nullptr});
}

void Disk::replace(const std::string& path, std::string text, Failed failed) {
  put({Kind::replace, nullptr, path, std::make_shared<const std::string>(std::move(text)), std::move(failed)});
}

void Disk::remove(const std::string& path) { put({Kind::remove, nullptr, path, nullptr, nullptr}); }

void Disk::put(Job job) {
  std::unique_lock<std::mutex> hold(lock_);
  if (done_) {
    hold.unlock();
    return carry_out(job);
  }
  uint64_t size = job.data ? job.data->size() : 0;
  if (job.kind == Kind::replace || job.kind == Kind::remove) {
    job.number = ++number_;
    changes_[job.path] = {job.number, job.data};
  }
  waiting_ += size;
  waiting_max_ = std::max(waiting_max_, waiting_);
  if (job.file) job.file->waiting += size;
  jobs_.push_back(std::move(job));
  if (!started_) {
    started_ = true;
    // The thread takes no signals: a SIGTERM must reach the loop, which logs the characters out, also when
    // this thread was started before the loop asked for its signals.
    sigset_t all, before;
    sigfillset(&all);
    pthread_sigmask(SIG_SETMASK, &all, &before);
    thread_ = std::thread([this] { work(); });
    pthread_sigmask(SIG_SETMASK, &before, nullptr);
  }
  hold.unlock();
  wake_.notify_one();
}

void Disk::work() {
  for (;;) {
    Job job;
    {
      std::unique_lock<std::mutex> hold(lock_);
      wake_.wait(hold, [this] { return !jobs_.empty() || finishing_; });
      if (jobs_.empty()) {
        done_ = true;
        return;
      }
      job = std::move(jobs_.front());
      jobs_.pop_front();
      busy_ = true;
    }
    uint64_t began = Loop::clock_ms(), size = job.data ? job.data->size() : 0;
    began_ms_ = began;
    carry_out(job);
    uint64_t took = Loop::clock_ms() - began, left = 0;
    began_ms_ = 0;
    if (took > slowest_ms_) slowest_ms_ = took;
    if (job.file) job.file->waiting -= size;
    {
      std::lock_guard<std::mutex> hold(lock_);
      if (job.number)
        if (auto it = changes_.find(job.path); it != changes_.end() && it->second.number == job.number) changes_.erase(it);
      waiting_ -= size;
      written_ += size;
      left = waiting_;
      busy_ = false;
    }
    settled_.notify_all();
    if (took >= kLateMs)
      WB_WARN("disk", "%s: writing %llu bytes took %llu ms; %llu bytes wait behind it",
              job.file ? job.file->path.c_str() : job.path.c_str(), num(size), num(took), num(left));
  }
}

void Disk::carry_out(const Job& job) {
  switch (job.kind) {
    case Kind::write:
      return write_to(*job.file, *job.data);
    case Kind::close: {
      File& file = *job.file;
      if (file.fd >= 0 && ::close(file.fd) != 0 && !file.error) {
        file.error = errno, ++failures_;
        WB_WARN("disk", "%s: closing failed: %s", file.path.c_str(), strerror(file.error));
      }
      file.fd = -1;
      if (file.lost) WB_WARN("disk", "%s: %llu bytes are not in it", file.path.c_str(), num(file.lost));
      file.closed = true;
      return;
    }
    case Kind::append: {
      int fd = ::open(job.path.c_str(), O_WRONLY | O_APPEND | O_CREAT | O_CLOEXEC, 0600);
      bool ok = fd >= 0 && ::write(fd, job.data->data(), job.data->size()) == static_cast<ssize_t>(job.data->size());
      int why = errno;
      if (fd >= 0) ::close(fd);
      if (ok) return;
      ++failures_;
      WB_WARN("disk", "%s: a line could not be written: %s", job.path.c_str(), strerror(why));
      return;
    }
    case Kind::replace:
      return replace_now(job);
    case Kind::remove:
      return tell(job.path, unlink(job.path.c_str()) == 0 || errno == ENOENT ? 0 : errno);
  }
}

void Disk::write_to(File& file, const std::string& data) {
  if (file.log) {
    if (file.lost) {
      std::string gap = strf("disk: %llu bytes of this log could not be written here\n", num(file.lost));
      if (write_all(file.fd, gap)) file.lost = 0;
    }
    if (!write_all(file.fd, data)) file.lost += data.size(), ++failures_;   // Said above, when it works again.
    return;
  }
  if (file.error || file.fd < 0) {
    file.lost += data.size();
    return;
  }
  if (write_all(file.fd, data)) {
    file.whole += data.size();
    return;
  }
  int why = errno;
  ++failures_;
  file.lost += data.size();
  // It ends with the last whole write, so that a reader gets through to the end.
  if (ftruncate(file.fd, static_cast<off_t>(file.whole)) != 0) {}
  file.error = why;
  WB_WARN("disk", "%s: writing failed: %s; it ends after %llu bytes", file.path.c_str(), strerror(why), num(file.whole));
}

void Disk::replace_now(const Job& job) {
  const std::string& path = job.path;
  std::string temporary = path + ".new";
  for (size_t i = 1; i < path.size(); ++i)
    if (path[i] == '/') mkdir(path.substr(0, i).c_str(), 0700);
  int fd = ::open(temporary.c_str(), O_WRONLY | O_CREAT | O_TRUNC | O_CLOEXEC, 0666);
  int why = 0;
  if (fd < 0 || !write_all(fd, *job.data)) why = errno;
  if (fd >= 0 && ::close(fd) != 0 && !why) why = errno;
  if (!why && rename(temporary.c_str(), path.c_str()) != 0) why = errno;
  if (job.failed) *job.failed = why != 0;
  tell(path, why);
}

void Disk::tell(const std::string& path, int error) {
  if (error) ++failures_;
  bool news = false;
  {
    std::lock_guard<std::mutex> hold(lock_);
    news = error ? failing_.insert(path).second : failing_.erase(path) != 0;
  }
  if (!news) return;
  if (error) WB_WARN("disk", "%s: cannot be written: %s", path.c_str(), strerror(error));
  else WB_INFO("disk", "%s: written again", path.c_str());
}

bool Disk::read(const std::string& path, std::string* out, size_t most) const {
  out->clear();
  {
    std::lock_guard<std::mutex> hold(lock_);
    if (auto it = changes_.find(path); it != changes_.end()) {
      if (!it->second.data) return false;
      *out = *it->second.data;
      return true;
    }
  }
  FILE* f = fopen(path.c_str(), "rbe");
  if (!f) return false;
  char buffer[4096];
  size_t got;
  while ((got = fread(buffer, 1, sizeof buffer, f)) > 0 && out->size() <= most) out->append(buffer, got);
  fclose(f);
  return true;
}

std::vector<std::string> Disk::list(const std::string& directory) const {
  std::unordered_map<std::string, bool> changed;   // Name: whether it will be there.
  {
    std::lock_guard<std::mutex> hold(lock_);
    for (const auto& [path, change] : changes_)
      if (size_t slash = path.rfind('/'); slash == directory.size() && path.compare(0, slash, directory) == 0)
        changed[path.substr(slash + 1)] = change.data != nullptr;
  }
  std::vector<std::string> names;
  if (DIR* d = opendir(directory.c_str())) {
    while (dirent* e = readdir(d))
      if (!changed.count(e->d_name)) names.push_back(e->d_name);
    closedir(d);
  }
  for (const auto& [name, there] : changed)
    if (there) names.push_back(name);
  return names;
}

void Disk::settle() {
  std::unique_lock<std::mutex> hold(lock_);
  settled_.wait(hold, [this] { return jobs_.empty() && !busy_; });
}

void Disk::finish() {
  {
    std::lock_guard<std::mutex> hold(lock_);
    finishing_ = true;
    if (!started_) done_ = true;
  }
  wake_.notify_one();
  if (thread_.joinable()) thread_.join();
}

uint64_t Disk::waiting() const {
  std::lock_guard<std::mutex> hold(lock_);
  return waiting_;
}

std::string Disk::status() const {
  uint64_t began = began_ms_, now = Loop::clock_ms();
  std::lock_guard<std::mutex> hold(lock_);
  return strf("disk_waiting_bytes=%llu\ndisk_waiting_bytes_max=%llu\ndisk_waiting_writes=%zu\ndisk_written_bytes=%llu\n"
              "disk_this_write_ms=%llu\ndisk_slowest_write_ms=%llu\ndisk_failures=%llu\n",
              num(waiting_), num(waiting_max_), jobs_.size(), num(written_), num(began && now > began ? now - began : 0),
              num(slowest_ms_), num(failures_));
}

}  // namespace wb
