/*
** fluxvm_js.c
** JavaScript para fluxvm_api.h, con QuickJS-ng (source/flux/vendor/quickjs, MIT).
**
** Los objetos de Haxe son objetos "exoticos" de QuickJS: cada vez que el script
** lee, cambia o llama algo de uno se lo pide a Haxe, asi no hay copias. Lo que
** el script le agrega y en Haxe no existe queda en 'extras'.
*/

#include "fluxvm_api.h"

#ifndef FLUXVM_OLD_COMPILER
#include "quickjs.h"

#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef struct JsVM {
  fluxvm_Base b;
  JSRuntime *rt;
  JSContext *ctx;
  JSValue *stack;	/* [base, top) es de la llamada actual */
  int top, base, size;
  JSValue *refs;
  int nrefs, sizerefs, freeref;
  JSValue refmap;	/* Map: funcion -> su numero en refs */
  JSValue *cache;	/* el objeto de cada id; no cuenta como referencia */
  int sizecache;
  JSValue listproto;	/* Array.prototype con lo de los Array de Haxe */
  JSValue rejected;	/* promesas que fallaron y nadie atajo: [promesa, error, ...] */
  JSValue *pinned;	/* los objetos con 'extras': si se soltaran, se perderian */
  int npinned, sizepinned;
  const char *text;	/* el ultimo tostring */
  int closing;
} JsVM;

/* lo que tiene adentro cada objeto de Haxe */
typedef struct Host {
  int id;
  int linked;	/* es de una clase del script: Haxe lo tiene hasta que se destruye */
  JSValue extras;	/* lo que le agrego el script, o undefined */
} Host;

static JSClassID class_object, class_type, class_function, class_list, class_global, class_super;

#define vmof(ctx)	((JsVM *)JS_GetRuntimeOpaque(JS_GetRuntime(ctx)))

/* ------------------------------------------------------------------
** La pila
** ------------------------------------------------------------------ */

static JSValue *at (JsVM *vm, int idx) {
  int i = idx > 0 ? vm->base + idx - 1 : vm->top + idx;
  return (idx != 0 && i >= vm->base && i < vm->top) ? &vm->stack[i] : NULL;
}

static void push (JsVM *vm, JSValue v) {
  if (vm->top >= vm->size) {
    vm->size = vm->size * 2 + 64;
    vm->stack = (JSValue *)realloc(vm->stack, sizeof(JSValue) * (size_t)vm->size);
  }
  vm->stack[vm->top++] = v;
}

static JSValue pop (JsVM *vm) {
  return vm->top > vm->base ? vm->stack[--vm->top] : JS_UNDEFINED;
}

static void drop (JsVM *vm, int top) {
  while (vm->top > top) JS_FreeValue(vm->ctx, vm->stack[--vm->top]);
}

/* ------------------------------------------------------------------
** Pedirle algo a Haxe
** ------------------------------------------------------------------ */

typedef struct Call { int base, top; } Call;

static Call begin (JsVM *vm) {
  Call c;
  c.base = vm->base;
  c.top = vm->top;
  vm->base = vm->top;
  return c;
}

/*
** Devuelve lo mismo que fluxvm_dispatch. Con 'result', deja ahi el valor de
** arriba. Si hubo un error lo tira en JavaScript.
*/
static int ask (JsVM *vm, Call c, int kind, int id, JSValue *result) {
  int n = -1;
  if (result) *result = JS_UNDEFINED;
  if (vm->closing)
    JS_ThrowPlainError(vm->ctx, "el script ya se cerro");
  else {
    n = fluxvm_dispatch(vm, kind, id);
    if (n < 0) {
      const char *msg = vm->top > vm->base ? JS_ToCString(vm->ctx, vm->stack[vm->top - 1]) : NULL;
      JS_ThrowPlainError(vm->ctx, "%s", msg ? msg : "error");
      if (msg) JS_FreeCString(vm->ctx, msg);
    }
    else if (result && n > 0 && vm->top > vm->base)
      *result = vm->stack[--vm->top];
  }
  drop(vm, c.top);
  vm->base = c.base;
  return n;
}

static void pushargs (JsVM *vm, int argc, JSValueConst *argv) {
  int i;
  for (i = 0; i < argc; i++) push(vm, JS_DupValue(vm->ctx, argv[i]));
}

/* ------------------------------------------------------------------
** Objetos de Haxe
** ------------------------------------------------------------------ */

static Host *hostof (JSValueConst v) {
  JSClassID id;
  void *p;
  if (!JS_IsObject(v)) return NULL;
  p = JS_GetAnyOpaque(v, &id);
  return (id == class_object || id == class_type || id == class_function || id == class_list) ? (Host *)p : NULL;
}

static void host_finalizer (JSRuntime *rt, JSValueConst val) {
  JsVM *vm = (JsVM *)JS_GetRuntimeOpaque(rt);
  Host *h = hostof(val);
  if (!h) return;
  if (h->id > 0 && h->id < vm->sizecache) vm->cache[h->id] = JS_UNDEFINED;
  JS_FreeValueRT(rt, h->extras);
  if (h->id > 0) fluxvm_release(vm, h->id);
  js_free_rt(rt, h);
}

static void host_mark (JSRuntime *rt, JSValueConst val, JS_MarkFunc *mark) {
  Host *h = hostof(val);
  if (h) JS_MarkValue(rt, h->extras, mark);
}

static JSValue newhost (JsVM *vm, int id, JSClassID cls, JSValueConst proto) {
  JSContext *ctx = vm->ctx;
  Host *h;
  JSValue obj = JS_IsUndefined(proto) ? JS_NewObjectClass(ctx, cls) : JS_NewObjectProtoClass(ctx, proto, cls);
  if (JS_IsException(obj)) return obj;
  h = (Host *)js_malloc(ctx, sizeof(Host));
  h->id = id;
  h->linked = 0;
  h->extras = JS_UNDEFINED;
  JS_SetOpaque(obj, h);
  if (id >= vm->sizecache) {
    int i, size = id * 2 + 64;
    vm->cache = (JSValue *)realloc(vm->cache, sizeof(JSValue) * (size_t)size);
    for (i = vm->sizecache; i < size; i++) vm->cache[i] = JS_UNDEFINED;
    vm->sizecache = size;
  }
  vm->cache[id] = obj;
  return obj;
}

static JSValueConst extrasof (JSContext *ctx, JSValueConst obj, Host *h) {
  if (JS_IsUndefined(h->extras)) {
    JsVM *vm = vmof(ctx);
    h->extras = JS_NewObjectProto(ctx, JS_NULL);
    if (!h->linked) {
      if (vm->npinned >= vm->sizepinned) {
        vm->sizepinned = vm->sizepinned * 2 + 32;
        vm->pinned = (JSValue *)realloc(vm->pinned, sizeof(JSValue) * (size_t)vm->sizepinned);
      }
      vm->pinned[vm->npinned++] = JS_DupValue(ctx, obj);
    }
  }
  return h->extras;
}

/* la clave como la quiere Haxe: un texto o, en una lista, un numero. 0 si es un simbolo */
static int pushkey (JsVM *vm, JSAtom prop) {
  JSContext *ctx = vm->ctx;
  JSValue key = JS_AtomToValue(ctx, prop);
  const char *s;
  size_t len, i;
  if (!JS_IsString(key)) {
    JS_FreeValue(ctx, key);
    return 0;
  }
  s = JS_ToCStringLen(ctx, &len, key);
  if (s && len > 0 && len < 10) {
    int n = 0;
    for (i = 0; i < len && s[i] >= '0' && s[i] <= '9'; i++) n = n * 10 + (s[i] - '0');
    if (i == len && (len == 1 || s[0] != '0')) {
      JS_FreeValue(ctx, key);
      key = JS_NewInt32(ctx, n);
    }
  }
  if (s) JS_FreeCString(ctx, s);
  push(vm, key);
  return 1;
}

