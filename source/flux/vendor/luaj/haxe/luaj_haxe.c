/*
** luaj_haxe.c
** Puente entre LuaJ y Haxe. Este archivo tiene toda la VM: se compila solo.
**
** Las funciones de Lua quedan como 'static', asi no chocan con las de
** LuaJIT (linc_luajit) ni con las de otra version de Lua que use el juego.
*/

#include <stddef.h>

#include "luaj_haxe.h"


/*
** {======================================================
** La VM
** =======================================================
*/

#if defined(__APPLE__)
#include <TargetConditionals.h>
#endif

#if !defined(_WIN32)
#define LUA_USE_POSIX	/* usa _setjmp, que es mas rapido */
#endif

#define LUA_CORE
#define LUA_LIB
#define LUA_COMPAT_MATHLIB	/* math.pow, math.cosh, etc. */

/* un script no puede ejecutar otros programas */
#define l_system(cmd)	((cmd) == NULL ? 0 : -1)
#define l_popen(L,c,m)	((void)(c), (void)(m), (FILE *)NULL)
#define l_pclose(L,file)	((void)(file), -1)
#define lua_tmpnam(b,e)	{ (b)[0] = '\0'; (e) = 1; }
#define LUA_TMPNAMBUFSIZE	32

#include "../lprefix.h"

#include <assert.h>
#include <ctype.h>
#include <errno.h>
#include <float.h>
#include <limits.h>
#include <locale.h>
#include <math.h>
#include <setjmp.h>
#include <signal.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

#include "../luaconf.h"

/* no se ve ninguna funcion desde afuera */
#undef LUA_API
#undef LUALIB_API
#undef LUAMOD_API
#undef LUAI_FUNC
#undef LUAI_DDEC
#undef LUAI_DDEF
#define LUA_API		static
#define LUALIB_API	static
#define LUAMOD_API	static
#define LUAI_FUNC	static
#define LUAI_DDEC(def)	/* nada */
#define LUAI_DDEF	static
#define lua_ident	luaj_lua_ident

#if defined(__GNUC__) || defined(__clang__)
#pragma GCC diagnostic ignored "-Wunused-function"
#elif defined(_MSC_VER)
#pragma warning(disable: 4505 4996 4244 4267 4310 4324)
#endif

#include "../lzio.c"
#include "../lctype.c"
#include "../lopcodes.c"
#include "../lmem.c"
#include "../lundump.c"
#include "../ldump.c"
#include "../lstate.c"
#include "../lgc.c"
#include "../llex.c"
#include "../lcode.c"
#include "../lparser.c"
#include "../ldebug.c"
#include "../lfunc.c"
#include "../lobject.c"
#include "../ltm.c"
#include "../lstring.c"
#include "../ltable.c"
#include "../ldo.c"
#include "../lvm.c"
#include "../lapi.c"
#include "../ljvm.c"
#include "../lauxlib.c"
#include "../lbaselib.c"
#include "../lcorolib.c"
#include "../ldblib.c"
#include "../liolib.c"
#include "../lmathlib.c"
#include "../loslib.c"
#include "../lstrlib.c"
#include "../ltablib.c"
#include "../lutf8lib.c"
#include "../ljlib.c"

/* }====================================================== */


static const char bridgeprelude[] =
#include "preludio.h"
;


static luaj_Dispatch hdispatch = NULL;
static luaj_Release hrelease = NULL;

/* cada estado guarda el numero de su script en el espacio extra */
typedef struct HExtra { int id; } HExtra;
#define getextra(L)	((HExtra *)lua_getextraspace(L))

/* metatabla de los objetos y tabla (debil) id -> objeto o funcion */
#define HMETA	"luaj.objeto"
#define HCACHE	"luaj.cache"
#define HREFS	"luaj.refs"	/* valor -> numero */

typedef struct HObject { unsigned int magic; int id; } HObject;

#define HMAGIC	0x4C75614Au	/* "LuaJ" */


void luaj_setcallbacks (luaj_Dispatch dispatch, luaj_Release release) {
  hdispatch = dispatch;
  hrelease = release;
}


