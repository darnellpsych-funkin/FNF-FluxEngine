/*
** ljvm.c
** Partes de LuaJ que van dentro de la VM: leer el codigo completo antes de
** compilarlo, las funciones internas del registro y 'for ... in tabla'.
*/

#define ljvm_c
#define LUA_CORE

#include "lprefix.h"


#include <string.h>
#include <time.h>

#include "lua.h"
#include "luaj.h"

#include "lapi.h"
#include "ldebug.h"
#include "ldo.h"
#include "lfunc.h"
#include "lgc.h"
#include "ljvm.h"
#include "lmem.h"
#include "lobject.h"
#include "lstate.h"
#include "lstring.h"
#include "ltable.h"
#include "lvm.h"
#include "lzio.h"


int luaJ_dialect (lua_State *L, const char *mode) {
  int dialect = G(L)->luaj;
  if (mode != NULL) {
    if (strchr(mode, 'l') != NULL)
      dialect &= ~(LUAJ_SYNTAX | LUAJ_X);
    if (strchr(mode, 'j') != NULL)
      dialect = (dialect & ~LUAJ_X) | LUAJ_SYNTAX;
    if (strchr(mode, 'x') != NULL)
      dialect |= LUAJ_SYNTAX | LUAJ_X;
  }
  return dialect;
}


/*
** Lector de un texto que ya se leyo completo
*/
static const char *noreader (lua_State *L, void *ud, size_t *size) {
  UNUSED(L); UNUSED(ud);
  *size = 0;
  return NULL;
}


static void addbytes (lua_State *L, Mbuffer *b, const char *s, size_t n) {
  if (n > luaZ_sizebuffer(b) - luaZ_bufflen(b)) {
    size_t size = luaZ_sizebuffer(b);
    if (l_unlikely(n > MAX_SIZE / 4 || size > MAX_SIZE / 4))
      luaM_toobig(L);
    size = (size * 2 > size + n) ? size * 2 : size + n;
    luaZ_resizebuffer(L, b, size);
  }
  if (n > 0) {
    memcpy(luaZ_buffer(b) + luaZ_bufflen(b), s, n);
    luaZ_bufflen(b) += n;
  }
}


/*
** Asi el analizador puede mirar todo lo que necesite hacia adelante. El
** primer caracter ya estaba leido.
*/
void luaJ_wholesource (lua_State *L, ZIO *z, Mbuffer *b, int firstchar) {
  char c = cast_char(firstchar);
  luaZ_resetbuffer(b);
  if (firstchar == EOZ) return;  /* texto vacio */
  addbytes(L, b, &c, 1);
  for (;;) {
    addbytes(L, b, z->p, z->n);
    if (luaZ_fill(z) == EOZ) break;
    z->n++;  /* 'luaZ_fill' leyo el primer byte; lo devuelve */
    z->p--;
  }
  z->reader = noreader;
  z->p = luaZ_buffer(b) + 1;
  z->n = luaZ_bufflen(b) - 1;
}


Table *luaJ_lib (lua_State *L) {
  TValue v;
  TString *name = luaS_newliteral(L, LUAJ_LIB);
  if (ttistable(&G(L)->l_registry) &&
      !tagisempty(luaH_getstr(hvalue(&G(L)->l_registry), name, &v)) &&
      ttistable(&v))
    return hvalue(&v);
  return NULL;
}


int luaJ_libget (lua_State *L, int n, TValue *res) {
  Table *lib = luaJ_lib(L);
  return (lib != NULL && !tagisempty(luaH_getint(lib, n, res)));
}


int luaJ_libindex (lua_State *L, const TValue *func) {
  int n;
  for (n = 1; n <= LUAJ_NLIB; n++) {
    TValue v;
    if (luaJ_libget(L, n, &v) && luaV_rawequalobj(&v, func))
      return n;
  }
  return 0;
}


/*
** {======================================================
** for ... in tabla
** =======================================================
*/

