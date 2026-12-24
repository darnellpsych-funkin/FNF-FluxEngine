/*
** ljlib.c
** Biblioteca de LuaJ: las funciones que usa el codigo compilado (textos,
** try, clases...) y las que se agregan a los scripts. La mayor parte esta
** escrita en Lua, en ljprelude.lua (ljprelude.h es ese mismo archivo como
** texto de C; se genera con herramientas/incrustar.lua).
*/

#define ljlib_c
#define LUA_LIB

#include "lprefix.h"


#include <stdio.h>
#include <string.h>

#include "lua.h"

#include "lauxlib.h"
#include "lualib.h"
#include "luaj.h"
#include "llimits.h"


static const char prelude[] =
#include "ljprelude.h"
;


/*
** `Puntos: {puntos}`: une los pedazos
*/
static int jl_text (lua_State *L) {
  int n = lua_gettop(L);
  int i;
  for (i = 1; i <= n; i++) {
    int t = lua_type(L, i);
    if (t != LUA_TSTRING && t != LUA_TNUMBER) {
      luaL_tolstring(L, i, NULL);
      lua_replace(L, i);
    }
  }
  if (n == 1) lua_tostring(L, 1);
  else lua_concat(L, n);
  return 1;
}


/*
** `{valor, formato}`: el formato puede ser el de string.format ("%.2f"),
** el mismo sin el '%' (".2f") o la cantidad de decimales (2)
*/
static int jl_format (lua_State *L) {
  luaL_checkany(L, 2);
  lua_settop(L, 2);
  if (lua_type(L, 2) == LUA_TNUMBER)
    lua_pushfstring(L, "%%.%df", (int)luaL_checkinteger(L, 2));
  else {
    const char *fmt = luaL_checkstring(L, 2);
    if (strchr(fmt, '%') == NULL) lua_pushfstring(L, "%%%s", fmt);
    else lua_pushvalue(L, 2);
  }
  lua_replace(L, 2);
  lua_pushvalue(L, lua_upvalueindex(1));  /* string.format */
  lua_insert(L, 1);  /* string.format, valor, formato */
  lua_insert(L, 2);  /* string.format, formato, valor */
  lua_call(L, 2, 1);
  return 1;
}


/*
** dialect([nuevo]): dialecto de la VM
*/
static int jl_dialect (lua_State *L) {
  lua_pushinteger(L, lua_jdialect(L, (int)luaL_optinteger(L, 1, -1)));
  return 1;
}


static int jl_dialectof (lua_State *L) {
  lua_pushinteger(L, luaL_jdialectof(luaL_checkstring(L, 1)));
  return 1;
}


LUA_API int luaL_jdialectof (const char *filename) {
  static const struct { const char *ext; int dialect; } list[] = {
    {".luaj", LUAJ_NORMAL},
    {".luajg", LUAJ_NORMAL},  /* global: en los menus y en las canciones */
    {".luajx", LUAJ_EXPANDED},
    {".luajgx", LUAJ_EXPANDED},
    {".luajxx", LUAJ_EXPANDED},  /* con modcharts, charts y 3D */
    {".lua", LUAJ_LUA},
    {NULL, 0}
  };
  const char *ext = strrchr(filename, '.');
  int i;
  if (ext != NULL) {
    for (i = 0; list[i].ext != NULL; i++) {
      const char *a = ext;
      const char *b = list[i].ext;
      /* sin importar las mayusculas */
      while (*a != '\0' && ((*a >= 'A' && *a <= 'Z') ? *a + 32 : *a) == *b) {
        a++; b++;
      }
      if (*a == '\0' && *b == '\0') return list[i].dialect;
    }
  }
  return -1;
}


LUA_API void luaL_openluaj (lua_State *L, int dialect) {
  lua_jdialect(L, 0);  /* el preludio usa la sintaxis de Lua */
  lua_createtable(L, LUAJ_NLIB, 0);
  lua_pushcfunction(L, jl_text);
  lua_rawseti(L, -2, LUAJ_BTEXT);
  if (lua_getglobal(L, LUA_STRLIBNAME) == LUA_TTABLE) {
    lua_getfield(L, -1, "format");
    lua_pushcclosure(L, jl_format, 1);
    lua_rawseti(L, -3, LUAJ_BFORMAT);
  }
  lua_pop(L, 1);
  lua_pushcfunction(L, jl_dialect);
  lua_setfield(L, -2, "dialect");
  lua_pushcfunction(L, jl_dialectof);
  lua_setfield(L, -2, "dialectof");
  lua_pushliteral(L, LUAJ_VERSION);
  lua_setfield(L, -2, "version");
  if (luaL_loadbufferx(L, prelude, sizeof(prelude) - 1, "=LuaJ", "t")
      != LUA_OK)
    lua_error(L);
  lua_pushvalue(L, -2);
  lua_call(L, 1, 0);
  lua_setfield(L, LUA_REGISTRYINDEX, LUAJ_LIB);
  lua_jdialect(L, dialect);
}