/*
** {======================================================
** Objetos y funciones de Haxe
** =======================================================
*/

static HObject *toobject (lua_State *L, int idx) {
  if (lua_type(L, idx) == LUA_TUSERDATA &&
      lua_rawlen(L, idx) == sizeof(HObject)) {
    HObject *o = (HObject *)lua_touserdata(L, idx);
    if (o->magic == HMAGIC) return o;
  }
  return NULL;
}


/*
** Le pide algo a Haxe. Los errores de Haxe llegan como un mensaje, y se
** lanzan aca: asi el longjmp de Lua no pasa por encima del codigo de Haxe.
*/
static int ask (lua_State *L, int kind, int id) {
  int n;
  luaL_checkstack(L, 8, NULL);
  n = hdispatch(L, kind, id);
  if (n >= 0) return n;
  if (lua_type(L, -1) == LUA_TSTRING) {
    luaL_where(L, 1);  /* donde se uso */
    lua_insert(L, -2);
    lua_concat(L, 2);
  }
  return lua_error(L);
}


static int askobject (lua_State *L, int kind) {
  HObject *o = toobject(L, 1);
  if (o == NULL)
    return luaL_error(L, "object expected, got %s", luaL_typename(L, 1));
  return ask(L, kind, o->id);
}


static int h_index (lua_State *L) { return askobject(L, LUAJ_KINDEX); }
static int h_newindex (lua_State *L) { return askobject(L, LUAJ_KNEWINDEX); }
static int h_tostring (lua_State *L) { return askobject(L, LUAJ_KTOSTRING); }
static int h_len (lua_State *L) { return askobject(L, LUAJ_KLEN); }
static int h_iter (lua_State *L) { return askobject(L, LUAJ_KITER); }
static int h_concat (lua_State *L) { return ask(L, LUAJ_KCONCAT, -1); }


static int h_eq (lua_State *L) {
  HObject *a = toobject(L, 1);
  if (a == NULL || toobject(L, 2) == NULL) {
    lua_pushboolean(L, 0);
    return 1;
  }
  return ask(L, LUAJ_KEQ, a->id);
}


static int h_gc (lua_State *L) {
  HObject *o = (HObject *)lua_touserdata(L, 1);
  if (o != NULL && hrelease != NULL)
    hrelease(L, o->id);
  return 0;
}


/* objeto(...): el objeto es una clase o una funcion */
static int h_call (lua_State *L) {
  HObject *o = toobject(L, 1);
  if (o == NULL)
    return luaL_error(L, "object expected, got %s", luaL_typename(L, 1));
  lua_remove(L, 1);
  return ask(L, LUAJ_KCALL, o->id);
}


/* objeto:metodo(...): el nombre esta en el upvalue (ver luaJ_method) */
static int h_method (lua_State *L) {
  lua_pushvalue(L, lua_upvalueindex(1));
  if (toobject(L, 1) == NULL)
    return luaL_error(L, "calling '%s' on bad self (object expected, got %s)",
                      lua_tostring(L, -1), luaL_typename(L, 1));
  return askobject(L, LUAJ_KMETHOD);
}


/*
** Funcion de Haxe: un cierre de C con un objeto (que tiene el id) como
** upvalue. Cuando nadie usa el cierre se borra el objeto, y con el se
** suelta la funcion en Haxe.
*/
static int h_function (lua_State *L) {
  HObject *o = (HObject *)lua_touserdata(L, lua_upvalueindex(1));
  return ask(L, LUAJ_KCALL, o->id);
}

/* }====================================================== */


/*
** {======================================================
** Estado
** =======================================================
*/

static void openlibs (lua_State *L) {
  static const luaL_Reg libs[] = {
    {LUA_GNAME, luaopen_base},
    {LUA_COLIBNAME, luaopen_coroutine},
    {LUA_TABLIBNAME, luaopen_table},
    {LUA_IOLIBNAME, luaopen_io},
    {LUA_OSLIBNAME, luaopen_os},
    {LUA_STRLIBNAME, luaopen_string},
    {LUA_MATHLIBNAME, luaopen_math},
    {LUA_UTF8LIBNAME, luaopen_utf8},
    {LUA_DBLIBNAME, luaopen_debug},
    {NULL, NULL}
  };
  const luaL_Reg *lib;
  for (lib = libs; lib->func != NULL; lib++) {
    luaL_requiref(L, lib->name, lib->func, 1);
    lua_pop(L, 1);
  }
}


