/*
** luaj_haxe.h
** Puente entre LuaJ y Haxe (hxcpp, o JavaScript con Emscripten).
**
** No incluye nada de Lua a proposito: asi el codigo que genera hxcpp nunca ve
** el lua.h de LuaJ y no choca con el de LuaJIT (linc_luajit), que Psych usa
** para los .lua. Todo se maneja con void* (un lua_State) y numeros.
*/

#ifndef luaj_haxe_h
#define luaj_haxe_h

#ifdef __cplusplus
extern "C" {
#endif

/* tipos que devuelve luaj_type */
#define LUAJ_HNIL	0
#define LUAJ_HBOOLEAN	1
#define LUAJ_HNUMBER	2
#define LUAJ_HSTRING	3
#define LUAJ_HTABLE	4
#define LUAJ_HFUNCTION	5
#define LUAJ_HOBJECT	6	/* un objeto de Haxe */
#define LUAJ_HOTHER	7	/* corrutinas y otros */
#define LUAJ_HINTEGER	8	/* un numero entero */

/* lo que un script le pide a Haxe ('kind' de luaj_Dispatch) */
#define LUAJ_KCALL	0	/* funcion(...), Clase(...) */
#define LUAJ_KINDEX	1	/* objeto[clave] */
#define LUAJ_KNEWINDEX	2	/* objeto[clave] = valor */
#define LUAJ_KMETHOD	3	/* objeto:metodo(...); el nombre queda arriba de todo */
#define LUAJ_KTOSTRING	4
#define LUAJ_KLEN	5
#define LUAJ_KEQ	6
#define LUAJ_KITER	7	/* for ... in objeto */
#define LUAJ_KCONCAT	8

/*
** Devuelve cuantos valores dejo en la pila, o -1 si hubo un error (con el
** mensaje arriba de todo).
*/
typedef int (*luaj_Dispatch) (void *L, int kind, int id);

/* el recolector de basura de Lua ya no usa el objeto 'id' */
typedef void (*luaj_Release) (void *L, int id);

void luaj_setcallbacks (luaj_Dispatch dispatch, luaj_Release release);

/* 'dialect' es la suma de LUAJ_SYNTAX, LUAJ_X y LUAJ_COMPAT (ver luaj.h) */
void *luaj_newstate (int scriptid, int dialect);
void luaj_close (void *L);
int luaj_scriptid (void *L);
const char *luaj_version (void);
/* dialecto de un archivo por su extension (-1: no es de LuaJ) */
int luaj_dialectof (const char *filename);

/*
** Compila codigo. 0: deja la funcion en la pila; otro: deja el mensaje.
** 'length' < 0: hasta el '\0'. 'mode' como en lua_load (NULL: el del script).
*/
int luaj_load (void *L, const char *chunkname, const char *source, int length,
               const char *mode);
/* deja en la pila el preludio del puente (haxe/preludio.lua) */
int luaj_loadprelude (void *L);
/* 0: bien; otro: deja el error. nresults < 0: todos */
int luaj_pcall (void *L, int nargs, int nresults);
/* empieza a contar de nuevo el tiempo maximo de una llamada */
void luaj_newcall (void *L);
void luaj_timeout (void *L, double seconds);

int luaj_gettop (void *L);
void luaj_settop (void *L, int idx);
int luaj_absindex (void *L, int idx);
int luaj_checkstack (void *L, int size);
int luaj_type (void *L, int idx);

int luaj_toboolean (void *L, int idx);
double luaj_tonumber (void *L, int idx);
/* solo para textos (no convierte numeros); si no es un texto, NULL y -1 */
const char *luaj_tolstring (void *L, int idx, int *length);
/* id del objeto de Haxe (-1 si no es uno) */
int luaj_objectid (void *L, int idx);
/* id de la funcion de Haxe (-1 si es una funcion de Lua) */
int luaj_functionid (void *L, int idx);

void luaj_pushnil (void *L);
void luaj_pushboolean (void *L, int value);
void luaj_pushinteger (void *L, int value);
void luaj_pushnumber (void *L, double value);
void luaj_pushstring (void *L, const char *value);
void luaj_pushvalue (void *L, int idx);
void luaj_insert (void *L, int idx);
/* crea el valor para un objeto o una funcion de Haxe */
void luaj_pushobject (void *L, int id);
void luaj_pushfunction (void *L, int id);
/* pone el que ya se habia creado (0 si no hay) */
int luaj_pushcached (void *L, int id);

/* variables globales, sin metametodos */
int luaj_getglobal (void *L, const char *name);
void luaj_setglobal (void *L, const char *name);

/* guarda el valor (el mismo numero para la misma funcion o tabla) */
int luaj_ref (void *L, int idx);
void luaj_getref (void *L, int ref);
void luaj_unref (void *L, int ref);

void luaj_newtable (void *L, int narr, int nrec);
int luaj_rawgeti (void *L, int idx, int n);
void luaj_rawseti (void *L, int idx, int n);
int luaj_rawgetfield (void *L, int idx, const char *k);
void luaj_rawsetfield (void *L, int idx, const char *k);
/* deja en la pila el campo 'k' de la metatabla (si no hay, no deja nada) */
int luaj_getmetafield (void *L, int idx, const char *k);
int luaj_rawlen (void *L, int idx);
int luaj_next (void *L, int idx);

void luaj_collect (void *L);
int luaj_memorykb (void *L);
/* deja en la pila el mensaje con las funciones por las que paso */
void luaj_traceback (void *L, void *from, const char *msg);

#ifdef __cplusplus
}
#endif

#endif
