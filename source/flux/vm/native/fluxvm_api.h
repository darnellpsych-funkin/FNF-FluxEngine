/*
** fluxvm_api.h
** Puente entre Haxe (hxcpp, o JavaScript con Emscripten) y los lenguajes que
** corren en su propia maquina virtual: JavaScript (QuickJS-ng), Python
** (pocketpy) y, en el engine del juego base, AngelScript.
**
** Es el mismo para todos: cada lenguaje llena una tabla de funciones
** (fluxvm_Api) y desde Haxe se usa siempre igual, con una pila de valores como
** la de Lua. Este archivo no incluye nada de los lenguajes a proposito, asi el
** codigo que genera hxcpp nunca ve sus cabeceras.
**
** Ojo: no se puede llamar fluxvm.h. Windows y Mac no distinguen mayusculas, y
** las cabeceras que hace Haxe incluirian su propio FluxVM.h en vez de este.
**
** Los indices de la pila: 1 es el primero de la llamada actual y -1 el de
** arriba de todo.
*/

#ifndef fluxvm_api_h
#define fluxvm_api_h

/*
** Los lenguajes son C11, y Visual Studio lo tiene desde la version 2019 16.8.
** Con uno mas viejo el juego se compila igual, pero sin JavaScript ni Python.
*/
#if defined(_MSC_VER) && !defined(__clang__) && _MSC_VER < 1928
#define FLUXVM_OLD_COMPILER
#endif

