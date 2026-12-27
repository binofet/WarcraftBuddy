// The one thread of a process that writes its files. A slow disk then holds up this thread and not
// the loop: on 27 Dec 2026 up to 78 programs stood in their own writes at once, answered up to 5 s
// late, and every camera broke, with a third of the processor idle.
//
// All writes go through one queue, so each file gets them in the order they were asked for. Nothing
// has a limit: what waits is counted, shown in the status and grows for as long as the disk does not
// take it. What cannot be written is said in the log.
//
// Files are opened by the caller, which so learns at once that one exists already or cannot be made.
#pragma once
#include <atomic>
#include <condition_variable>
#include <cstdint>
#include <deque>
#include <memory>
#include <mutex>
#include <set>
#include <string>
#include <thread>
#include <unordered_map>
#include <vector>

#include "base/bytes.h"

namespace wb {

class Disk {
 public:
  // A file that stays open: a recording, a packet log, the log. Its owner looks at `error` and lets go.
  struct File {
    File(int descriptor, std::string name) : path(std::move(name)), fd(descriptor) {}
    ~File();
    File(const File&) = delete;
    File& operator=(const File&) = delete;

    const std::string path;
    std::atomic<uint64_t> waiting{0};   // Bytes handed over and not written yet.
    std::atomic<int> error{0};          // errno of the write that failed; nothing is written after it.
    std::atomic<bool> closed{false};    // Everything is written and the file is closed.

   private:
    friend class Disk;
    int fd;
    bool log = false;                   // The log itself: goes on after a failure, and says how much is missing.
    uint64_t whole = 0, lost = 0;       // Bytes of whole writes in it; bytes that did not get in. The writer's own.
  };
  using FilePtr = std::shared_ptr<File>;
  using Failed = std::shared_ptr<std::atomic<bool>>;

  static Disk& get();                   // The process's own. Writes what waits when the process ends normally.
  Disk() = default;
  ~Disk() { finish(); }

  // A new file, never one that exists. Null with *error set when it cannot be made.
  static FilePtr create(const std::string& path, std::string* error);

  void write(const FilePtr& file, ByteView data);
  void close(FilePtr file);             // After what waits for it.
  void log(std::string line);           // To stderr.
  // One line more in a file, in one write, so that lines of many programs do not mix.
  void append(const std::string& path, std::string line);
  // The whole file at once: a temporary one beside it, then renamed. Makes the directories.
  // `failed`, if given, says afterwards whether the last one failed.
  void replace(const std::string& path, std::string text, Failed failed = nullptr);
  void remove(const std::string& path);

  // What a file replaced or removed here holds, or will hold once the disk has it. False: there is none.
  // Stops soon after `most` bytes.
  bool read(const std::string& path, std::string* out, size_t most) const;
  std::vector<std::string> list(const std::string& directory) const;   // The names in it, in the same sense.

  void settle();                        // Waits until nothing waits any more. For tests.
  void finish();                        // Writes what waits and ends the thread; later writes happen at once.

  uint64_t waiting() const;
  std::string status() const;           // `key=value` lines.

 private:
  enum class Kind { write, close, append, replace, remove };
  using Text = std::shared_ptr<const std::string>;
  struct Job {
    Kind kind;
    FilePtr file;
    std::string path;
    Text data;
    Failed failed;
    uint64_t number = 0;
  };
  struct Change {
    uint64_t number = 0;
    Text data;                          // Null: removed.
  };
  void put(Job job);
  void work();
  void carry_out(const Job& job);
  void write_to(File& file, const std::string& data);
  void replace_now(const Job& job);
  void tell(const std::string& path, int error);   // Once when it begins to fail, once when it works again.

  mutable std::mutex lock_;             // Guards all below but the atomics.
  std::condition_variable wake_, settled_;
  std::deque<Job> jobs_;
  std::unordered_map<std::string, Change> changes_;   // Files whose replacing or removing waits, by path.
  std::set<std::string> failing_;
  bool started_ = false, busy_ = false, finishing_ = false, done_ = false;
  uint64_t number_ = 0, waiting_ = 0, waiting_max_ = 0, written_ = 0;
  std::atomic<uint64_t> began_ms_{0}, slowest_ms_{0}, failures_{0};
  FilePtr log_;
  std::thread thread_;
};

}  // namespace wb
