// The peer bus: how characters on this machine talk to each other and how
// tools talk to a character.
//
// Every character binds one Unix datagram socket at <runtime_dir>/<name>.sock.
// There is no broker and no connection state: discovery is a directory
// listing, a message is one sendto(), and delivery between two processes is a
// single kernel copy. A thousand characters are a thousand files in a tmpfs
// directory.
//
// There is deliberately no presence broadcast: all-to-all heartbeats grow with
// the square of the population. A socket file that accepts a datagram is
// alive; one that refuses is dead and gets unlinked by whoever noticed.
//
// Datagram layout (little-endian):
//   u32 magic 'WBB1' | u16 kind | u16 flags | u32 seq | u64 sender_guid | body
#pragma once
#include <sys/socket.h>
#include <sys/un.h>

#include <functional>
#include <string>
#include <vector>

#include "base/bytes.h"
#include "base/loop.h"

namespace wb {

namespace bus {
constexpr uint32_t kMagic = 0x31424257;  // "WBB1"
constexpr size_t kHeaderSize = 20;
constexpr size_t kMaxDatagram = 60000;

enum Kind : uint16_t {
  kCtlRequest = 1,  // body: UTF-8 command line
  kCtlReply = 2,    // body: UTF-8 text
  kPolicy = 32,     // body: opaque policy-to-policy payload
  kObservation = 40,  // body: brain::Observation then brain::Senses, character to its brain service
  kSpectate = 48,     // body: one spectator batch, character to a subscriber
  kAdvice = 42,       // body: brain::Advice, brain service to a character whose policy takes advice
  kActions = 41,      // body: brain::ActionsHeader + Actions, brain service to character
};

struct Message {
  uint16_t kind = 0;
  uint16_t flags = 0;
  uint32_t seq = 0;
  uint64_t sender_guid = 0;
  ByteView body;
  std::string from;  // Sender's socket path; empty or "@..." for anonymous tools.
};

std::string default_runtime_dir();
std::string socket_path(const std::string& runtime_dir, const std::string& character);
}  // namespace bus

class Bus {
 public:
  using Handler = std::function<void(const bus::Message& message, const sockaddr_un& from,
                                     socklen_t from_len)>;

  explicit Bus(Loop& loop) : loop_(loop) {}
  ~Bus() { close(); }

  // Binds the character's socket. Fails if a live process already owns it,
  // which also stops two processes logging one character in twice.
  bool open(const std::string& runtime_dir, const std::string& character, Handler handler,
            std::string* error);
  void close();
  bool is_open() const { return fd_ >= 0; }
  const std::string& path() const { return path_; }

  bool send_to_path(const std::string& path, uint16_t kind, uint16_t flags, uint32_t seq,
                    uint64_t sender_guid, ByteView body);
  bool reply(const sockaddr_un& to, socklen_t to_len, uint16_t kind, uint16_t flags, uint32_t seq,
             uint64_t sender_guid, ByteView body);

  // Every other socket currently present in the runtime directory.
  std::vector<std::string> list_peer_paths() const;

 private:
  void on_readable();

  Loop& loop_;
  int fd_ = -1;
  std::string dir_, path_;
  Handler handler_;
};

// One-shot request/reply for command-line tools. Blocks up to timeout_ms.
bool bus_ctl(const std::string& socket_path, const std::string& command, int timeout_ms,
             std::string* reply, std::string* error);

}  // namespace wb