/* objeto.metodo(...): data es el objeto y el nombre */
static JSValue call_method (JSContext *ctx, JSValueConst this_val, int argc, JSValueConst *argv, int magic, JSValueConst *data) {
  JsVM *vm = vmof(ctx);
  Host *h = hostof(data[0]);
  JSValue result;
  Call c = begin(vm);
  (void)this_val; (void)magic;
  push(vm, JS_DupValue(ctx, data[1]));
  pushargs(vm, argc, argv);
  return ask(vm, c, FVM_KMETHOD, h->id, &result) < 0 ? JS_EXCEPTION : result;
}

static void describe (JSPropertyDescriptor *desc, JSValue value) {
  desc->flags = JS_PROP_ENUMERABLE | JS_PROP_WRITABLE | JS_PROP_CONFIGURABLE;
  desc->value = value;
  desc->getter = JS_UNDEFINED;
  desc->setter = JS_UNDEFINED;
}

static JSValue superobject (JsVM *vm, JSValueConst type, Host *h);

static int is_atom (JSContext *ctx, JSAtom prop, const char *name) {
  const char *s = JS_AtomToCString(ctx, prop);
  int same = s != NULL && strcmp(s, name) == 0;
  if (s) JS_FreeCString(ctx, s);
  return same;
}

static int host_get (JSContext *ctx, JSPropertyDescriptor *desc, JSValueConst obj, JSAtom prop) {
  JsVM *vm = vmof(ctx);
  JSClassID cls;
  Host *h = (Host *)JS_GetAnyOpaque(obj, &cls);
  JSValue value;
  Call c;
  int n;
  if (!h) return 0;
  if (!JS_IsUndefined(h->extras)) {
    n = JS_GetOwnProperty(ctx, desc, h->extras, prop);
    if (n != 0) return n;
  }
  c = begin(vm);
  if (!pushkey(vm, prop)) {
    vm->base = c.base;
    return 0;
  }
  if (cls == class_list && !JS_IsNumber(vm->stack[vm->top - 1]) && !is_atom(ctx, prop, "length")) {
    drop(vm, c.top); /* push, map, forEach...: los de Array.prototype */
    vm->base = c.base;
    return 0;
  }
  if (cls == class_type && is_atom(ctx, prop, "prototype")) { /* class X extends FlxSprite */
    JSValue proto = superobject(vm, obj, h);
    drop(vm, c.top);
    vm->base = c.base;
    JS_DefinePropertyValueStr(ctx, extrasof(ctx, obj, h), "prototype", JS_DupValue(ctx, proto), JS_PROP_CONFIGURABLE | JS_PROP_WRITABLE);
    if (desc) describe(desc, proto);
    else JS_FreeValue(ctx, proto);
    return 1;
  }
  if (!desc) return ask(vm, c, FVM_KHAS, h->id, NULL);
  n = ask(vm, c, FVM_KGET, h->id, &value);
  if (n <= 0) return n;
  if (n == 2) {
    JSValue data[2];
    data[0] = JS_DupValue(ctx, obj);
    data[1] = JS_AtomToString(ctx, prop);
    JS_FreeValue(ctx, value);
    value = JS_NewCFunctionData(ctx, call_method, 0, 0, 2, (JSValueConst *)data);
    JS_FreeValue(ctx, data[0]);
    JS_FreeValue(ctx, data[1]);
  }
  describe(desc, value);
  return 1;
}

static int host_has (JSContext *ctx, JSValueConst obj, JSAtom prop) {
  int n = host_get(ctx, NULL, obj, prop);
  if (n == 0) { /* lo que esta en su clase */
    JSValue proto = JS_GetPrototype(ctx, obj);
    if (JS_IsObject(proto)) n = JS_HasProperty(ctx, proto, prop);
    JS_FreeValue(ctx, proto);
  }
  return n;
}

/* 'set vida(valor) {...}' en la clase del script. 1 si lo hay */
static int class_setter (JSContext *ctx, JSValueConst obj, JSAtom prop, JSValueConst value, JSValueConst receiver) {
  JSValue proto = JS_GetPrototype(ctx, obj);
  int result = 0;
  while (result == 0 && JS_IsObject(proto) && JS_GetClassID(proto) != class_super) {
    JSPropertyDescriptor desc;
    JSValue next;
    int n = JS_GetOwnProperty(ctx, &desc, proto, prop);
    if (n < 0) result = -1;
    else if (n > 0) {
      if ((desc.flags & JS_PROP_GETSET) && JS_IsFunction(ctx, desc.setter)) {
        JSValue r = JS_Call(ctx, desc.setter, receiver, 1, &value);
        result = JS_IsException(r) ? -1 : 1;
        JS_FreeValue(ctx, r);
      }
      JS_FreeValue(ctx, desc.getter);
      JS_FreeValue(ctx, desc.setter);
      JS_FreeValue(ctx, desc.value);
      if (result == 0) break;
    }
    next = JS_GetPrototype(ctx, proto);
    JS_FreeValue(ctx, proto);
    proto = next;
  }
  JS_FreeValue(ctx, proto);
  return result;
}

static int host_set (JSContext *ctx, JSValueConst obj, JSAtom prop, JSValueConst value, JSValueConst receiver, int flags) {
  JsVM *vm = vmof(ctx);
  Host *h = hostof(obj);
  int n = 0;
  Call c;
  (void)flags;
  if (!h) return 0;
  c = begin(vm);
  if (pushkey(vm, prop)) {
    push(vm, JS_DupValue(ctx, value));
    n = ask(vm, c, FVM_KSET, h->id, NULL);
  }
  else vm->base = c.base;
  if (n != 0) return n;
  n = class_setter(ctx, obj, prop, value, receiver);
  if (n != 0) return n;
  return JS_DefinePropertyValue(ctx, extrasof(ctx, obj, h), prop, JS_DupValue(ctx, value), JS_PROP_C_W_E);
}

/* Object.defineProperty y los campos de una clase (class X extends FlxSprite { x = 5 }) */
static int host_define (JSContext *ctx, JSValueConst obj, JSAtom prop, JSValueConst val, JSValueConst getter, JSValueConst setter, int flags) {
  Host *h = hostof(obj);
  if (!h) return 0;
  if ((flags & JS_PROP_HAS_VALUE) && !(flags & (JS_PROP_HAS_GET | JS_PROP_HAS_SET))) {
    JsVM *vm = vmof(ctx);
    int n = 0;
    Call c = begin(vm);
    if (pushkey(vm, prop)) {
      push(vm, JS_DupValue(ctx, val));
      n = ask(vm, c, FVM_KSET, h->id, NULL);
    }
    else vm->base = c.base;
    if (n != 0) return n;
  }
  return JS_DefineProperty(ctx, extrasof(ctx, obj, h), prop, val, getter, setter, flags);
}

static int host_delete (JSContext *ctx, JSValueConst obj, JSAtom prop) {
  Host *h = hostof(obj);
  return (!h || JS_IsUndefined(h->extras)) ? 1 : JS_DeleteProperty(ctx, h->extras, prop, 0);
}