#ifdef __cplusplus
extern "C" {
#endif

/* lenguajes (fluxvm_new) */
#define FLUXVM_JAVASCRIPT	1
#define FLUXVM_PYTHON	2
#define FLUXVM_ANGELSCRIPT	3

/* 'mode' de fluxvm_run */
#define FVM_SCRIPT	0
#define FVM_EXPRESSION	1	/* es una sola expresion, y se quiere su valor */
#define FVM_MODULE	2	/* JavaScript con import y export */

/* 'kind' de fluxvm_pushobject */
#define FVM_OOBJECT	0
#define FVM_OCLASS	1
#define FVM_OFUNCTION	2
#define FVM_OLIST	3	/* un Array de Haxe */
#define FVM_OMAP	4	/* un Map de Haxe */

/* tipos que devuelve fluxvm_type */
#define FVM_NONE	(-1)	/* no hay nada ahi */
#define FVM_NULL	0
#define FVM_BOOL	1
#define FVM_INT	2
#define FVM_NUMBER	3
#define FVM_STRING	4
#define FVM_LIST	5	/* una lista del script */
#define FVM_MAP	6	/* {clave: valor} del script */
#define FVM_FUNCTION	7	/* una funcion del script */
#define FVM_OBJECT	8	/* un objeto (o una clase) de Haxe */
#define FVM_HOSTFUNCTION	9	/* una funcion de Haxe */
#define FVM_OTHER	10	/* lo demas: un objeto de una clase del script, un generador... */

/* lo que un script le pide a Haxe ('kind' de fluxvm_Dispatch); en la pila: */
#define FVM_KCALL	0	/* argumentos...           -> resultado (funcion, o Clase(...)) */
#define FVM_KGET	1	/* clave                   -> valor; 0: no lo tiene; 2: es un metodo */
#define FVM_KSET	2	/* clave, valor            -> 1: listo; 0: no tiene ese campo */
#define FVM_KMETHOD	3	/* nombre, argumentos...   -> resultado */
#define FVM_KTOSTRING	4	/*                         -> texto */
#define FVM_KLENGTH	5	/*                         -> numero */
#define FVM_KEQUALS	6	/* otro                    -> booleano */
#define FVM_KITER	7	/*                         -> una lista con lo que tiene */
#define FVM_KGLOBAL	8	/* nombre                  -> valor; 0: no existe; 3: el valor no cambia (se puede guardar) */
#define FVM_KSETGLOBAL	9	/* nombre, valor           -> 1: era un campo del juego; 0: no */
#define FVM_KKEYS	10	/*                         -> una lista con los nombres de sus campos */
#define FVM_KSUPER	11	/* nombre, argumentos...   -> resultado (el metodo de la clase del juego) */
#define FVM_KEXTEND	12	/* metodos, argumentos...  -> el objeto de una clase del script que hereda de 'id' */
#define FVM_KLINK	13	/* objeto del script       (el que le corresponde al objeto de Haxe 'id') */
#define FVM_KPRINT	14	/* texto                   ('id' es 0: normal, 1: aviso, 2: error, 3: un error y por donde paso) */
#define FVM_KMODULE	15	/* nombre, archivo que lo pide -> ruta, codigo; 0: no existe */
#define FVM_KHAS	16	/* clave                   -> 1: lo tiene; 0: no ('id' 0: las variables que no son del script) */
#define FVM_KHASMETHOD	17	/* nombre                  -> 1: los objetos de la clase 'id' tienen ese metodo; 0: no */
#define FVM_KINSTANCE	18	/* valor                   -> 1: es de la clase 'id'; 0: no */
#define FVM_KLISTEN	19	/* nombre                  (el script espera ese evento, aunque no tenga una funcion con ese nombre) */
#define FVM_KDESCRIBE	20	/*                         -> que es el objeto (su clase), para un mensaje de error */

/*
** Devuelve cuantos valores dejo arriba de la pila (o 0 / 2, ver arriba), o -1
** si hubo un error (con el mensaje arriba de todo).
*/
typedef int (*fluxvm_Dispatch) (void *vm, int kind, int id);

/* el script ya no usa el objeto 'id' */
typedef void (*fluxvm_Release) (void *vm, int id);

typedef struct fluxvm_Api {
  void (*close) (void *vm);
  int (*run) (void *vm, const char *name, const char *source, int mode);
  int (*call) (void *vm, int nargs);
  int (*callmethod) (void *vm, const char *name, int nargs);
  void (*jobs) (void *vm);
  int (*gettop) (void *vm);
  void (*settop) (void *vm, int idx);
  int (*type) (void *vm, int idx);
  int (*toboolean) (void *vm, int idx);
  double (*tonumber) (void *vm, int idx);
  const char *(*tostring) (void *vm, int idx, int *length);
  int (*objectid) (void *vm, int idx);
  void (*pushnull) (void *vm);
  void (*pushboolean) (void *vm, int value);
  void (*pushinteger) (void *vm, int value);
  void (*pushnumber) (void *vm, double value);
  void (*pushstring) (void *vm, const char *value);
  void (*pushvalue) (void *vm, int idx);
  void (*pushobject) (void *vm, int id, int kind);
  int (*pushcached) (void *vm, int id);
  int (*getglobal) (void *vm, const char *name);
  void (*setglobal) (void *vm, const char *name);
  int (*ref) (void *vm, int idx);
  void (*getref) (void *vm, int ref);
  void (*unref) (void *vm, int ref);
  void (*newlist) (void *vm);
  void (*newmap) (void *vm);
  int (*length) (void *vm, int idx);
  void (*geti) (void *vm, int idx, int i);
  void (*append) (void *vm, int idx);
  int (*getkey) (void *vm, int idx, const char *key);
  void (*setkey) (void *vm, int idx, const char *key);
  void (*keys) (void *vm, int idx);
  void (*collect) (void *vm);
  int (*memorykb) (void *vm);
} fluxvm_Api;

/* lo primero de cada maquina virtual */
typedef struct fluxvm_Base {
  const fluxvm_Api *api;
  int scriptid;
  int depth;	/* cuantas llamadas de Haxe al script hay ahora */
  double limit;	/* tiempo maximo de una llamada, en segundos (0: sin limite) */
  double deadline;
} fluxvm_Base;

/* lo que se le pide a Haxe (cada lenguaje lo llama con su pila ya lista) */
extern fluxvm_Dispatch fluxvm_dispatch;
extern fluxvm_Release fluxvm_release;
double fluxvm_time (void);

void fluxvm_setcallbacks (fluxvm_Dispatch dispatch, fluxvm_Release release);
/* NULL si este juego se compilo sin ese lenguaje */
void *fluxvm_new (int language, int scriptid);
void fluxvm_close (void *vm);
int fluxvm_scriptid (void *vm);
const char *fluxvm_version (int language);

/*
** Corre codigo. 0: bien, con el resultado arriba de la pila; otro: hubo un
** error, con el mensaje y despues por donde paso (los dos son textos).
*/
int fluxvm_run (void *vm, const char *name, const char *source, int mode);
/* la pila tiene la funcion y sus argumentos; el resultado, como fluxvm_run */
int fluxvm_call (void *vm, int nargs);
/* la pila tiene el objeto y los argumentos */
int fluxvm_callmethod (void *vm, const char *name, int nargs);
/* lo que quedo pendiente (promesas) */
void fluxvm_jobs (void *vm);
void fluxvm_timeout (void *vm, double seconds);

int fluxvm_gettop (void *vm);
void fluxvm_settop (void *vm, int idx);
int fluxvm_type (void *vm, int idx);
int fluxvm_toboolean (void *vm, int idx);
double fluxvm_tonumber (void *vm, int idx);
/* solo para textos; si no es un texto, NULL y -1. Vale hasta la proxima llamada */
const char *fluxvm_tostring (void *vm, int idx, int *length);
/* id del objeto o de la funcion de Haxe (-1 si no es uno) */
int fluxvm_objectid (void *vm, int idx);

void fluxvm_pushnull (void *vm);
void fluxvm_pushboolean (void *vm, int value);
void fluxvm_pushinteger (void *vm, int value);
void fluxvm_pushnumber (void *vm, double value);
void fluxvm_pushstring (void *vm, const char *value);
void fluxvm_pushvalue (void *vm, int idx);
/* 'kind' es uno de FVM_O... */
void fluxvm_pushobject (void *vm, int id, int kind);
/* pone el que ya se habia creado (0 si no hay) */
int fluxvm_pushcached (void *vm, int id);

/* una variable del script; FVM_NONE (y no deja nada) si no existe */
int fluxvm_getglobal (void *vm, const char *name);
void fluxvm_setglobal (void *vm, const char *name);

/* guarda el valor para despues (con getref) */
int fluxvm_ref (void *vm, int idx);
void fluxvm_getref (void *vm, int ref);
void fluxvm_unref (void *vm, int ref);

void fluxvm_newlist (void *vm);
void fluxvm_newmap (void *vm);
int fluxvm_length (void *vm, int idx);
void fluxvm_geti (void *vm, int idx, int i);
/* agrega a la lista 'idx' (o pone en su clave) el valor de arriba, y lo saca */
void fluxvm_append (void *vm, int idx);
void fluxvm_setkey (void *vm, int idx, const char *key);
/* FVM_NONE (y no deja nada) si no la tiene */
int fluxvm_getkey (void *vm, int idx, const char *key);
/* deja una lista con las claves */
void fluxvm_keys (void *vm, int idx);

void fluxvm_collect (void *vm);
int fluxvm_memorykb (void *vm);

#ifdef __cplusplus
}
#endif

#endif