static int openstate (lua_State *L) {
  static const luaL_Reg meta[] = {
    {"__index", h_index}, {"__newindex", h_newindex},
    {"__tostring", h_tostring}, {"__len", h_len}, {"__eq", h_eq},
    {"__concat", h_concat}, {"__call", h_call}, {"__gc", h_gc},
    {"__iter", h_iter}, {"__pairs", h_iter},
    {NULL, NULL}
  };
  int dialect = (int)lua_tointeger(L, 1);
  openlibs(L);
  luaL_openluaj(L, dialect);
  /* objetos */
  lua_newtable(L);
  luaL_setfuncs(L, meta, 0);
  lua_newtable(L);
  lua_pushcfunction(L, h_method);
  lua_rawseti(L, -2, 1);
  lua_setfield(L, -2, "__methods");
  lua_pushliteral(L, "object");
  lua_setfield(L, -2, "__name");
  lua_pushboolean(L, 0);
  lua_setfield(L, -2, "__metatable");
  lua_setfield(L, LUA_REGISTRYINDEX, HMETA);
  /* objetos que ya estan en el script */
  lua_newtable(L);
  lua_createtable(L, 0, 1);
  lua_pushliteral(L, "v");
  lua_setfield(L, -2, "__mode");
  lua_setmetatable(L, -2);
  lua_setfield(L, LUA_REGISTRYINDEX, HCACHE);
  lua_newtable(L);
  lua_setfield(L, LUA_REGISTRYINDEX, HREFS);
  return 0;
}


void *luaj_newstate (int scriptid, int dialect) {
  lua_State *L = luaL_newstate();
  if (L == NULL) return NULL;
  getextra(L)->id = scriptid;  /* las corrutinas nuevas lo copian */
  lua_pushcfunction(L, openstate);
  lua_pushinteger(L, dialect);
  if (lua_pcall(L, 1, 0, 0) != LUA_OK) {
    lua_close(L);
    return NULL;
  }
  return L;
}


void luaj_close (void *L) { lua_close((lua_State *)L); }


int luaj_scriptid (void *L) { return getextra((lua_State *)L)->id; }


const char *luaj_version (void) { return LUAJ_VERSION; }


int luaj_dialectof (const char *filename) {
  return luaL_jdialectof(filename);
}


int luaj_load (void *L, const char *chunkname, const char *source, int length,
               const char *mode) {
  size_t len = (length < 0) ? strlen(source) : (size_t)length;
  if (len >= 3 && memcmp(source, "\xEF\xBB\xBF", 3) == 0) {  /* BOM */
    source += 3;
    len -= 3;
  }
  return luaL_loadbufferx((lua_State *)L, source, len, chunkname,
                          (mode != NULL && mode[0] != '\0') ? mode : "t");
}


int luaj_loadprelude (void *L) {
  return luaL_loadbufferx((lua_State *)L, bridgeprelude,
                          sizeof(bridgeprelude) - 1, "=LuaJ", "tl");
}


int luaj_pcall (void *L, int nargs, int nresults) {
  return lua_pcall((lua_State *)L, nargs,
                   (nresults < 0) ? LUA_MULTRET : nresults, 0);
}


void luaj_newcall (void *L) { lua_jnewcall((lua_State *)L); }


void luaj_timeout (void *L, double seconds) {
  lua_jtimeout((lua_State *)L, (lua_Number)seconds);
}

/* }====================================================== */


/*
** {======================================================
** Pila
** =======================================================
*/

int luaj_gettop (void *L) { return lua_gettop((lua_State *)L); }
void luaj_settop (void *L, int idx) { lua_settop((lua_State *)L, idx); }
int luaj_absindex (void *L, int idx) {
  return lua_absindex((lua_State *)L, idx);
}
int luaj_checkstack (void *L, int size) {
  return lua_checkstack((lua_State *)L, size);
}


