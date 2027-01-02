#include "brain/lua_memory.h"

#include <algorithm>
#include <cstring>
#include <unordered_set>
#include <vector>

extern "C" {
#include "lua.h"
#include "lobject.h"
#include "lstate.h"
#include "lstring.h"
#include "lfunc.h"
#include "ltable.h"
}

#include "base/log.h"

namespace wb {

namespace {

struct Holder {
  std::string name;
  const Table* table;
  size_t bytes = 0, tables = 0, entries = 0;
};

class Walk {
 public:
  explicit Walk(lua_State* L) : L_(L) {}

  std::string text(size_t used, size_t lines) {
    // What is in use, before anything is named: a file read anew leaves its old locals about until the next collection.
    Holder unnamed{"", nullptr};
    roots(unnamed);
    const std::unordered_set<const GCObject*> alive = std::move(seen_);
    seen_.clear(), code_ = 0;
    // The named ones first, so that what hangs on two of them counts for the one it is nearest to.
    if (const Table* memory = field(hvalue(gt(L_)), "memory")) {
      name(memory, "memory");
      for (const auto& [key, t] : named_fields(memory)) {
        name(t, "memory." + key);
        for (const auto& [key2, t2] : named_fields(t)) name(t2, "memory." + key + "." + key2);
      }
    }
    for (const GCObject* o = G(L_)->rootgc; o; o = o->gch.next)
      if (o->gch.tt == LUA_TFUNCTION && alive.count(o)) locals(&o->cl);
    for (Holder& h : holders_) spread(h);
    Holder rest{"all else (globals, the client's own tables)", nullptr};
    roots(rest);
    holders_.push_back(rest);
    std::sort(holders_.begin(), holders_.end(), [](const Holder& a, const Holder& b) { return a.bytes > b.bytes; });
    size_t found = code_;
    for (const Holder& h : holders_) found += h.bytes;
    std::string out = strf("lua_used_kb=%zu\nfound_kb=%zu\nwaiting_for_collection_kb=%zu\nfunctions_kb=%zu\n"
                           "     kB   entries    tables  held by\n", used / 1024, found / 1024, used > found ? (used - found) / 1024 : 0, code_ / 1024);
    for (size_t i = 0; i < holders_.size() && i < lines; ++i)
      out += strf("%7.1f %9zu %9zu  %s\n", static_cast<double>(holders_[i].bytes) / 1024, holders_[i].entries, holders_[i].tables, holders_[i].name.c_str());
    return out;
  }

 private:
  void roots(Holder& h) {
    value(registry(L_)), value(gt(L_)), push(reinterpret_cast<const GCObject*>(L_));
    drain(h);
    while (!later_.empty()) {
      const Table* t = later_.back();
      later_.pop_back();
      push(reinterpret_cast<const GCObject*>(t)), drain(h);
    }
  }
  static const Table* field(const Table* t, const char* name) {
    for (int i = 0; i < sizenode(t); ++i) {
      const Node* n = gnode(t, i);
      if (ttistable(gval(n)) && ttisstring(gkey(n)) && !strcmp(getstr(rawtsvalue(gkey(n))), name)) return hvalue(gval(n));
    }
    return nullptr;
  }
  static std::vector<std::pair<std::string, const Table*>> named_fields(const Table* t) {
    std::vector<std::pair<std::string, const Table*>> out;
    for (int i = 0; i < sizenode(t); ++i) {
      const Node* n = gnode(t, i);
      if (ttistable(gval(n)) && ttisstring(gkey(n))) out.emplace_back(std::string(getstr(rawtsvalue(gkey(n)))).substr(0, 40), hvalue(gval(n)));
    }
    return out;
  }
  void name(const Table* t, std::string what) {
    if (named_.insert(t).second) holders_.push_back({std::move(what), t});
  }
  // The tables in a function's upvalues: a file's locals, under the file's name.
  void locals(const Closure* c) {
    if (c->c.isC) return;
    const Proto* p = c->l.p;
    for (int i = 0; i < c->l.nupvalues && i < p->sizeupvalues; ++i) {
      const TValue* v = c->l.upvals[i]->v;
      if (!ttistable(v) || named_.count(hvalue(v)) || !p->upvalues[i]) continue;
      std::string file = p->source ? getstr(p->source) : "?";
      if (size_t at = file.find("/brains/"); at != std::string::npos) file = file.substr(at + 8);
      name(hvalue(v), file + ": " + getstr(p->upvalues[i]));
    }
  }

