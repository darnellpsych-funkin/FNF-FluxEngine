/*
** luaj.h
** LuaJ: el addon de Lua para Friday Night Funkin' (V-Slice, P-Slice y
** Psych Engine). Es la VM oficial de Lua 5.5 con sintaxis extra.
**
** Este archivo tiene lo que LuaJ agrega a la API de C de Lua. Con el
** dialecto en 0 (el valor de una VM nueva) todo funciona igual que el
** Lua oficial.
*/

#ifndef luaj_h
#define luaj_h

#include "lua.h"


#define LUAJ_VERSION	"0.2.1"
#define LUAJ_RELEASE	"LuaJ " LUAJ_VERSION


/*
** Dialectos (se pueden sumar):
**
** LUAJ_SYNTAX  sintaxis de los .luaj: +=, !=, continue, textos con
**              variables, x -> x * 2, valores por defecto, a?.b, a ?? b...
** LUAJ_X       sintaxis de los .luajx: class, switch, try, import...
** LUAJ_COMPAT  se comporta como Lua 5.1 / LuaJIT donde cambia algo que
**              usan los scripts de los mods (5.0 se escribe "5", se puede
**              asignar la variable de un 'for', los decimales se aceptan
**              donde va un entero...)
*/
#define LUAJ_SYNTAX	1
#define LUAJ_X		2
#define LUAJ_COMPAT	4

/* dialecto de cada extension */
#define LUAJ_LUA	(LUAJ_COMPAT)				/* .lua */
#define LUAJ_NORMAL	(LUAJ_COMPAT | LUAJ_SYNTAX)		/* .luaj */
#define LUAJ_EXPANDED	(LUAJ_COMPAT | LUAJ_SYNTAX | LUAJ_X)	/* .luajx */


/*
** Cambia el dialecto de la VM (el que usan 'load', 'require', etc.) y
** devuelve el que tenia. Con -1 solo lo devuelve.
**
** Para elegir el dialecto de un solo script se usa el 'mode' de lua_load:
** "j" = LUAJ_SYNTAX, "x" = LUAJ_SYNTAX | LUAJ_X, "l" = sin sintaxis extra
** (por ejemplo "tx" para cargar el texto de un .luajx).
*/
LUA_API int (lua_jdialect) (lua_State *L, int dialect);


/*
** Tiempo maximo (en segundos) que puede tardar un script cada vez que el
** engine lo llama. Si se pasa, el script da el error "script timeout" (asi
** un bucle que no termina no cuelga el juego). 0 es sin limite.
** 'lua_jnewcall' empieza a contar de nuevo: se usa antes de cada llamada.
*/
LUA_API void (lua_jtimeout) (lua_State *L, lua_Number seconds);
LUA_API void (lua_jnewcall) (lua_State *L);


/*
** Funciones internas que usa el codigo que genera el compilador. Estan en
** la tabla LUAJ_LIB del registro, en estas posiciones.
*/
#define LUAJ_LIB	"LuaJ"

#define LUAJ_BTEXT	1	/* textos con variables: `Hola {nombre}` */
#define LUAJ_BFORMAT	2	/* `{puntos, "%.2f"}` */
#define LUAJ_BTRY	3	/* try ... catch ... finally */
#define LUAJ_BUNPACK	4	/* 'return' dentro de un try */
#define LUAJ_BCLASS	5	/* class A extends B */
#define LUAJ_BFIELD	6	/* campos de una clase */
#define LUAJ_BPROP	7	/* 'get' y 'set' de una clase */
#define LUAJ_BIMPORT	8	/* import a.b.C */
#define LUAJ_BBIND	9	/* objeto.metodo: el metodo unido al objeto */
#define LUAJ_BBOUND	10	/* tabla con los que ya se unieron */
#define LUAJ_NLIB	10


/*
** Abre la biblioteca de LuaJ (se llama despues de luaL_openlibs) y deja
** puesto el dialecto dado.
*/
LUA_API void (luaL_openluaj) (lua_State *L, int dialect);

/* Dialecto que le toca a un archivo por su extension (-1 si no es de LuaJ) */
LUA_API int (luaL_jdialectof) (const char *filename);


#endif