/*
** Recorre una tabla: primero 1, 2, 3... en orden y despues lo demas. El
** upvalue es nil en la primera parte; en la segunda es la cantidad de
** elementos que ya salieron.
*/
static int tableiter (lua_State *L) {
  lua_Integer n;
  lua_settop(L, 2);
  if (lua_type(L, lua_upvalueindex(1)) == LUA_TNIL) {
    lua_Integer i = lua_tointeger(L, 2) + 1;  /* la primera vez es nil: 0 */
    if (lua_rawgeti(L, 1, i) != LUA_TNIL) {
      lua_pushinteger(L, i);
      lua_insert(L, -2);
      return 2;
    }
    n = i - 1;
    lua_pushinteger(L, n);
    lua_replace(L, lua_upvalueindex(1));
    lua_settop(L, 1);
    if (n > 0 && l_castS2U(n) <= hvalue(s2v(L->ci->func.p + 1))->asize)
      lua_pushinteger(L, n);  /* sigue justo despues de esa parte */
    else
      lua_pushnil(L);
  }
  else
    n = lua_tointeger(L, lua_upvalueindex(1));
  while (lua_next(L, 1)) {
    if (lua_isinteger(L, -2)) {
      lua_Integer k = lua_tointeger(L, -2);
      if (1 <= k && k <= n) {  /* ya salio en la primera parte? */
        lua_pop(L, 1);
        continue;
      }
    }
    return 2;
  }
  lua_pushnil(L);
  return 1;
}


static int getmeta (lua_State *L, const TValue *o, const char *event,
                    TValue *res) {
  Table *mt;
  switch (ttypetag(o)) {
    case LUA_VTABLE: mt = hvalue(o)->metatable; break;
    case LUA_VUSERDATA: mt = uvalue(o)->metatable; break;
    default: mt = G(L)->mt[ttype(o)];
  }
  return (mt != NULL &&
          !tagisempty(luaH_getstr(mt, luaS_new(L, event), res)));
}


/*
** 'ra' tiene el valor que se escribio despues del 'in'. Deja la funcion
** que lo recorre, el estado, el valor inicial y el valor que se cierra al
** terminar. Si no sabe recorrerlo no cambia nada (y el bucle va a dar el
** error de siempre).
*/
void luaJ_forprep (lua_State *L, StkId ra) {
  TValue f;
  if (getmeta(L, s2v(ra), "__iter", &f) ||
      getmeta(L, s2v(ra), "__pairs", &f)) {
    ptrdiff_t r = savestack(L, ra);
    StkId func;
    int i;
    luaD_checkstack(L, 5);
    func = L->top.p;
    setobj2s(L, func, &f);
    setobjs2s(L, func + 1, restorestack(L, r));
    L->top.p = func + 2;
    luaD_callnoyield(L, func, 4);
    ra = restorestack(L, r);
    for (i = 0; i < 4; i++)
      setobjs2s(L, ra + i, L->top.p - 4 + i);
    L->top.p -= 4;
  }
  else if (ttistable(s2v(ra)) && !getmeta(L, s2v(ra), "__call", &f)) {
    CClosure *iter = luaF_newCclosure(L, 1);
    iter->f = tableiter;
    setnilvalue(&iter->upvalue[0]);
    setobjs2s(L, ra + 1, ra);
    setclCvalue(L, s2v(ra), iter);
    setnilvalue(s2v(ra + 2));
    setnilvalue(s2v(ra + 3));
  }
}

/* }====================================================== */


void luaJ_init (lua_State *L) {
  TString *ts = luaS_newliteral(L, "__methods");
  luaC_fix(L, obj2gco(ts));  /* no se borra nunca */
  G(L)->jmethods = ts;
  ts = luaS_newliteral(L, "__class");
  luaC_fix(L, obj2gco(ts));
  G(L)->jclass = ts;
}