static int host_names (JSContext *ctx, JSPropertyEnum **ptab, uint32_t *plen, JSValueConst obj) {
  JsVM *vm = vmof(ctx);
  Host *h = hostof(obj);
  JSPropertyEnum *tab, *extra = NULL;
  uint32_t nextra = 0, count = 0, i;
  int64_t n = 0;
  JSValue names;
  Call c = begin(vm);
  if (ask(vm, c, FVM_KKEYS, h ? h->id : 0, &names) < 0) return -1;
  if (JS_IsArray(names)) JS_GetLength(ctx, names, &n);
  if (h && !JS_IsUndefined(h->extras)
      && JS_GetOwnPropertyNames(ctx, &extra, &nextra, h->extras, JS_GPN_STRING_MASK | JS_GPN_ENUM_ONLY) < 0)
    nextra = 0;
  tab = (JSPropertyEnum *)js_malloc(ctx, sizeof(JSPropertyEnum) * (size_t)(n + nextra + 1));
  for (i = 0; i < (uint32_t)n; i++) {
    JSValue name = JS_GetPropertyUint32(ctx, names, i);
    tab[count].is_enumerable = true;
    tab[count++].atom = JS_ValueToAtom(ctx, name);
    JS_FreeValue(ctx, name);
  }
  for (i = 0; i < nextra; i++) {
    tab[count].is_enumerable = true;
    tab[count++].atom = JS_DupAtom(ctx, extra[i].atom);
  }
  if (extra) JS_FreePropertyEnum(ctx, extra, nextra);
  JS_FreeValue(ctx, names);
  *ptab = tab;
  *plen = count;
  return 0;
}

static JSClassExoticMethods host_exotic = { host_get, host_names, host_delete, host_define, host_has, NULL, host_set };

/* ------------------------------------------------------------------
** Clases y funciones de Haxe
** ------------------------------------------------------------------ */

/* los metodos de una clase del script (y los de las que hereda), hasta la de Haxe */
static JSValue methodnames (JSContext *ctx, JSValueConst proto) {
  JSValue list = JS_NewArray(ctx), current = JS_DupValue(ctx, proto);
  uint32_t count = 0;
  while (JS_IsObject(current) && JS_GetClassID(current) != class_super) {
    JSPropertyEnum *tab;
    uint32_t n, i;
    JSValue next;
    if (JS_GetOwnPropertyNames(ctx, &tab, &n, current, JS_GPN_STRING_MASK) == 0) {
      for (i = 0; i < n; i++) {
        JSPropertyDescriptor desc;
        if (JS_GetOwnProperty(ctx, &desc, current, tab[i].atom) > 0) {
          if (!(desc.flags & JS_PROP_GETSET) && JS_IsFunction(ctx, desc.value))
            JS_SetPropertyUint32(ctx, list, count++, JS_AtomToString(ctx, tab[i].atom));
          JS_FreeValue(ctx, desc.value);
          JS_FreeValue(ctx, desc.getter);
          JS_FreeValue(ctx, desc.setter);
        }
      }
      JS_FreePropertyEnum(ctx, tab, n);
    }
    next = JS_GetPrototype(ctx, current);
    JS_FreeValue(ctx, current);
    current = next;
  }
  JS_FreeValue(ctx, current);
  return list;
}

static JSValue host_call (JSContext *ctx, JSValueConst func, JSValueConst this_val, int argc, JSValueConst *argv, int flags) {
  JsVM *vm = vmof(ctx);
  Host *h = hostof(func);
  JSValue result;
  Call c;
  if (!h) return JS_ThrowPlainError(ctx, "no es una funcion");
  if ((flags & JS_CALL_FLAG_CONSTRUCTOR) && JS_IsObject(this_val) && JS_VALUE_GET_PTR(this_val) != JS_VALUE_GET_PTR(func)) {
    /* super(...) de una clase del script: this_val es esa clase */
    JSValue proto = JS_GetPropertyStr(ctx, this_val, "prototype");
    if (JS_IsException(proto)) return proto;
    c = begin(vm);
    push(vm, methodnames(ctx, proto));
    pushargs(vm, argc, argv);
    if (ask(vm, c, FVM_KEXTEND, h->id, &result) < 0) {
      JS_FreeValue(ctx, proto);
      return JS_EXCEPTION;
    }
    if (hostof(result)) {
      JS_SetPrototype(ctx, result, proto);
      hostof(result)->linked = 1;
      c = begin(vm);
      push(vm, JS_DupValue(ctx, result));
      if (ask(vm, c, FVM_KLINK, hostof(result)->id, NULL) < 0) {
        JS_FreeValue(ctx, result);
        result = JS_EXCEPTION;
      }
    }
    JS_FreeValue(ctx, proto);
    return result;
  }
  c = begin(vm);
  pushargs(vm, argc, argv);
  return ask(vm, c, FVM_KCALL, h->id, &result) < 0 ? JS_EXCEPTION : result;
}

/* super.metodo(...): data es el nombre */
static JSValue call_super (JSContext *ctx, JSValueConst this_val, int argc, JSValueConst *argv, int magic, JSValueConst *data) {
  JsVM *vm = vmof(ctx);
  Host *h = hostof(this_val);
  JSValue result;
  Call c;
  (void)magic;
  if (!h) return JS_ThrowPlainError(ctx, "super solo se puede usar en los metodos de un objeto");
  c = begin(vm);
  push(vm, JS_DupValue(ctx, data[0]));
  pushargs(vm, argc, argv);
  return ask(vm, c, FVM_KSUPER, h->id, &result) < 0 ? JS_EXCEPTION : result;
}

static int super_get (JSContext *ctx, JSPropertyDescriptor *desc, JSValueConst obj, JSAtom prop) {
  JsVM *vm = vmof(ctx);
  int n, id = (int)(intptr_t)JS_GetOpaque(obj, class_super);
  Call c = begin(vm);
  if (!pushkey(vm, prop)) {
    vm->base = c.base;
    return 0;
  }
  n = ask(vm, c, FVM_KHASMETHOD, id, NULL);
  if (n > 0 && desc) {
    JSValue name = JS_AtomToString(ctx, prop);
    describe(desc, JS_NewCFunctionData(ctx, call_super, 0, 0, 1, (JSValueConst *)&name));
    JS_FreeValue(ctx, name);
  }
  return n;
}

static JSClassExoticMethods super_exotic = { super_get, NULL, NULL, NULL, NULL, NULL, NULL };

/* FlxSprite.prototype */
static JSValue superobject (JsVM *vm, JSValueConst type, Host *h) {
  JSValue obj = JS_NewObjectClass(vm->ctx, class_super);
  JS_SetOpaque(obj, (void *)(intptr_t)h->id);
  JS_DefinePropertyValueStr(vm->ctx, obj, "constructor", JS_DupValue(vm->ctx, type), JS_PROP_CONFIGURABLE | JS_PROP_WRITABLE);
  return obj;
}

/* ------------------------------------------------------------------
** Las variables que el script no tiene
** ------------------------------------------------------------------ */

static int global_get (JSContext *ctx, JSPropertyDescriptor *desc, JSValueConst obj, JSAtom prop) {
  JsVM *vm = vmof(ctx);
  JSValue value;
  Call c = begin(vm);
  int n;
  (void)obj;
  if (!pushkey(vm, prop)) {
    vm->base = c.base;
    return 0;
  }
  if (!desc) return ask(vm, c, FVM_KHAS, 0, NULL);
  n = ask(vm, c, FVM_KGLOBAL, 0, &value);
  if (n <= 0) return n;
  if (n == 3) { /* una clase o una funcion: queda como variable del script */
    JSValue global = JS_GetGlobalObject(ctx);
    JS_DefinePropertyValue(ctx, global, prop, JS_DupValue(ctx, value), JS_PROP_CONFIGURABLE | JS_PROP_WRITABLE);
    JS_FreeValue(ctx, global);
  }
  describe(desc, value);
  return 1;
}

static int global_has (JSContext *ctx, JSValueConst obj, JSAtom prop) {
  int n = global_get(ctx, NULL, obj, prop);
  if (n == 0) {
    JSValue proto = JS_GetPrototype(ctx, obj);
    if (JS_IsObject(proto)) n = JS_HasProperty(ctx, proto, prop);
    JS_FreeValue(ctx, proto);
  }
  return n;
}