int luaj_type (void *Lv, int idx) {
  lua_State *L = (lua_State *)Lv;
  switch (lua_type(L, idx)) {
    case LUA_TNIL: case LUA_TNONE: return LUAJ_HNIL;
    case LUA_TBOOLEAN: return LUAJ_HBOOLEAN;
    case LUA_TNUMBER:
      return lua_isinteger(L, idx) ? LUAJ_HINTEGER : LUAJ_HNUMBER;
    case LUA_TSTRING: return LUAJ_HSTRING;
    case LUA_TTABLE: return LUAJ_HTABLE;
    case LUA_TFUNCTION: return LUAJ_HFUNCTION;
    case LUA_TUSERDATA:
      return (toobject(L, idx) != NULL) ? LUAJ_HOBJECT : LUAJ_HOTHER;
    default: return LUAJ_HOTHER;
  }
}


int luaj_toboolean (void *L, int idx) {
  return lua_toboolean((lua_State *)L, idx);
}
double luaj_tonumber (void *L, int idx) {
  return (double)lua_tonumber((lua_State *)L, idx);
}


const char *luaj_tolstring (void *Lv, int idx, int *length) {
  lua_State *L = (lua_State *)Lv;
  size_t len;
  const char *s;
  if (lua_type(L, idx) != LUA_TSTRING) {
    *length = -1;
    return NULL;
  }
  s = lua_tolstring(L, idx, &len);
  *length = (int)len;
  return s;
}


int luaj_objectid (void *L, int idx) {
  HObject *o = toobject((lua_State *)L, idx);
  return (o != NULL) ? o->id : -1;
}


int luaj_functionid (void *Lv, int idx) {
  lua_State *L = (lua_State *)Lv;
  int id = -1;
  if (lua_tocfunction(L, idx) == h_function &&
      lua_getupvalue(L, idx, 1) != NULL) {
    HObject *o = (HObject *)lua_touserdata(L, -1);
    if (o != NULL) id = o->id;
    lua_pop(L, 1);
  }
  return id;
}


void luaj_pushnil (void *L) { lua_pushnil((lua_State *)L); }
void luaj_pushboolean (void *L, int value) {
  lua_pushboolean((lua_State *)L, value);
}
void luaj_pushinteger (void *L, int value) {
  lua_pushinteger((lua_State *)L, value);
}
void luaj_pushnumber (void *L, double value) {
  lua_pushnumber((lua_State *)L, (lua_Number)value);
}
void luaj_pushstring (void *L, const char *value) {
  lua_pushstring((lua_State *)L, value);
}
void luaj_pushvalue (void *L, int idx) { lua_pushvalue((lua_State *)L, idx); }
void luaj_insert (void *L, int idx) { lua_insert((lua_State *)L, idx); }


static void newobject (lua_State *L, int id) {
  HObject *o = (HObject *)lua_newuserdatauv(L, sizeof(HObject), 0);
  o->magic = HMAGIC;
  o->id = id;
  lua_getfield(L, LUA_REGISTRYINDEX, HMETA);
  lua_setmetatable(L, -2);
}


/* guarda en la cache el valor de arriba de la pila */
static void tocache (lua_State *L, int id) {
  lua_getfield(L, LUA_REGISTRYINDEX, HCACHE);
  lua_pushvalue(L, -2);
  lua_rawseti(L, -2, id);
  lua_pop(L, 1);
}


void luaj_pushobject (void *Lv, int id) {
  lua_State *L = (lua_State *)Lv;
  newobject(L, id);
  tocache(L, id);
}


void luaj_pushfunction (void *Lv, int id) {
  lua_State *L = (lua_State *)Lv;
  newobject(L, id);
  lua_pushcclosure(L, h_function, 1);
  tocache(L, id);
}


int luaj_pushcached (void *Lv, int id) {
  lua_State *L = (lua_State *)Lv;
  lua_getfield(L, LUA_REGISTRYINDEX, HCACHE);
  if (lua_rawgeti(L, -1, id) == LUA_TNIL) {
    lua_pop(L, 2);
    return 0;
  }
  lua_remove(L, -2);
  return 1;
}


