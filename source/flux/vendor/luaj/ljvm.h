/*
** ljvm.h
** Partes de LuaJ que van dentro de la VM
*/

#ifndef ljvm_h
#define ljvm_h

#include "luaj.h"
#include "lobject.h"
#include "lzio.h"


/* dialecto para cargar un texto con ese 'mode' */
LUAI_FUNC int luaJ_dialect (lua_State *L, const char *mode);

/* deja todo el codigo que falta leer de 'z' en un solo bloque de memoria */
LUAI_FUNC void luaJ_wholesource (lua_State *L, ZIO *z, Mbuffer *b,
                                 int firstchar);

/* tabla LUAJ_LIB del registro (NULL si no se abrio la biblioteca) */
LUAI_FUNC Table *luaJ_lib (lua_State *L);

/* funcion 'n' de esa tabla (devuelve 0 si no esta) */
LUAI_FUNC int luaJ_libget (lua_State *L, int n, TValue *res);

/* posicion de una funcion en esa tabla (0 si no esta) */
LUAI_FUNC int luaJ_libindex (lua_State *L, const TValue *func);

/* 'for ... in' con algo que no es una funcion (una tabla, por ejemplo) */
LUAI_FUNC void luaJ_forprep (lua_State *L, StkId ra);

LUAI_FUNC void luaJ_init (lua_State *L);

/* 'objeto:metodo' de un userdata que tiene '__methods' en su metatabla */
LUAI_FUNC int luaJ_method (lua_State *L, Table *mt, TString *key, StkId res);

/* 'objeto.metodo' con un objeto de una clase: une el metodo al objeto */
LUAI_FUNC void luaJ_bind (lua_State *L, const TValue *obj, StkId ra);

/* da un error si la llamada ya tardo mas de lo permitido */
LUAI_FUNC void luaJ_checktime (lua_State *L);

#endif