  void push(const GCObject* o) {
    if (seen_.insert(o).second) open_.push_back(o);
  }
  void value(const TValue* v) {
    if (!iscollectable(v)) return;
    const GCObject* o = gcvalue(v);
    if (ttistable(v) && named_.count(&o->h)) return;   // Counted under its own name.
    push(o);
  }
  void spread(Holder& h) {
    push(reinterpret_cast<const GCObject*>(h.table));
    drain(h);
  }
  void drain(Holder& h) {
    while (!open_.empty()) {
      const GCObject* o = open_.back();
      open_.pop_back();
      switch (o->gch.tt) {
        case LUA_TSTRING: h.bytes += sizestring(&o->ts.tsv); break;
        case LUA_TUSERDATA:
          h.bytes += sizeudata(&o->u.uv);
          break;
        case LUA_TTABLE: {
          const Table* t = &o->h;
          // A table without a hash part points at a node all such tables share.
          const size_t nodes = t->lsizenode || !ttisnil(gkey(gnode(t, 0))) ? static_cast<size_t>(sizenode(t)) : 0;
          h.bytes += sizeof(Table) + sizeof(TValue) * static_cast<size_t>(t->sizearray) + sizeof(Node) * nodes;
          ++h.tables;
          if (t->metatable && !named_.count(t->metatable)) push(reinterpret_cast<const GCObject*>(t->metatable));
          for (int i = 0; i < t->sizearray; ++i)
            if (!ttisnil(&t->array[i])) value(&t->array[i]), h.entries += t == h.table;
          for (int i = 0; i < sizenode(t); ++i) {
            const Node* n = gnode(t, i);
            if (ttisnil(gval(n))) continue;            // Its key may be gone already.
            value(gval(n)), value(key2tval(n)), h.entries += t == h.table;
          }
          break;
        }
        case LUA_TFUNCTION: {
          const Closure* c = &o->cl;
          if (c->c.isC) {
            code_ += static_cast<size_t>(sizeCclosure(c->c.nupvalues));
            for (int i = 0; i < c->c.nupvalues; ++i) value(&c->c.upvalue[i]);
          } else {
            code_ += static_cast<size_t>(sizeLclosure(c->l.nupvalues));
            push(reinterpret_cast<const GCObject*>(c->l.p));
            for (int i = 0; i < c->l.nupvalues; ++i) push(reinterpret_cast<const GCObject*>(c->l.upvals[i]));
          }
          if (c->c.env && !named_.count(c->c.env)) later_.push_back(c->c.env);   // The globals, nearly always: theirs is "all else".
          break;
        }
        case LUA_TUPVAL: code_ += sizeof(UpVal), value(o->uv.v); break;
        case LUA_TPROTO: {
          const Proto* p = &o->p;
          auto of = [](size_t size, int n) { return size * static_cast<size_t>(n); };
          code_ += sizeof(Proto) + of(sizeof(Instruction), p->sizecode) + of(sizeof(Proto*), p->sizep) + of(sizeof(TValue), p->sizek) +
                   of(sizeof(int), p->sizelineinfo) + of(sizeof(LocVar), p->sizelocvars) + of(sizeof(TString*), p->sizeupvalues);
          if (p->source) text_of(p->source);
          for (int i = 0; i < p->sizek; ++i) value(&p->k[i]);
          for (int i = 0; i < p->sizeupvalues; ++i) if (p->upvalues[i]) text_of(p->upvalues[i]);
          for (int i = 0; i < p->sizep; ++i) if (p->p[i]) push(reinterpret_cast<const GCObject*>(p->p[i]));
          for (int i = 0; i < p->sizelocvars; ++i) if (p->locvars[i].varname) text_of(p->locvars[i].varname);
          break;
        }
        case LUA_TTHREAD: {
          const lua_State* t = &o->th;
          h.bytes += sizeof(lua_State) + sizeof(TValue) * static_cast<size_t>(t->stacksize) + sizeof(CallInfo) * static_cast<size_t>(t->size_ci);
          for (const TValue* v = t->stack; v < t->top; ++v) value(v);
          break;
        }
        default: break;
      }
    }
  }
  void text_of(const TString* s) {
    if (seen_.insert(reinterpret_cast<const GCObject*>(s)).second) code_ += sizestring(&s->tsv);
  }

  lua_State* L_;
  std::vector<Holder> holders_;
  std::unordered_set<const Table*> named_;
  std::vector<const Table*> later_;
  std::unordered_set<const GCObject*> seen_;
  std::vector<const GCObject*> open_;
  size_t code_ = 0;
};

}  // namespace

std::string lua_memory_text(lua_State* L, size_t used, size_t lines) { return L ? Walk(L).text(used, lines) : "no Lua state\n"; }

}  // namespace wb