static int global_set (JSContext *ctx, JSValueConst obj, JSAtom prop, JSValueConst value, JSValueConst receiver, int flags) {
  JsVM *vm = vmof(ctx);
  int n = 0;
  Call c = begin(vm);
  (void)obj; (void)flags;
  if (pushkey(vm, prop)) {
    push(vm, JS_DupValue(ctx, value));
    n = ask(vm, c, FVM_KSETGLOBAL, 0, NULL);
  }
  else vm->base = c.base;
  if (n != 0) return n;
  return JS_DefinePropertyValue(ctx, receiver, prop, JS_DupValue(ctx, value), JS_PROP_C_W_E);
}

static JSClassExoticMethods global_exotic = { global_get, NULL, NULL, NULL, global_has, NULL, global_set };

/* ------------------------------------------------------------------
** Funciones del preludio (fluxvm_js.js)
** ------------------------------------------------------------------ */

/* __print(tipo, texto) o __print(3, error, por donde paso) */
static JSValue f_print (JSContext *ctx, JSValueConst this_val, int argc, JSValueConst *argv) {
  JsVM *vm = vmof(ctx);
  int32_t kind = 0;
  Call c;
  (void)this_val;
  JS_ToInt32(ctx, &kind, argv[0]);
  c = begin(vm);
  push(vm, JS_ToString(ctx, argv[1]));
  if (argc > 2) push(vm, JS_ToString(ctx, argv[2]));
  return ask(vm, c, FVM_KPRINT, kind, NULL) < 0 ? JS_EXCEPTION : JS_UNDEFINED;
}

/* __listen(evento) */
static JSValue f_listen (JSContext *ctx, JSValueConst this_val, int argc, JSValueConst *argv) {
  JsVM *vm = vmof(ctx);
  Call c = begin(vm);
  (void)this_val; (void)argc;
  push(vm, JS_ToString(ctx, argv[0]));
  return ask(vm, c, FVM_KLISTEN, 0, NULL) < 0 ? JS_EXCEPTION : JS_UNDEFINED;
}

/* __module(nombre, desde) -> [ruta, codigo], o null */
static JSValue f_module (JSContext *ctx, JSValueConst this_val, int argc, JSValueConst *argv) {
  JsVM *vm = vmof(ctx);
  JSValue list = JS_NULL;
  int n;
  Call c = begin(vm);
  (void)this_val; (void)argc;
  push(vm, JS_DupValue(ctx, argv[0]));
  push(vm, JS_DupValue(ctx, argv[1]));
  n = fluxvm_dispatch(vm, FVM_KMODULE, 0);
  if (n == 2) {
    list = JS_NewArray(ctx);
    JS_SetPropertyUint32(ctx, list, 0, JS_DupValue(ctx, vm->stack[vm->top - 2]));
    JS_SetPropertyUint32(ctx, list, 1, JS_DupValue(ctx, vm->stack[vm->top - 1]));
  }
  drop(vm, c.top);
  vm->base = c.base;
  return list;
}

/* __eval(codigo, archivo) */
static JSValue f_eval (JSContext *ctx, JSValueConst this_val, int argc, JSValueConst *argv) {
  size_t len;
  const char *code = JS_ToCStringLen(ctx, &len, argv[0]);
  const char *name = JS_ToCString(ctx, argv[1]);
  JSValue result = JS_EXCEPTION;
  (void)this_val; (void)argc;
  if (code && name) result = JS_Eval(ctx, code, len, name, JS_EVAL_TYPE_GLOBAL);
  if (code) JS_FreeCString(ctx, code);
  if (name) JS_FreeCString(ctx, name);
  return result;
}

/* __call(objeto, metodo, ...argumentos): el metodo de Haxe, aunque en JavaScript haya otro con ese nombre */
static JSValue f_call (JSContext *ctx, JSValueConst this_val, int argc, JSValueConst *argv) {
  JsVM *vm = vmof(ctx);
  Host *h = argc > 0 ? hostof(argv[0]) : NULL;
  JSValue result;
  Call c;
  (void)this_val;
  if (!h) return JS_ThrowPlainError(ctx, "no es un objeto del juego");
  c = begin(vm);
  pushargs(vm, argc - 1, argv + 1);
  return ask(vm, c, FVM_KMETHOD, h->id, &result) < 0 ? JS_EXCEPTION : result;
}

/* __keys(objeto), __text(objeto) y __items(objeto) de los objetos de Haxe */
static JSValue f_query (JSContext *ctx, JSValueConst this_val, int argc, JSValueConst *argv, int magic) {
  JsVM *vm = vmof(ctx);
  Host *h = argc > 0 ? hostof(argv[0]) : NULL;
  JSValue result;
  (void)this_val;
  if (!h) return JS_NULL;
  return ask(vm, begin(vm), magic, h->id, &result) < 0 ? JS_EXCEPTION : result;
}

/* __instance(clase de Haxe, valor); null si no es una clase de Haxe */
static JSValue f_instance (JSContext *ctx, JSValueConst this_val, int argc, JSValueConst *argv) {
  JsVM *vm = vmof(ctx);
  Host *h = hostof(argv[0]);
  int n;
  Call c;
  (void)this_val; (void)argc;
  if (!h) return JS_NULL;
  c = begin(vm);
  push(vm, JS_DupValue(ctx, argv[1]));
  n = ask(vm, c, FVM_KINSTANCE, h->id, NULL);
  return n < 0 ? JS_EXCEPTION : JS_NewBool(ctx, n > 0);
}

static const char prelude[] =
#include "fluxvm_js_prelude.h"
;

/* ------------------------------------------------------------------
** Modulos (import y export)
** ------------------------------------------------------------------ */

/* busca el archivo y deja su ruta y su codigo arriba de la pila. 0 si no esta */
static int findmodule (JsVM *vm, const char *name, const char *from) {
  push(vm, JS_NewString(vm->ctx, name));
  push(vm, JS_NewString(vm->ctx, from ? from : ""));
  return fluxvm_dispatch(vm, FVM_KMODULE, 0) == 2;
}

static char *module_name (JSContext *ctx, const char *from, const char *name, void *opaque) {
  JsVM *vm = (JsVM *)opaque;
  char *result = NULL;
  Call c = begin(vm);
  if (findmodule(vm, name, from)) {
    const char *path = JS_ToCString(ctx, vm->stack[vm->top - 2]);
    if (path) {
      result = js_strdup(ctx, path);
      JS_FreeCString(ctx, path);
    }
  }
  else JS_ThrowPlainError(ctx, "no existe el archivo \"%s\"", name);
  drop(vm, c.top);
  vm->base = c.base;
  return result;
}

static JSModuleDef *module_load (JSContext *ctx, const char *name, void *opaque) {
  JsVM *vm = (JsVM *)opaque;
  JSModuleDef *m = NULL;
  Call c = begin(vm);
  if (findmodule(vm, name, "")) {
    size_t len;
    const char *code = JS_ToCStringLen(ctx, &len, vm->stack[vm->top - 1]);
    if (code) {
      JSValue f = JS_Eval(ctx, code, len, name, JS_EVAL_TYPE_MODULE | JS_EVAL_FLAG_COMPILE_ONLY);
      if (!JS_IsException(f)) {
        m = (JSModuleDef *)JS_VALUE_GET_PTR(f);
        JS_FreeValue(ctx, f);
      }
      JS_FreeCString(ctx, code);
    }
  }
  else JS_ThrowPlainError(ctx, "no existe el archivo \"%s\"", name);
  drop(vm, c.top);
  vm->base = c.base;
  return m;
}

