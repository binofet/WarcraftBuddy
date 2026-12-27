// The text of a policy's files, read whole at one moment.
//
// Files are included when they are first needed, hours after the policy was
// loaded. Read from disk then, a file merged since came beside older ones: on
// 26 December 2026 43 characters called a function that the older file, already
// loaded, did not have yet. So all files are read at load and at reload, and
// include() takes its text from here.
//
// A policy looks beside itself, one folder up and two folders up. All Lua files
// from the highest of these folders down are read. A parent folder counts only if
// it holds a Lua file itself, and so does a folder below: the folders above
// the policies are not walked.
#pragma once
#include <cstdint>
#include <map>
#include <memory>
#include <string>
#include <vector>

namespace wb {

class PolicyFiles {
 public:
  // Reads everything below and beside `dir`, again if a file changed meanwhile.
  static PolicyFiles read(const std::string& dir);

  // The text of `name`.lua beside the policy (up = 0) or that many folders up; null when it was not there.
  const std::string* find(const std::string& name, int up) const;

  size_t count() const { return files_.size(); }
  // One hash over every file's path and text: equal means the same revision.
  const std::string& sha1() const { return sha1_; }
  // How many files on disk are new, changed or gone since.
  size_t changed_on_disk() const;

 private:
  struct Text {
    std::string text, sha1;
  };
  struct Stamp {
    int64_t mtime_ns = 0, ctime_ns = 0;
    uint64_t size = 0, inode = 0;
    bool operator==(const Stamp&) const = default;
  };
  // What was read before in this process, so that characters share it and a reload reads only what changed.
  struct Known {
    Stamp stamp;
    int64_t read_ns = 0;
    std::weak_ptr<const Text> text;
  };
  using Listing = std::map<std::string, Stamp>;   // By full path.

  static void list(const std::string& folder, const std::string& own, Listing* out);
  static std::map<std::string, Known>& known();

  std::string own_;                  // The policy's folder, and
  std::vector<std::string> levels_;  // the folders it looks in: its own, one up, two up.
  Listing listing_;
  std::map<std::string, std::shared_ptr<const Text>> files_;   // By full path.
  std::string sha1_ = "none";
};

}  // namespace wb
