/*
** fluxvm_core.c
** La parte comun del puente de fluxvm_api.h: elige la tabla de cada lenguaje.
*/

#include "fluxvm_api.h"

#include <stddef.h>
#include <time.h>

#ifdef _WIN32
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <windows.h>
#endif

#ifdef FLUXVM_OLD_COMPILER
#undef FLUXVM_WITH_JAVASCRIPT
#undef FLUXVM_WITH_PYTHON
#endif

fluxvm_Dispatch fluxvm_dispatch = NULL;
fluxvm_Release fluxvm_release = NULL;

void *fluxvm_js_new (int scriptid);
const char *fluxvm_js_version (void);
void *fluxvm_py_new (int scriptid);
const char *fluxvm_py_version (void);
void *fluxvm_as_new (int scriptid);
const char *fluxvm_as_version (void);

/* segundos desde algun momento (no cambia si se cambia la hora) */
double fluxvm_time (void) {
#ifdef _WIN32
  LARGE_INTEGER now, frequency;
  QueryPerformanceFrequency(&frequency);
  QueryPerformanceCounter(&now);
  return (double)now.QuadPart / (double)frequency.QuadPart;
#else
  struct timespec now;
  clock_gettime(CLOCK_MONOTONIC, &now);
  return (double)now.tv_sec + (double)now.tv_nsec / 1e9;
#endif
}

void fluxvm_setcallbacks (fluxvm_Dispatch dispatch, fluxvm_Release release) {
  fluxvm_dispatch = dispatch;
  fluxvm_release = release;
}

void *fluxvm_new (int language, int scriptid) {
  (void)scriptid;
  switch (language) {
#ifdef FLUXVM_WITH_JAVASCRIPT
    case FLUXVM_JAVASCRIPT: return fluxvm_js_new(scriptid);
#endif
#ifdef FLUXVM_WITH_PYTHON
    case FLUXVM_PYTHON: return fluxvm_py_new(scriptid);
#endif
#ifdef FLUXVM_WITH_ANGELSCRIPT
    case FLUXVM_ANGELSCRIPT: return fluxvm_as_new(scriptid);
#endif
    default: return NULL;
  }
}

const char *fluxvm_version (int language) {
  switch (language) {
#ifdef FLUXVM_WITH_JAVASCRIPT
    case FLUXVM_JAVASCRIPT: return fluxvm_js_version();
#endif
#ifdef FLUXVM_WITH_PYTHON
    case FLUXVM_PYTHON: return fluxvm_py_version();
#endif
#ifdef FLUXVM_WITH_ANGELSCRIPT
    case FLUXVM_ANGELSCRIPT: return fluxvm_as_version();
#endif
    default: return "";
  }
}

#define base(vm)	((fluxvm_Base *)(vm))
#define api(vm)	(base(vm)->api)

/* el tiempo maximo se cuenta desde la llamada de mas afuera */
static void enter (void *vm) {
  fluxvm_Base *b = base(vm);
  if (b->depth++ == 0)
    b->deadline = b->limit > 0 ? fluxvm_time() + b->limit : 0;
}

void fluxvm_close (void *vm) { api(vm)->close(vm); }
int fluxvm_scriptid (void *vm) { return base(vm)->scriptid; }
void fluxvm_timeout (void *vm, double seconds) { base(vm)->limit = seconds; }

int fluxvm_run (void *vm, const char *name, const char *source, int mode) {
  int status;
  enter(vm);
  status = api(vm)->run(vm, name, source, mode);
  base(vm)->depth--;
  return status;
}

int fluxvm_call (void *vm, int nargs) {
  int status;
  enter(vm);
  status = api(vm)->call(vm, nargs);
  base(vm)->depth--;
  return status;
}

int fluxvm_callmethod (void *vm, const char *name, int nargs) {
  int status;
  enter(vm);
  status = api(vm)->callmethod(vm, name, nargs);
  base(vm)->depth--;
  return status;
}

void fluxvm_jobs (void *vm) {
  if (base(vm)->depth > 0) return;
  enter(vm);
  api(vm)->jobs(vm);
  base(vm)->depth--;
}

int fluxvm_gettop (void *vm) { return api(vm)->gettop(vm); }
void fluxvm_settop (void *vm, int idx) { api(vm)->settop(vm, idx); }
int fluxvm_type (void *vm, int idx) { return api(vm)->type(vm, idx); }
int fluxvm_toboolean (void *vm, int idx) { return api(vm)->toboolean(vm, idx); }
double fluxvm_tonumber (void *vm, int idx) { return api(vm)->tonumber(vm, idx); }
const char *fluxvm_tostring (void *vm, int idx, int *length) { return api(vm)->tostring(vm, idx, length); }
int fluxvm_objectid (void *vm, int idx) { return api(vm)->objectid(vm, idx); }
void fluxvm_pushnull (void *vm) { api(vm)->pushnull(vm); }
void fluxvm_pushboolean (void *vm, int value) { api(vm)->pushboolean(vm, value); }
void fluxvm_pushinteger (void *vm, int value) { api(vm)->pushinteger(vm, value); }
void fluxvm_pushnumber (void *vm, double value) { api(vm)->pushnumber(vm, value); }
void fluxvm_pushstring (void *vm, const char *value) { api(vm)->pushstring(vm, value); }
void fluxvm_pushvalue (void *vm, int idx) { api(vm)->pushvalue(vm, idx); }
void fluxvm_pushobject (void *vm, int id, int kind) { api(vm)->pushobject(vm, id, kind); }
int fluxvm_pushcached (void *vm, int id) { return api(vm)->pushcached(vm, id); }
int fluxvm_getglobal (void *vm, const char *name) { return api(vm)->getglobal(vm, name); }
void fluxvm_setglobal (void *vm, const char *name) { api(vm)->setglobal(vm, name); }
int fluxvm_ref (void *vm, int idx) { return api(vm)->ref(vm, idx); }
void fluxvm_getref (void *vm, int ref) { api(vm)->getref(vm, ref); }
void fluxvm_unref (void *vm, int ref) { api(vm)->unref(vm, ref); }
void fluxvm_newlist (void *vm) { api(vm)->newlist(vm); }
void fluxvm_newmap (void *vm) { api(vm)->newmap(vm); }
int fluxvm_length (void *vm, int idx) { return api(vm)->length(vm, idx); }
void fluxvm_geti (void *vm, int idx, int i) { api(vm)->geti(vm, idx, i); }
void fluxvm_append (void *vm, int idx) { api(vm)->append(vm, idx); }
int fluxvm_getkey (void *vm, int idx, const char *key) { return api(vm)->getkey(vm, idx, key); }
void fluxvm_setkey (void *vm, int idx, const char *key) { api(vm)->setkey(vm, idx, key); }
void fluxvm_keys (void *vm, int idx) { api(vm)->keys(vm, idx); }
void fluxvm_collect (void *vm) { api(vm)->collect(vm); }
int fluxvm_memorykb (void *vm) { return api(vm)->memorykb(vm); }