/* las funciones que exporta quedan como variables, asi el juego las llama */
static void takeexports (JsVM *vm, JSModuleDef *m) {
  JSContext *ctx = vm->ctx;
  JSValue ns = JS_GetModuleNamespace(ctx, m), global = JS_GetGlobalObject(ctx);
  JSPropertyEnum *tab;
  uint32_t n, i;
  if (JS_GetOwnPropertyNames(ctx, &tab, &n, ns, JS_GPN_STRING_MASK) == 0) {
    for (i = 0; i < n; i++) {
      JSValue v = JS_GetProperty(ctx, ns, tab[i].atom);
      if (JS_IsException(v)) JS_FreeValue(ctx, JS_GetException(ctx));
      else JS_DefinePropertyValue(ctx, global, tab[i].atom, v, JS_PROP_C_W_E);
    }
    JS_FreePropertyEnum(ctx, tab, n);
  }
  JS_FreeValue(ctx, ns);
  JS_FreeValue(ctx, global);
}

/* ------------------------------------------------------------------
** Correr codigo
** ------------------------------------------------------------------ */

static int interrupt (JSContext *ctx, void *opaque) {
  JsVM *vm = (JsVM *)opaque;
  (void)ctx;
  return vm->b.deadline > 0 && fluxvm_time() > vm->b.deadline;
}

/* saca el error de JavaScript y deja el mensaje y por donde paso */
static int fail (JsVM *vm, JSValue error) {
  JSContext *ctx = vm->ctx;
  JSValue message = JS_UNDEFINED, stack = JS_UNDEFINED;
  if (vm->b.deadline > 0 && fluxvm_time() > vm->b.deadline)
    message = JS_NewString(ctx, "el script tardo demasiado (un bucle sin fin?)");
  if (JS_IsError(error)) {
    if (JS_IsUndefined(message)) message = JS_ToString(ctx, error);
    stack = JS_GetPropertyStr(ctx, error, "stack");
  }
  else if (JS_IsUndefined(message)) message = JS_ToString(ctx, error);
  if (JS_IsException(message)) {
    JS_FreeValue(ctx, JS_GetException(ctx));
    message = JS_NewString(ctx, "error");
  }
  if (!JS_IsString(stack)) {
    if (JS_IsException(stack)) JS_FreeValue(ctx, JS_GetException(ctx));
    JS_FreeValue(ctx, stack);
    stack = JS_NewString(ctx, "");
  }
  JS_FreeValue(ctx, error);
  push(vm, message);
  push(vm, stack);
  return 1;
}

static void enter (JsVM *vm) {
  if (vm->b.depth <= 1) JS_UpdateStackTop(vm->rt);
}

static void js_jobs (void *v) {
  JsVM *vm = (JsVM *)v;
  JSContext *ctx;
  int64_t n = 0;
  uint32_t i;
  enter(vm);
  for (;;) {
    int r = JS_ExecutePendingJob(vm->rt, &ctx);
    if (r == 0) break;
    if (r < 0) {
      int top = vm->top;
      Call c;
      fail(vm, JS_GetException(ctx));
      c = begin(vm);
      push(vm, JS_DupValue(ctx, vm->stack[top]));
      push(vm, JS_DupValue(ctx, vm->stack[top + 1]));
      ask(vm, c, FVM_KPRINT, 3, NULL);
      drop(vm, top);
      if (vm->b.deadline > 0 && fluxvm_time() > vm->b.deadline) break;
    }
  }
  /* las promesas que fallaron sin que nadie lo ataje */
  JS_GetLength(vm->ctx, vm->rejected, &n);
  if (n > 0) {
    JSValue list = vm->rejected;
    vm->rejected = JS_NewArray(vm->ctx);
    for (i = 1; i < (uint32_t)n; i += 2) {
      int top = vm->top;
      Call c;
      fail(vm, JS_GetPropertyUint32(vm->ctx, list, i));
      c = begin(vm);
      push(vm, JS_DupValue(vm->ctx, vm->stack[top]));
      push(vm, JS_DupValue(vm->ctx, vm->stack[top + 1]));
      if (ask(vm, c, FVM_KPRINT, 3, NULL) < 0) JS_FreeValue(vm->ctx, JS_GetException(vm->ctx));
      drop(vm, top);
    }
    JS_FreeValue(vm->ctx, list);
  }
}

static void track_rejection (JSContext *ctx, JSValueConst promise, JSValueConst reason, bool is_handled, void *opaque) {
  JsVM *vm = (JsVM *)opaque;
  int64_t n = 0;
  uint32_t i, k;
  if (vm->closing) return;
  JS_GetLength(ctx, vm->rejected, &n);
  if (!is_handled) {
    JS_SetPropertyUint32(ctx, vm->rejected, (uint32_t)n, JS_DupValue(ctx, promise));
    JS_SetPropertyUint32(ctx, vm->rejected, (uint32_t)n + 1, JS_DupValue(ctx, reason));
    return;
  }
  for (i = 0; i < (uint32_t)n; i += 2) {
    JSValue p = JS_GetPropertyUint32(ctx, vm->rejected, i);
    int same = JS_IsObject(p) && JS_VALUE_GET_PTR(p) == JS_VALUE_GET_PTR(promise);
    JS_FreeValue(ctx, p);
    if (!same) continue;
    for (k = i; k + 2 < (uint32_t)n; k++)
      JS_SetPropertyUint32(ctx, vm->rejected, k, JS_GetPropertyUint32(ctx, vm->rejected, k + 2));
    JS_SetLength(ctx, vm->rejected, n - 2);
    return;
  }
}

static int finish (JsVM *vm, JSValue result) {
  if (JS_IsException(result)) {
    fail(vm, JS_GetException(vm->ctx));
    if (vm->b.depth <= 1) js_jobs(vm);
    return 1;
  }
  push(vm, result);
  if (vm->b.depth <= 1) js_jobs(vm);
  return 0;
}

static int js_run (void *v, const char *name, const char *source, int mode) {
  JsVM *vm = (JsVM *)v;
  JSContext *ctx = vm->ctx;
  size_t len = strlen(source);
  enter(vm);
  if (mode == FVM_MODULE) {
    JSModuleDef *m;
    JSValue promise, f = JS_Eval(ctx, source, len, name, JS_EVAL_TYPE_MODULE | JS_EVAL_FLAG_COMPILE_ONLY);
    if (JS_IsException(f)) return finish(vm, f);
    m = (JSModuleDef *)JS_VALUE_GET_PTR(f);
    promise = JS_EvalFunction(ctx, f);
    if (JS_IsException(promise)) return finish(vm, promise);
    if (JS_IsPromise(promise) && JS_PromiseState(ctx, promise) == JS_PROMISE_PENDING) js_jobs(vm);
    if (JS_IsPromise(promise) && JS_PromiseState(ctx, promise) == JS_PROMISE_REJECTED) {
      fail(vm, JS_PromiseResult(ctx, promise));
      JS_SetLength(ctx, vm->rejected, 0); /* ya se avisa con esto */
      JS_FreeValue(ctx, promise);
      return 1;
    }
    JS_FreeValue(ctx, promise);
    takeexports(vm, m);
    return finish(vm, JS_UNDEFINED);
  }
  {
    JSValue result = JS_Eval(ctx, source, len, name, JS_EVAL_TYPE_GLOBAL);
    JSValue error = JS_IsException(result) ? JS_GetException(ctx) : JS_UNDEFINED;
    JSValue global = JS_GetGlobalObject(ctx), lexical = JS_GetPropertyStr(ctx, global, "__lexical");
    JS_FreeValue(ctx, JS_Call(ctx, lexical, JS_UNDEFINED, 0, NULL)); /* puede haber let y const nuevos */
    JS_FreeValue(ctx, lexical);
    JS_FreeValue(ctx, global);
    if (JS_IsException(result)) JS_Throw(ctx, error);
    return finish(vm, result);
  }
}