int luaj_getglobal (void *Lv, const char *name) {
  lua_State *L = (lua_State *)Lv;
  lua_pushglobaltable(L);
  lua_pushstring(L, name);
  lua_rawget(L, -2);
  lua_remove(L, -2);
  return luaj_type(L, -1);
}


void luaj_setglobal (void *Lv, const char *name) {
  lua_State *L = (lua_State *)Lv;
  lua_pushglobaltable(L);
  lua_pushstring(L, name);
  lua_pushvalue(L, -3);
  lua_rawset(L, -3);
  lua_pop(L, 2);
}

/* }====================================================== */


/*
** {======================================================
** Referencias y tablas
** =======================================================
*/

int luaj_ref (void *Lv, int idx) {
  lua_State *L = (lua_State *)Lv;
  int ref;
  idx = lua_absindex(L, idx);
  lua_getfield(L, LUA_REGISTRYINDEX, HREFS);
  lua_pushvalue(L, idx);
  if (lua_rawget(L, -2) == LUA_TNUMBER) {  /* ya tiene un numero? */
    ref = (int)lua_tointeger(L, -1);
    lua_pop(L, 2);
    return ref;
  }
  lua_pop(L, 1);
  lua_pushvalue(L, idx);
  ref = luaL_ref(L, LUA_REGISTRYINDEX);
  lua_pushvalue(L, idx);
  lua_pushinteger(L, ref);
  lua_rawset(L, -3);
  lua_pop(L, 1);
  return ref;
}


void luaj_getref (void *L, int ref) {
  lua_rawgeti((lua_State *)L, LUA_REGISTRYINDEX, ref);
}


void luaj_unref (void *Lv, int ref) {
  lua_State *L = (lua_State *)Lv;
  if (lua_rawgeti(L, LUA_REGISTRYINDEX, ref) != LUA_TNIL) {
    lua_getfield(L, LUA_REGISTRYINDEX, HREFS);
    lua_insert(L, -2);
    lua_pushnil(L);
    lua_rawset(L, -3);
  }
  lua_pop(L, 1);
  luaL_unref(L, LUA_REGISTRYINDEX, ref);
}


void luaj_newtable (void *L, int narr, int nrec) {
  lua_createtable((lua_State *)L, narr, nrec);
}
int luaj_rawgeti (void *L, int idx, int n) {
  lua_rawgeti((lua_State *)L, idx, n);
  return luaj_type(L, -1);
}
void luaj_rawseti (void *L, int idx, int n) {
  lua_rawseti((lua_State *)L, idx, n);
}


int luaj_rawgetfield (void *Lv, int idx, const char *k) {
  lua_State *L = (lua_State *)Lv;
  idx = lua_absindex(L, idx);
  lua_pushstring(L, k);
  lua_rawget(L, idx);
  return luaj_type(L, -1);
}


void luaj_rawsetfield (void *Lv, int idx, const char *k) {
  lua_State *L = (lua_State *)Lv;
  idx = lua_absindex(L, idx);
  lua_pushstring(L, k);
  lua_insert(L, -2);
  lua_rawset(L, idx);
}


int luaj_getmetafield (void *L, int idx, const char *k) {
  if (luaL_getmetafield((lua_State *)L, idx, k) == LUA_TNIL)
    return LUAJ_HNIL;
  return luaj_type(L, -1);
}


int luaj_rawlen (void *L, int idx) {
  return (int)lua_rawlen((lua_State *)L, idx);
}
int luaj_next (void *L, int idx) { return lua_next((lua_State *)L, idx); }


void luaj_collect (void *L) { lua_gc((lua_State *)L, LUA_GCCOLLECT); }
int luaj_memorykb (void *L) { return lua_gc((lua_State *)L, LUA_GCCOUNT); }


void luaj_traceback (void *L, void *from, const char *msg) {
  luaL_traceback((lua_State *)L, (from != NULL) ? (lua_State *)from
                                                : (lua_State *)L, msg, 0);
}

/* }====================================================== */