/*
** Metodos de los objetos del engine: 'objeto:metodo(...)' llama a una sola
** funcion de C, que recibe el objeto, los valores y (en su upvalue) el
** nombre del metodo. Asi no hay que buscar primero el metodo en el objeto y
** despues llamarlo. '__methods' es una tabla con esa funcion en la posicion
** 1; aca se agregan los nombres que ya se usaron.
*/
int luaJ_method (lua_State *L, Table *mt, TString *key, StkId res) {
  TValue v, name;
  Table *methods;
  CClosure *f;
  if (tagisempty(luaH_getshortstr(mt, G(L)->jmethods, &v)) || !ttistable(&v))
    return 0;
  methods = hvalue(&v);
  if (!tagisempty(luaH_getshortstr(methods, key, &v))) {
    setobj2s(L, res, &v);
    return 1;
  }
  if (tagisempty(luaH_getint(methods, 1, &v)) || !ttislcf(&v))
    return 0;
  f = luaF_newCclosure(L, 1);
  f->f = fvalue(&v);
  setsvalue(L, &name, key);
  setobj(L, &f->upvalue[0], &name);
  setclCvalue(L, s2v(res), f);  /* queda en la pila */
  luaH_set(L, methods, &name, s2v(res));
  luaC_barrierback(L, obj2gco(methods), s2v(res));
  return 1;
}


/*
** 'ra' tiene un metodo (una funcion con 'self' de un .luajx) que se leyo con
** 'objeto.metodo'. Si el objeto es de una clase, queda en 'ra' el metodo
** unido a ese objeto, como en Haxe: 'objeto.metodo(x)' es lo mismo que
** 'objeto:metodo(x)', y 'this.metodo' se puede pasar como cualquier otra
** funcion. Los que ya se unieron estan en la tabla LUAJ_BBOUND
** (objeto -> metodo -> funcion).
*/
void luaJ_bind (lua_State *L, const TValue *obj, StkId ra) {
  TValue v;
  Table *mt = ttistable(obj) ? hvalue(obj)->metatable : NULL;
  if (mt == NULL || tagisempty(luaH_getshortstr(mt, G(L)->jclass, &v)))
    return;  /* no es un objeto de una clase */
  if (luaJ_libget(L, LUAJ_BBOUND, &v) && ttistable(&v) &&
      !tagisempty(luaH_get(hvalue(&v), obj, &v)) && ttistable(&v) &&
      !tagisempty(luaH_get(hvalue(&v), s2v(ra), &v))) {
    setobj2s(L, ra, &v);
  }
  else if (luaJ_libget(L, LUAJ_BBIND, &v)) {
    ptrdiff_t r = savestack(L, ra);
    StkId func = L->top.p;
    setobj2s(L, func, &v);
    setobj2s(L, func + 1, obj);
    setobjs2s(L, func + 2, ra);
    L->top.p = func + 3;
    luaD_callnoyield(L, func, 1);
    ra = restorestack(L, r);
    L->top.p--;
    setobjs2s(L, ra, L->top.p);
  }
}


/*
** {======================================================
** Tiempo maximo de una llamada
** =======================================================
*/

void luaJ_checktime (lua_State *L) {
  global_State *g = G(L);
  if (g->jtimeout > 0) {
    double now = cast(double, clock()) / CLOCKS_PER_SEC;
    if (g->jtimed != g->jcalls) {  /* es una llamada nueva? */
      g->jtimed = g->jcalls;
      g->jstart = now;
    }
    else if (now - g->jstart > g->jtimeout) {
      g->jstart = now;  /* le da tiempo a lo que atrape el error */
      luaG_runerror(L, "script timeout");
    }
  }
}


LUA_API void lua_jtimeout (lua_State *L, lua_Number seconds) {
  lua_lock(L);
  G(L)->jtimeout = cast(double, seconds);
  G(L)->jcalls++;
  lua_unlock(L);
}


LUA_API void lua_jnewcall (lua_State *L) {
  G(L)->jcalls++;
}

/* }====================================================== */
