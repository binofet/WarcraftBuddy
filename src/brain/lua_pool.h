// Memory for one Lua state. Lua asks for many small blocks and tells us their size again when it gives them back, so
// they need no header and no search: blocks up to kLargest come from free lists by size, larger ones from malloc.
// Small memory stays with the pool until the pool goes. One thread at a time.
#pragma once
#include <cstddef>
#include <cstdlib>
#include <cstring>
#include <vector>

namespace wb {

class LuaPool {
 public:
  LuaPool() = default;
  LuaPool(const LuaPool&) = delete;
  LuaPool& operator=(const LuaPool&) = delete;
  ~LuaPool() {
    for (void* slab : slabs_) free(slab);
  }

  // As Lua's allocator: old_size is what `ptr` was asked for with. Null: no memory, and `ptr` is untouched.
  void* resize(void* ptr, size_t old_size, size_t new_size) {
    if (!ptr) return new_size ? take(new_size) : nullptr;
    if (!new_size) {
      give(ptr, old_size);
      return nullptr;
    }
    const bool was_small = old_size <= kLargest, small = new_size <= kLargest;
    if (!was_small && !small) return realloc(ptr, new_size);
    if (was_small && small && bin(old_size) == bin(new_size)) return ptr;
    void* out = take(new_size);
    if (!out) return nullptr;
    memcpy(out, ptr, old_size < new_size ? old_size : new_size);
    give(ptr, old_size);
    return out;
  }

  size_t slabs() const { return slabs_.size(); }

  static constexpr size_t kStep = 16, kLargest = 512, kSlab = 64 * 1024;

 private:
  struct Free { Free* next; };
  static size_t bin(size_t size) { return size ? (size - 1) / kStep : 0; }

  void* take(size_t size) {
    if (size > kLargest) return malloc(size);
    const size_t b = bin(size), room = (b + 1) * kStep;
    if (Free* f = free_[b]) {
      free_[b] = f->next;
      return f;
    }
    if (left_ < room) {
      void* slab = malloc(kSlab);
      if (!slab) return nullptr;
      // What is left of the old one is one more free block of its size.
      if (left_ >= kStep) give(at_, left_);
      slabs_.push_back(slab);
      at_ = static_cast<char*>(slab);
      left_ = kSlab;
    }
    void* out = at_;
    at_ += room;
    left_ -= room;
    return out;
  }
  void give(void* ptr, size_t size) {
    if (size > kLargest) return free(ptr);
    Free* f = static_cast<Free*>(ptr);
    f->next = free_[bin(size)];
    free_[bin(size)] = f;
  }

  Free* free_[kLargest / kStep] = {};
  char* at_ = nullptr;
  size_t left_ = 0;
  std::vector<void*> slabs_;
};

}  // namespace wb