static int js_call (void *v, int nargs) {
  JsVM *vm = (JsVM *)v;
  JSContext *ctx = vm->ctx;
  JSValue result;
  int first = vm->top - nargs - 1;
  enter(vm);
  result = JS_Call(ctx, vm->stack[first], JS_UNDEFINED, nargs, (JSValueConst *)&vm->stack[first + 1]);
  drop(vm, first);
  return finish(vm, result);
}

static int js_callmethod (void *v, const char *name, int nargs) {
  JsVM *vm = (JsVM *)v;
  JSContext *ctx = vm->ctx;
  int first = vm->top - nargs - 1;
  JSValue result, fn = JS_UNDEFINED;
  enter(vm);
  if (hostof(vm->stack[first])) { /* el de la clase del script, y no el de Haxe (que lo volveria a llamar) */
    JSValue proto = JS_GetPrototype(ctx, vm->stack[first]);
    if (JS_IsObject(proto)) fn = JS_GetPropertyStr(ctx, proto, name);
    JS_FreeValue(ctx, proto);
  }
  else fn = JS_GetPropertyStr(ctx, vm->stack[first], name);
  result = JS_IsException(fn) ? JS_EXCEPTION : JS_Call(ctx, fn, vm->stack[first], nargs, (JSValueConst *)&vm->stack[first + 1]);
  JS_FreeValue(ctx, fn);
  drop(vm, first);
  return finish(vm, result);
}

/* ------------------------------------------------------------------
** Valores
** ------------------------------------------------------------------ */

static int js_gettop (void *v) { JsVM *vm = (JsVM *)v; return vm->top - vm->base; }

static void js_settop (void *v, int idx) {
  JsVM *vm = (JsVM *)v;
  int top = idx >= 0 ? vm->base + idx : vm->top + idx + 1;
  drop(vm, top < vm->base ? vm->base : top);
  while (vm->top < top) push(vm, JS_UNDEFINED);
}

static int js_type (void *v, int idx) {
  JsVM *vm = (JsVM *)v;
  JSValue *p = at(vm, idx);
  JSClassID cls;
  if (!p) return FVM_NONE;
  switch (JS_VALUE_GET_NORM_TAG(*p)) {
    case JS_TAG_NULL: case JS_TAG_UNDEFINED: return FVM_NULL;
    case JS_TAG_BOOL: return FVM_BOOL;
    case JS_TAG_INT: return FVM_INT;
    case JS_TAG_FLOAT64: case JS_TAG_SHORT_BIG_INT: case JS_TAG_BIG_INT: return FVM_NUMBER;
    case JS_TAG_STRING: case JS_TAG_STRING_ROPE: return FVM_STRING;
    case JS_TAG_OBJECT: break;
    default: return FVM_OTHER;
  }
  cls = JS_GetClassID(*p);
  if (cls == class_object || cls == class_type || cls == class_list) return FVM_OBJECT;
  if (cls == class_function) return FVM_HOSTFUNCTION;
  if (JS_IsArray(*p)) return FVM_LIST;
  if (JS_IsFunction(vm->ctx, *p)) return FVM_FUNCTION;
  { /* {clave: valor}: un objeto sin clase */
    JSValue proto = JS_GetPrototype(vm->ctx, *p), base = JS_IsObject(proto) ? JS_GetPrototype(vm->ctx, proto) : JS_NULL;
    int plain = cls == JS_GetClassID(vm->refmap) ? 0 : (JS_IsNull(proto) || JS_IsNull(base));
    if (JS_IsPromise(*p) || JS_IsDate(*p) || JS_IsMap(*p) || JS_IsError(*p)) plain = 0;
    JS_FreeValue(vm->ctx, proto);
    JS_FreeValue(vm->ctx, base);
    return plain ? FVM_MAP : FVM_OTHER;
  }
}

static int js_toboolean (void *v, int idx) {
  JsVM *vm = (JsVM *)v;
  JSValue *p = at(vm, idx);
  return p ? JS_ToBool(vm->ctx, *p) > 0 : 0;
}

static double js_tonumber (void *v, int idx) {
  JsVM *vm = (JsVM *)v;
  JSValue *p = at(vm, idx);
  double d = 0;
  if (p && JS_IsBigInt(*p)) {
    int64_t n = 0;
    JS_ToBigInt64(vm->ctx, &n, *p);
    return (double)n;
  }
  if (p && JS_ToFloat64(vm->ctx, &d, *p) < 0) JS_FreeValue(vm->ctx, JS_GetException(vm->ctx));
  return d;
}

static const char *js_tostring (void *v, int idx, int *length) {
  JsVM *vm = (JsVM *)v;
  JSValue *p = at(vm, idx);
  size_t len = 0;
  if (vm->text) JS_FreeCString(vm->ctx, vm->text);
  vm->text = NULL;
  *length = -1;
  if (!p || !JS_IsString(*p)) return NULL;
  vm->text = JS_ToCStringLen(vm->ctx, &len, *p);
  if (vm->text) *length = (int)len;
  return vm->text;
}

static int js_objectid (void *v, int idx) {
  JSValue *p = at((JsVM *)v, idx);
  Host *h = p ? hostof(*p) : NULL;
  return h ? h->id : -1;
}

static void js_pushnull (void *v) { push((JsVM *)v, JS_NULL); }
static void js_pushboolean (void *v, int value) { push((JsVM *)v, JS_NewBool(((JsVM *)v)->ctx, value != 0)); }
static void js_pushinteger (void *v, int value) { push((JsVM *)v, JS_NewInt32(((JsVM *)v)->ctx, value)); }
static void js_pushnumber (void *v, double value) { push((JsVM *)v, JS_NewFloat64(((JsVM *)v)->ctx, value)); }
static void js_pushstring (void *v, const char *value) { push((JsVM *)v, JS_NewString(((JsVM *)v)->ctx, value)); }

static void js_pushvalue (void *v, int idx) {
  JsVM *vm = (JsVM *)v;
  JSValue *p = at(vm, idx);
  push(vm, p ? JS_DupValue(vm->ctx, *p) : JS_UNDEFINED);
}

static void js_pushobject (void *v, int id, int kind) {
  JsVM *vm = (JsVM *)v;
  JSValue obj;
  switch (kind) {
    case FVM_OCLASS:
      obj = newhost(vm, id, class_type, JS_UNDEFINED);
      JS_SetConstructorBit(vm->ctx, obj, true);
      break;
    case FVM_OFUNCTION: obj = newhost(vm, id, class_function, JS_UNDEFINED); break;
    case FVM_OLIST: obj = newhost(vm, id, class_list, vm->listproto); break;
    default: obj = newhost(vm, id, class_object, JS_UNDEFINED); break;
  }
  push(vm, obj);
}

static int js_pushcached (void *v, int id) {
  JsVM *vm = (JsVM *)v;
  if (id <= 0 || id >= vm->sizecache || JS_IsUndefined(vm->cache[id])) return 0;
  push(vm, JS_DupValue(vm->ctx, vm->cache[id]));
  return 1;
}

