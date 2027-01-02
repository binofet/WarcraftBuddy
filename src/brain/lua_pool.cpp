#include "brain/lua_pool.h"

#include <sys/mman.h>

#include <mutex>
#include <vector>

namespace wb {

namespace {
// Slabs are cut from mappings of this many: the kernel counts mappings (vm.max_map_count, 65,530 where nobody raised
// it), and fifty characters hold tens of thousands of slabs.
constexpr size_t kRun = 64;
std::mutex lock;
std::vector<void*> spare;   // Slabs without pages.
size_t out = 0;
}  // namespace

SlabDepot& SlabDepot::get() {
  static SlabDepot depot;
  return depot;
}

void* SlabDepot::take() {
  std::lock_guard<std::mutex> turn(lock);
  if (spare.empty()) {
    void* run = mmap(nullptr, (kRun + 1) * kSlab, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS | MAP_NORESERVE, -1, 0);
    if (run == MAP_FAILED) return nullptr;
    auto first = (reinterpret_cast<uintptr_t>(run) + kSlab - 1) & ~static_cast<uintptr_t>(kSlab - 1);
    for (size_t i = kRun; i-- > 0;) spare.push_back(reinterpret_cast<void*>(first + i * kSlab));
  }
  void* slab = spare.back();
  spare.pop_back(), ++out;
  return slab;
}

void SlabDepot::give(void* slab) {
  madvise(slab, kSlab, MADV_DONTNEED);
  std::lock_guard<std::mutex> turn(lock);
  spare.push_back(slab), --out;
}

size_t SlabDepot::lent() const {
  std::lock_guard<std::mutex> turn(lock);
  return out;
}

}  // namespace wb
