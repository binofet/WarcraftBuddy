// Memory for one Lua state. Lua asks for many small blocks and tells us their size again when it gives them back, so
// they need no header and no search: blocks up to kLargest come from slabs of one size each, larger ones from malloc.
// A slab nobody holds a block of goes back to the depot, which all characters of a program share, and its pages to the
// system. Until 2 Jan 2027 small memory stayed with the pool until the pool went: a character's share of the program was
// as large as its Lua had ever been, twice what is in use after a collection (fifty characters: 2.9 GB for 1.3).
// A pool is used by one thread at a time; the depot by any.
#pragma once
#include <cstddef>
#include <cstdint>
#include <cstdlib>
#include <cstring>

namespace wb {

class SlabDepot {
 public:
  static constexpr size_t kSlab = 64 * 1024;
  static SlabDepot& get();
  void* take();            // kSlab bytes, on an address that is a multiple of kSlab. Null: no memory.
  void give(void* slab);
  size_t lent() const;     // Slabs in use now.
};

class LuaPool {
 public:
  LuaPool() = default;
  LuaPool(const LuaPool&) = delete;
  LuaPool& operator=(const LuaPool&) = delete;
  ~LuaPool() {
    while (Slab* s = all_) {
      all_ = s->next_all;
      SlabDepot::get().give(s);
    }
  }

  // As Lua's allocator: old_size is what `ptr` was asked for with. Null: no memory, and `ptr` is untouched.
  void* resize(void* ptr, size_t old_size, size_t new_size) {
    if (!ptr) return new_size ? take(new_size) : nullptr;
    if (!new_size) {
      give(ptr, old_size);
      return nullptr;
    }
    const bool was_small = old_size <= kLargest, small = new_size <= kLargest;
    if (!was_small && !small) {
      void* out = realloc(ptr, new_size);
      if (out) large_ = large_ - old_size + new_size;
      return out;
    }
    if (was_small && small && bin(old_size) == bin(new_size)) return ptr;
    void* out = take(new_size);
    if (!out) return nullptr;
    memcpy(out, ptr, old_size < new_size ? old_size : new_size);
    give(ptr, old_size);
    return out;
  }

  size_t slabs() const { return slabs_; }
  size_t held() const { return slabs_ * kSlab + large_; }   // Bytes we hold of the system for what Lua has.

  static constexpr size_t kStep = 16, kLargest = 512, kSlab = SlabDepot::kSlab;

 private:
  struct Free { Free* next; };
  // At the head of each slab. Its blocks follow: those given back in `free`, those never used from `at` on.
  struct alignas(16) Slab {
    Slab *next, *prev;           // In the list of its size's slabs with room; not linked when full.
    Slab *next_all, *prev_all;
    Free* free;
    uint32_t used, at;           // Blocks out; where the unused part begins.
    uint32_t bin;
  };
  static size_t bin(size_t size) { return size ? (size - 1) / kStep : 0; }
  static size_t room_of(size_t b) { return (b + 1) * kStep; }
  static Slab* slab_of(void* ptr) { return reinterpret_cast<Slab*>(reinterpret_cast<uintptr_t>(ptr) & ~static_cast<uintptr_t>(kSlab - 1)); }

  void link(Slab* s) {
    s->prev = nullptr, s->next = open_[s->bin];
    if (s->next) s->next->prev = s;
    open_[s->bin] = s;
  }
  void unlink(Slab* s) {
    (s->prev ? s->prev->next : open_[s->bin]) = s->next;
    if (s->next) s->next->prev = s->prev;
  }

  void* take(size_t size) {
    if (size > kLargest) {
      void* out = malloc(size);
      if (out) large_ += size;
      return out;
    }
    const size_t b = bin(size), room = room_of(b);
    Slab* s = open_[b];
    if (!s) {
      s = static_cast<Slab*>(SlabDepot::get().take());
      if (!s) return nullptr;
      s->free = nullptr, s->used = 0, s->at = sizeof(Slab), s->bin = static_cast<uint32_t>(b);
      s->prev_all = nullptr, s->next_all = all_;
      if (all_) all_->prev_all = s;
      all_ = s, ++slabs_;
      link(s);
    }
    void* out;
    if (s->free) {
      out = s->free, s->free = s->free->next;
    } else {
      out = reinterpret_cast<char*>(s) + s->at;
      s->at += static_cast<uint32_t>(room);
    }
    ++s->used;
    if (!s->free && s->at + room > kSlab) unlink(s);
    return out;
  }
  void give(void* ptr, size_t size) {
    if (size > kLargest) {
      large_ -= size;
      return free(ptr);
    }
    Slab* s = slab_of(ptr);
    const bool was_full = !s->free && s->at + room_of(s->bin) > kSlab;
    Free* f = static_cast<Free*>(ptr);
    f->next = s->free, s->free = f;
    --s->used;
    if (was_full) link(s);
    // The last one of its size with room stays: one block taken and given in turn would else fetch a slab each time.
    if (s->used || (open_[s->bin] == s && !s->next)) return;
    unlink(s);
    (s->prev_all ? s->prev_all->next_all : all_) = s->next_all;
    if (s->next_all) s->next_all->prev_all = s->prev_all;
    --slabs_;
    SlabDepot::get().give(s);
  }

  Slab* open_[kLargest / kStep] = {};
  Slab* all_ = nullptr;
  size_t slabs_ = 0, large_ = 0;
};

}  // namespace wb