/* solo las del script: las del juego las sabe Haxe */
static int js_getglobal (void *v, const char *name) {
  JsVM *vm = (JsVM *)v;
  JSContext *ctx = vm->ctx;
  JSAtom prop = JS_NewAtom(ctx, name);
  JSValue global = JS_GetGlobalObject(ctx), value = JS_UNDEFINED;
  JSPropertyDescriptor desc;
  int found = JS_GetOwnProperty(ctx, &desc, global, prop);
  if (found > 0) {
    if (desc.flags & JS_PROP_GETSET) {
      JS_FreeValue(ctx, desc.getter);
      JS_FreeValue(ctx, desc.setter);
      value = JS_GetProperty(ctx, global, prop);
    }
    else value = desc.value;
  }
  else {
    /* let y const: no estan en globalThis */
    const char *c = name;
    int plain = *c != '\0' && !(*c >= '0' && *c <= '9');
    for (; *c; c++)
      if (!((*c >= 'a' && *c <= 'z') || (*c >= 'A' && *c <= 'Z') || (*c >= '0' && *c <= '9') || *c == '_' || *c == '$')) plain = 0;
    if (plain) {
      JSValue get = JS_GetPropertyStr(ctx, global, "__lexical");
      JSValue arg = JS_NewString(ctx, name);
      value = JS_Call(ctx, get, JS_UNDEFINED, 1, (JSValueConst *)&arg);
      JS_FreeValue(ctx, get);
      JS_FreeValue(ctx, arg);
      found = !JS_IsUndefined(value);
    }
  }
  if (JS_IsException(value)) {
    JS_FreeValue(ctx, JS_GetException(ctx));
    found = 0;
  }
  JS_FreeAtom(ctx, prop);
  JS_FreeValue(ctx, global);
  if (found <= 0) return FVM_NONE;
  push(vm, value);
  return js_type(vm, -1);
}

static void js_setglobal (void *v, const char *name) {
  JsVM *vm = (JsVM *)v;
  JSContext *ctx = vm->ctx;
  JSValue global = JS_GetGlobalObject(ctx), value = pop(vm);
  JS_DefinePropertyValueStr(ctx, global, name, value, JS_PROP_C_W_E);
  JS_FreeValue(ctx, global);
}

/* el mismo numero para la misma funcion u objeto */
static int js_ref (void *v, int idx) {
  JsVM *vm = (JsVM *)v;
  JSContext *ctx = vm->ctx;
  JSValue *p = at(vm, idx), args[2], r, f;
  int32_t known = 0;
  int id;
  if (!p) return 0;
  args[0] = *p;
  f = JS_GetPropertyStr(ctx, vm->refmap, "get");
  r = JS_Call(ctx, f, vm->refmap, 1, (JSValueConst *)args);
  JS_FreeValue(ctx, f);
  if (JS_IsNumber(r)) JS_ToInt32(ctx, &known, r);
  JS_FreeValue(ctx, r);
  if (known > 0) return known;
  if (vm->freeref > 0) {
    id = vm->freeref;
    JS_ToInt32(ctx, &vm->freeref, vm->refs[id]);
  }
  else {
    if (vm->nrefs >= vm->sizerefs) {
      vm->sizerefs = vm->sizerefs * 2 + 32;
      vm->refs = (JSValue *)realloc(vm->refs, sizeof(JSValue) * (size_t)vm->sizerefs);
    }
    id = vm->nrefs++;
  }
  vm->refs[id] = JS_DupValue(ctx, *p);
  args[1] = JS_NewInt32(ctx, id);
  f = JS_GetPropertyStr(ctx, vm->refmap, "set");
  JS_FreeValue(ctx, JS_Call(ctx, f, vm->refmap, 2, (JSValueConst *)args));
  JS_FreeValue(ctx, f);
  return id;
}

static void js_getref (void *v, int ref) {
  JsVM *vm = (JsVM *)v;
  push(vm, ref > 0 && ref < vm->nrefs ? JS_DupValue(vm->ctx, vm->refs[ref]) : JS_UNDEFINED);
}

static void js_unref (void *v, int ref) {
  JsVM *vm = (JsVM *)v;
  JSContext *ctx = vm->ctx;
  JSValue value, f;
  if (ref <= 0 || ref >= vm->nrefs || !JS_IsObject(vm->refs[ref])) return;
  value = vm->refs[ref];
  vm->refs[ref] = JS_NewInt32(ctx, vm->freeref);
  vm->freeref = ref;
  f = JS_GetPropertyStr(ctx, vm->refmap, "delete");
  JS_FreeValue(ctx, JS_Call(ctx, f, vm->refmap, 1, (JSValueConst *)&value));
  JS_FreeValue(ctx, f);
  JS_FreeValue(ctx, value);
}

static void js_newlist (void *v) { push((JsVM *)v, JS_NewArray(((JsVM *)v)->ctx)); }
static void js_newmap (void *v) { push((JsVM *)v, JS_NewObject(((JsVM *)v)->ctx)); }

static int js_length (void *v, int idx) {
  JsVM *vm = (JsVM *)v;
  JSValue *p = at(vm, idx);
  int64_t n = 0;
  if (p && JS_IsObject(*p) && JS_GetLength(vm->ctx, *p, &n) < 0) JS_FreeValue(vm->ctx, JS_GetException(vm->ctx));
  return (int)n;
}

static JSValue checked (JsVM *vm, JSValue value) {
  if (!JS_IsException(value)) return value;
  JS_FreeValue(vm->ctx, JS_GetException(vm->ctx));
  return JS_UNDEFINED;
}

static void js_geti (void *v, int idx, int i) {
  JsVM *vm = (JsVM *)v;
  JSValue *p = at(vm, idx);
  push(vm, p ? checked(vm, JS_GetPropertyUint32(vm->ctx, *p, (uint32_t)i)) : JS_UNDEFINED);
}

static void js_append (void *v, int idx) {
  JsVM *vm = (JsVM *)v;
  JSValue *p = at(vm, idx), list = p ? *p : JS_UNDEFINED, value = pop(vm);
  int64_t n = 0;
  if (!p) { JS_FreeValue(vm->ctx, value); return; }
  JS_GetLength(vm->ctx, list, &n);
  JS_SetPropertyUint32(vm->ctx, list, (uint32_t)n, value);
}

static int js_getkey (void *v, int idx, const char *key) {
  JsVM *vm = (JsVM *)v;
  JSValue *p = at(vm, idx), value;
  if (!p) return FVM_NONE;
  value = checked(vm, JS_GetPropertyStr(vm->ctx, *p, key));
  if (JS_IsUndefined(value)) return FVM_NONE;
  push(vm, value);
  return js_type(vm, -1);
}

static void js_setkey (void *v, int idx, const char *key) {
  JsVM *vm = (JsVM *)v;
  JSValue *p = at(vm, idx), object = p ? *p : JS_UNDEFINED, value = pop(vm);
  if (!p) { JS_FreeValue(vm->ctx, value); return; }
  JS_DefinePropertyValueStr(vm->ctx, object, key, value, JS_PROP_C_W_E);
}

static void js_keys (void *v, int idx) {
  JsVM *vm = (JsVM *)v;
  JSValue *p = at(vm, idx), list = JS_NewArray(vm->ctx);
  JSPropertyEnum *tab;
  uint32_t n, i;
  if (p && JS_GetOwnPropertyNames(vm->ctx, &tab, &n, *p, JS_GPN_STRING_MASK | JS_GPN_ENUM_ONLY) == 0) {
    for (i = 0; i < n; i++) JS_SetPropertyUint32(vm->ctx, list, i, JS_AtomToString(vm->ctx, tab[i].atom));
    JS_FreePropertyEnum(vm->ctx, tab, n);
  }
  push(vm, list);
}

static void js_collect (void *v) { JS_RunGC(((JsVM *)v)->rt); }

static int js_memorykb (void *v) {
  JSMemoryUsage usage;
  JS_ComputeMemoryUsage(((JsVM *)v)->rt, &usage);
  return (int)(usage.malloc_size / 1024);
}

/* ------------------------------------------------------------------
** Abrir y cerrar
** ------------------------------------------------------------------ */

static void js_close (void *v) {
  JsVM *vm = (JsVM *)v;
  JSContext *ctx = vm->ctx;
  int i;
  vm->closing = 1;
  vm->base = 0;
  drop(vm, 0);
  if (vm->text) JS_FreeCString(ctx, vm->text);
  for (i = 0; i < vm->nrefs; i++) JS_FreeValue(ctx, vm->refs[i]);
  for (i = 0; i < vm->npinned; i++) JS_FreeValue(ctx, vm->pinned[i]);
  JS_FreeValue(ctx, vm->refmap);
  JS_FreeValue(ctx, vm->listproto);
  JS_FreeValue(ctx, vm->rejected);
  JS_FreeContext(ctx);
  JS_RunGC(vm->rt);
  JS_FreeRuntime(vm->rt);
  free(vm->cache);
  free(vm->pinned);
  free(vm->refs);
  free(vm->stack);
  free(vm);
}

static const fluxvm_Api js_api = {
  js_close, js_run, js_call, js_callmethod, js_jobs, js_gettop, js_settop, js_type, js_toboolean, js_tonumber, js_tostring,
  js_objectid, js_pushnull, js_pushboolean, js_pushinteger, js_pushnumber, js_pushstring, js_pushvalue, js_pushobject,
  js_pushcached, js_getglobal, js_setglobal, js_ref, js_getref, js_unref, js_newlist, js_newmap, js_length, js_geti, js_append,
  js_getkey, js_setkey, js_keys, js_collect, js_memorykb
};

static void newclass (JSRuntime *rt, JSClassID *id, const char *name, JSClassFinalizer *finalizer, JSClassGCMark *mark,
                      JSClassCall *call, JSClassExoticMethods *exotic) {
  JSClassDef def;
  memset(&def, 0, sizeof(def));
  def.class_name = name;
  def.finalizer = finalizer;
  def.gc_mark = mark;
  def.call = call;
  def.exotic = exotic;
  JS_NewClassID(rt, id);
  JS_NewClass(rt, *id, &def);
}

const char *fluxvm_js_version (void) { return JS_GetVersion(); }

void *fluxvm_js_new (int scriptid) {
  JsVM *vm = (JsVM *)calloc(1, sizeof(JsVM));
  JSContext *ctx;
  JSValue global, proto, objectproto, result;
  if (!vm) return NULL;
  vm->b.api = &js_api;
  vm->b.scriptid = scriptid;
  vm->nrefs = 1;	/* el 0 no se usa */
  vm->rt = JS_NewRuntime();
  if (!vm->rt) { free(vm); return NULL; }
  JS_SetRuntimeOpaque(vm->rt, vm);
  JS_SetMaxStackSize(vm->rt, 512 * 1024);
  newclass(vm->rt, &class_object, "HaxeObject", host_finalizer, host_mark, NULL, &host_exotic);
  newclass(vm->rt, &class_type, "HaxeClass", host_finalizer, host_mark, host_call, &host_exotic);
  newclass(vm->rt, &class_function, "HaxeFunction", host_finalizer, host_mark, host_call, NULL);
  newclass(vm->rt, &class_list, "HaxeArray", host_finalizer, host_mark, NULL, &host_exotic);
  newclass(vm->rt, &class_global, "HaxeGlobal", NULL, NULL, NULL, &global_exotic);
  newclass(vm->rt, &class_super, "HaxePrototype", NULL, NULL, NULL, &super_exotic);
  vm->ctx = ctx = JS_NewContext(vm->rt);
  vm->sizerefs = 32;
  vm->refs = (JSValue *)malloc(sizeof(JSValue) * 32);
  vm->refs[0] = JS_UNDEFINED;
  vm->listproto = vm->rejected = vm->refmap = JS_UNDEFINED;
  global = JS_GetGlobalObject(ctx);

  proto = JS_NewObject(ctx);
  objectproto = JS_GetPrototype(ctx, proto);	/* Object.prototype */
  JS_FreeValue(ctx, proto);
  { /* las funciones de Haxe tienen call, apply y bind */
    JSValue function = JS_GetPropertyStr(ctx, global, "Function");
    JS_SetClassProto(ctx, class_function, JS_GetPropertyStr(ctx, function, "prototype"));
    JS_FreeValue(ctx, function);
  }

  JS_DefinePropertyValueStr(ctx, global, "__print", JS_NewCFunction(ctx, f_print, "__print", 2), JS_PROP_CONFIGURABLE);
  JS_DefinePropertyValueStr(ctx, global, "__listen", JS_NewCFunction(ctx, f_listen, "__listen", 1), JS_PROP_CONFIGURABLE);
  JS_DefinePropertyValueStr(ctx, global, "__module", JS_NewCFunction(ctx, f_module, "__module", 2), JS_PROP_CONFIGURABLE);
  JS_DefinePropertyValueStr(ctx, global, "__eval", JS_NewCFunction(ctx, f_eval, "__eval", 2), JS_PROP_CONFIGURABLE);
  JS_DefinePropertyValueStr(ctx, global, "__call", JS_NewCFunction(ctx, f_call, "__call", 2), JS_PROP_CONFIGURABLE);
  JS_DefinePropertyValueStr(ctx, global, "__instance", JS_NewCFunction(ctx, f_instance, "__instance", 2), JS_PROP_CONFIGURABLE);
  JS_DefinePropertyValueStr(ctx, global, "__keys", JS_NewCFunctionMagic(ctx, f_query, "__keys", 1, JS_CFUNC_generic_magic, FVM_KKEYS), JS_PROP_CONFIGURABLE);
  JS_DefinePropertyValueStr(ctx, global, "__text", JS_NewCFunctionMagic(ctx, f_query, "__text", 1, JS_CFUNC_generic_magic, FVM_KTOSTRING), JS_PROP_CONFIGURABLE);
  JS_DefinePropertyValueStr(ctx, global, "__items", JS_NewCFunctionMagic(ctx, f_query, "__items", 1, JS_CFUNC_generic_magic, FVM_KITER), JS_PROP_CONFIGURABLE);

  vm->rejected = JS_NewArray(ctx);
  result = JS_Eval(ctx, prelude, sizeof(prelude) - 1, "<fluxvm>", JS_EVAL_TYPE_GLOBAL);
  if (JS_IsObject(result)) { /* [Map para las referencias, prototipo de las listas, de los objetos, de las clases] */
    vm->refmap = JS_GetPropertyUint32(ctx, result, 0);
    vm->listproto = JS_GetPropertyUint32(ctx, result, 1);
    JS_SetClassProto(ctx, class_object, JS_GetPropertyUint32(ctx, result, 2));
    JS_SetClassProto(ctx, class_type, JS_GetPropertyUint32(ctx, result, 3));
  }
  else {
    JSValue error = JS_GetException(ctx);
    const char *text = JS_ToCString(ctx, error);
    fprintf(stderr, "fluxvm_js: %s\n", text ? text : "error");
    if (text) JS_FreeCString(ctx, text);
    JS_FreeValue(ctx, error);
  }
  JS_FreeValue(ctx, result);

  proto = JS_NewObjectProtoClass(ctx, objectproto, class_global);
  JS_SetPrototype(ctx, global, proto);
  JS_FreeValue(ctx, proto);
  JS_FreeValue(ctx, objectproto);
  JS_FreeValue(ctx, global);

  JS_SetInterruptHandler(vm->rt, interrupt, vm);
  JS_SetModuleLoaderFunc(vm->rt, module_name, module_load, vm);
  JS_SetHostPromiseRejectionTracker(vm->rt, track_rejection, vm);
  return vm;
}

#endif /* FLUXVM_OLD_COMPILER */
