/*
** fluxvm_py.c
** Python para fluxvm_api.h, con pocketpy (source/flux/vendor/pocketpy, MIT).
**
** Cada script tiene su propia VM de pocketpy (hay hasta PK_MAX_VMS). Las clases
** de Haxe son clases de Python, asi un script puede heredar de ellas; los
** objetos le piden a Haxe cada campo y cada metodo.
*/

#include "fluxvm_api.h"

#ifndef FLUXVM_OLD_COMPILER
#include "pocketpy/interpreter/vm.h"
#include "pocketpy/objects/error.h"
#include "pocketpy/objects/exception.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef struct PyVM {
  fluxvm_Base b;
  int index;	/* su numero en pocketpy */
  VM *machine;
  py_TValue *stack;	/* [base, top) es de la llamada actual */
  int top, base, size;
  py_TValue *refs;
  int nrefs, sizerefs, freeref;
  struct { PyObject *key; int ref; } *known;	/* objeto -> su numero en refs */
  int nknown, sizeknown;
  py_TValue *cache;	/* el objeto de cada id; no lo mantiene vivo */
  int sizecache;
  py_TValue *pinned;	/* objetos a los que el script les agrego algo */
  int npinned, sizepinned;
  int *classes;	/* tipo de Python -> id de la clase de Haxe */
  int sizeclasses;
  py_TValue methods, supers;	/* nombre -> la funcion que llama a ese metodo */
  py_TValue start;	/* start(corrutina) del preludio */
  py_GlobalRef module;
  py_Type t_object, t_list, t_map, t_function;
  int closing;
} PyVM;

/* lo que tiene adentro cada objeto de Haxe */
typedef struct Host {
  int id;	/* 0: todavia no se llamo a super().__init__() */
  int linked;	/* es de una clase del script: Haxe lo tiene hasta que se destruye */
  int pinned;
} Host;

static char used[PK_MAX_VMS];

#define current()	((PyVM *)py_getvmctx())
#define use(vm)	(pk_current_vm = (vm)->machine)

/* lo que puede usar un script de la pila de C (en Windows y Android son 1 MB en total) */
#define NATIVE_STACK	(512 * 1024)

/* al empezar una llamada del juego */
static void enter (PyVM *vm) {
  char here;
  use(vm);
  if (vm->b.depth <= 1) vm->machine->native_stack_limit = (uintptr_t)&here > NATIVE_STACK ? &here - NATIVE_STACK : NULL;
}

/* ------------------------------------------------------------------
** La pila
** ------------------------------------------------------------------ */

static py_TValue *at (PyVM *vm, int idx) {
  int i = idx > 0 ? vm->base + idx - 1 : vm->top + idx;
  return (idx != 0 && i >= vm->base && i < vm->top) ? &vm->stack[i] : NULL;
}

static py_TValue *slot (PyVM *vm) {
  if (vm->top >= vm->size) {
    vm->size = vm->size * 2 + 64;
    vm->stack = (py_TValue *)realloc(vm->stack, sizeof(py_TValue) * (size_t)vm->size);
  }
  py_newnil(&vm->stack[vm->top]);
  return &vm->stack[vm->top++];
}

static void push (PyVM *vm, py_Ref v) {
  py_TValue value = *v; /* 'v' puede estar en la misma pila, que se puede mover */
  *slot(vm) = value;
}

static void pushtext (PyVM *vm, const char *text) {
  py_TValue value;
  py_newstr(&value, text ? text : "");
  *slot(vm) = value;
}

static py_TValue pop (PyVM *vm) {
  return vm->top > vm->base ? vm->stack[--vm->top] : *py_None();
}

/* ------------------------------------------------------------------
** Pedirle algo a Haxe
** ------------------------------------------------------------------ */

typedef struct Call { int base, top; } Call;

static Call begin (PyVM *vm) {
  Call c;
  c.base = vm->base;
  c.top = vm->top;
  vm->base = vm->top;
  return c;
}

static void end (PyVM *vm, Call c) {
  vm->top = c.top;
  vm->base = c.base;
}

static Host *hostof (PyVM *vm, py_Ref v) {
  return v->is_ptr && v->type != tp_type && py_issubclass(v->type, vm->t_object) ? (Host *)py_touserdata(v) : NULL;
}

static bool nohost (py_Ref self) {
  return py_exception(tp_RuntimeError, "falta llamar a super().__init__() en la clase %t", self->type);
}

/*
** Devuelve lo mismo que fluxvm_dispatch. Con 'result', deja ahi el valor de
** arriba. Si hubo un error lo tira en Python.
*/
static int ask (PyVM *vm, Call c, int kind, int id, py_TValue *result) {
  int n = -1, i;
  for (i = vm->base; i < vm->top; i++) {
    Host *h = hostof(vm, &vm->stack[i]);
    if (h && h->id <= 0) {
      nohost(&vm->stack[i]);
      end(vm, c);
      return -1;
    }
  }
  if (vm->closing) py_exception(tp_RuntimeError, "el script ya se cerro");
  else {
    n = fluxvm_dispatch(vm, kind, id);
    use(vm); /* Haxe pudo correr otro script */
    if (n < 0) {
      py_TValue *top = vm->top > vm->base ? &vm->stack[vm->top - 1] : NULL;
      py_exception(tp_RuntimeError, "%s", top && py_isstr(top) ? py_tostr(top) : "error");
    }
    else if (result) {
      if (n > 0 && vm->top > vm->base) *result = vm->stack[vm->top - 1];
      else py_newnone(result);
    }
  }
  end(vm, c);
  return n;
}

/* ------------------------------------------------------------------
** Objetos de Haxe
** ------------------------------------------------------------------ */

static int classid (PyVM *vm, py_Type type) {
  return type > 0 && type < vm->sizeclasses ? vm->classes[type] : 0;
}

/* es una clase de Haxe, y no una del script que hereda de ella */
static int isnative (PyVM *vm, py_Type type) {
  return type == vm->t_object || type == vm->t_list || type == vm->t_map || type == vm->t_function || classid(vm, type) > 0;
}

/* la clase de Haxe de la que hereda ese tipo */
static py_Type nativeof (PyVM *vm, py_Type type) {
  while (type > 0 && !isnative(vm, type)) type = py_tpbase(type);
  return type;
}

/* lo que esta en la clase del script (o en las que hereda, hasta la de Haxe) */
static py_Ref inscript (PyVM *vm, py_Type type, py_Name name) {
  while (type > 0 && !isnative(vm, type)) {
    py_Ref found = py_getdict(py_tpobject(type), name);
    if (found) return found;
    type = py_tpbase(type);
  }
  return NULL;
}

static void host_dtor (void *ud) {
  Host *h = (Host *)ud;
  PyVM *vm = current();
  if (!vm || h->id <= 0) return;
  if (h->id < vm->sizecache) py_newnil(&vm->cache[h->id]);
  if (!vm->closing) fluxvm_release(vm, h->id);
}

static void remember (PyVM *vm, int id, py_Ref obj) {
  if (id >= vm->sizecache) {
    int i, size = id * 2 + 64;
    vm->cache = (py_TValue *)realloc(vm->cache, sizeof(py_TValue) * (size_t)size);
    for (i = vm->sizecache; i < size; i++) py_newnil(&vm->cache[i]);
    vm->sizecache = size;
  }
  vm->cache[id] = *obj;
}

/* si el script le agrego algo, no se puede soltar: se perderia */
static void pin (PyVM *vm, py_Ref obj, Host *h) {
  if (h->pinned || h->linked || h->id <= 0) return;
  h->pinned = 1;
  if (vm->npinned >= vm->sizepinned) {
    vm->sizepinned = vm->sizepinned * 2 + 32;
    vm->pinned = (py_TValue *)realloc(vm->pinned, sizeof(py_TValue) * (size_t)vm->sizepinned);
  }
  vm->pinned[vm->npinned++] = *obj;
}

static void on_gc_mark (void (*mark)(py_Ref, void *), void *ctx) {
  PyVM *vm = current();
  int i;
  if (!vm) return;
  for (i = 0; i < vm->top; i++) mark(&vm->stack[i], ctx);
  for (i = 1; i < vm->nrefs; i++) mark(&vm->refs[i], ctx);
  for (i = 0; i < vm->npinned; i++) mark(&vm->pinned[i], ctx);
  mark(&vm->methods, ctx);
  mark(&vm->supers, ctx);
  mark(&vm->start, ctx);
}

/* los argumentos de una funcion f(self, *args, **kwargs); los que tienen nombre van juntos al final: tween(x, {...}, 1, ease=...) */
static void pushargs (PyVM *vm, py_Ref args, py_Ref kwargs) {
  int i, n = py_tuple_len(args);
  for (i = 0; i < n; i++) push(vm, py_tuple_getitem(args, i));
  if (kwargs && py_dict_len(kwargs) > 0) push(vm, kwargs);
}

/* el id del objeto (o de la clase) que esta en self */
static int idof (PyVM *vm, py_Ref self) {
  Host *h;
  if (self->type == tp_type) return classid(vm, py_totype(self));
  h = hostof(vm, self);
  return h ? h->id : 0;
}

/* objeto.metodo(...): el nombre esta en la funcion */
static bool f_method (int argc, py_Ref argv) {
  py_TValue fn = *py_inspect_currentfunction();
  PyVM *vm = current();
  int id = idof(vm, &argv[0]);
  Call c;
  (void)argc;
  if (id <= 0) return nohost(&argv[0]);
  c = begin(vm);
  push(vm, py_getslot(&fn, 0));
  pushargs(vm, &argv[1], &argv[2]);
  return ask(vm, c, FVM_KMETHOD, id, py_retval()) >= 0;
}

/* super().metodo(...) */
static bool f_super (int argc, py_Ref argv) {
  py_TValue fn = *py_inspect_currentfunction();
  PyVM *vm = current();
  int id = idof(vm, &argv[0]);
  Call c;
  (void)argc;
  if (id <= 0) return nohost(&argv[0]);
  c = begin(vm);
  push(vm, py_getslot(&fn, 0));
  pushargs(vm, &argv[1], &argv[2]);
  return ask(vm, c, FVM_KSUPER, id, py_retval()) >= 0;
}

/* la funcion que llama a ese metodo: se hace una vez por nombre */
static py_Ref namedfunction (py_Ref table, py_Name name, py_CFunction f) {
  py_Ref found = py_getdict(table, name);
  if (!found) {
    py_TValue fn;
    py_newfunction(&fn, "metodo(self, *args, **kwargs)", f, NULL, 1);
    py_newstr(py_getslot(&fn, 0), py_name2str(name));
    py_setdict(table, name, &fn);
    found = py_getdict(table, name);
  }
  return found;
}

static int dunder (py_Name name) {
  const char *s = py_name2str(name);
  return s[0] == '_' && s[1] == '_';
}

/* KGET con el valor en py_retval(): 1 lo tiene, 2 es un metodo, 0 no, -1 error */
static int hostget (PyVM *vm, int id, py_Ref key) {
  Call c = begin(vm);
  py_TValue value;
  int n;
  push(vm, key);
  n = ask(vm, c, FVM_KGET, id, &value);
  if (n == 1) *py_retval() = value;
  return n;
}

/* 'FlxSprite' object has no attribute 'nada' (y no 'HaxeObject') */
static bool noattribute (PyVM *vm, py_Ref self, py_Name name) {
  int id = idof(vm, self);
  py_TValue text;
  int isclass = self->type == tp_type;
  int hasdict = self->type != vm->t_list && self->type != vm->t_map; /* esas se crean sin diccionario: py_getdict leeria cualquier cosa */
  if (id <= 0 || dunder(name) || (!isclass && !isnative(vm, self->type)) || (hasdict && py_getdict(self, name)) || py_tpfindname(isclass ? py_totype(self) : self->type, name))
    return py_getattr_nohook(self, name);
  if (ask(vm, begin(vm), FVM_KDESCRIBE, id, &text) < 0) return false;
  return py_exception(tp_AttributeError, isclass ? "type object '%s' has no attribute '%n'" : "'%s' object has no attribute '%n'", py_isstr(&text) ? py_tostr(&text) : "?", name);
}

static bool host_getattr (py_Ref self, py_Name name) {
  PyVM *vm = current();
  Host *h = (Host *)py_touserdata(self);
  int n;
  if (dunder(name) || inscript(vm, self->type, name)) return py_getattr_nohook(self, name);
  if ((self->type == vm->t_list || self->type == vm->t_map) && py_tpfindname(self->type, name)) return py_getattr_nohook(self, name);
  if (h->id > 0) {
    n = hostget(vm, h->id, py_name2ref(name));
    if (n < 0) return false;
    if (n == 1) return true;
    if (n == 2) {
      py_newboundmethod(py_retval(), self, namedfunction(&vm->methods, name, f_method));
      return true;
    }
  }
  return noattribute(vm, self, name);
}

static bool host_setattr (py_Ref self, py_Name name, py_Ref val) {
  PyVM *vm = current();
  Host *h = (Host *)py_touserdata(self);
  py_Ref mine = inscript(vm, self->type, name);
  if (mine && py_istype(mine, tp_property)) return py_setattr_nohook(self, name, val);
  if (h->id > 0) {
    Call c = begin(vm);
    int n;
    push(vm, py_name2ref(name));
    push(vm, val);
    n = ask(vm, c, FVM_KSET, h->id, NULL);
    if (n != 0) return n > 0;
    pin(vm, self, h);
  }
  return py_setattr_nohook(self, name, val);
}

/* para llamar un metodo sin crear antes el objeto que lo une con self */
static bool host_getunbound (py_Ref self, py_Name name) {
  PyVM *vm = current();
  int super = self->type == tp_super;
  py_Type type = super ? *(py_Type *)py_touserdata(self) : self->type;
  py_Ref found = dunder(name) ? py_tpfindname(type, name) : inscript(vm, type, name);
  if (!found && !super && (type == vm->t_list || type == vm->t_map)) found = py_tpfindname(type, name);
  if (found) {
    if (found->type != tp_function && found->type != tp_nativefunc) return false;
    *py_retval() = *found;
    return true;
  }
  if (dunder(name)) return false;
  if (super) {
    int id = classid(vm, nativeof(vm, type));
    Call c = begin(vm);
    push(vm, py_name2ref(name));
    if (id <= 0) {
      end(vm, c);
      return false;
    }
    if (ask(vm, c, FVM_KHASMETHOD, id, NULL) <= 0) {
      if (py_checkexc()) py_clearexc(NULL);
      return false;
    }
    *py_retval() = *namedfunction(&vm->supers, name, f_super);
    return true;
  }
  {
    int id = ((Host *)py_touserdata(self))->id;
    if (id <= 0) return false;
    if (hostget(vm, id, py_name2ref(name)) == 2) {
      *py_retval() = *namedfunction(&vm->methods, name, f_method);
      return true;
    }
    if (py_checkexc()) py_clearexc(NULL); /* lo vuelve a tirar host_getattr */
    return false;
  }
}

/* Clase.campo */
static bool type_getattr (py_Ref self, py_Name name) {
  PyVM *vm = current();
  int id = vm ? classid(vm, py_totype(self)) : 0;
  if (id > 0 && !dunder(name)) {
    int n = hostget(vm, id, py_name2ref(name));
    if (n < 0) return false;
    if (n == 1) return true;
    if (n == 2) {
      py_newboundmethod(py_retval(), self, namedfunction(&vm->methods, name, f_method));
      return true;
    }
  }
  return vm ? noattribute(vm, self, name) : py_getattr_nohook(self, name);
}

static bool type_setattr (py_Ref self, py_Name name, py_Ref val) {
  PyVM *vm = current();
  int id = vm ? classid(vm, py_totype(self)) : 0;
  if (id > 0 && !dunder(name)) {
    Call c = begin(vm);
    int n;
    push(vm, py_name2ref(name));
    push(vm, val);
    n = ask(vm, c, FVM_KSET, id, NULL);
    if (n != 0) return n > 0;
  }
  return py_setattr_nohook(self, name, val);
}

static bool setfield (py_Ref key, py_Ref val, void *ctx) {
  return py_setattr((py_Ref)ctx, py_name(py_tostr(key)), val);
}

/* Clase(...): si es la de Haxe, el objeto ya sale hecho; si es una del script, lo termina __init__ */
static bool host_new (int argc, py_Ref argv) {
  PyVM *vm = current();
  py_Type cls = py_totype(&argv[0]);
  int id = classid(vm, cls);
  (void)argc;
  if (id > 0) {
    py_Ref kwargs = &argv[2];
    Call c = begin(vm);
    py_TValue obj;
    pushargs(vm, &argv[1], NULL);
    if (ask(vm, c, FVM_KCALL, id, &obj) < 0) return false;
    if (py_dict_len(kwargs) > 0) { /* FlxSprite(10, 20, alpha=0.5) */
      bool ok;
      push(vm, &obj);
      ok = py_dict_apply(kwargs, setfield, &obj);
      pop(vm);
      if (!ok) return false;
    }
    *py_retval() = obj;
    return true;
  }
  memset(py_newobject(py_retval(), cls, -1, sizeof(Host)), 0, sizeof(Host));
  return true;
}

static bool addmethod (py_Name name, py_Ref val, void *ctx) {
  if (val->type == tp_function && !dunder(name)) py_list_append((py_Ref)ctx, py_name2ref(name));
  return true;
}

/* super().__init__(...) en una clase del script */
static bool host_init (int argc, py_Ref argv) {
  PyVM *vm = current();
  py_Ref self = &argv[0];
  Host *h = hostof(vm, self), *other;
  py_Type type, native;
  py_TValue names, made;
  Call c;
  (void)argc;
  if (!h) return py_exception(tp_TypeError, "no es un objeto del juego");
  if (h->id > 0) {
    py_newnone(py_retval());
    return true;
  }
  native = nativeof(vm, self->type);
  c = begin(vm);
  py_newlist(&names);
  push(vm, &names);
  for (type = self->type; type > 0 && type != native; type = py_tpbase(type)) py_applydict(py_tpobject(type), addmethod, &names);
  pushargs(vm, &argv[1], NULL);
  if (ask(vm, c, FVM_KEXTEND, classid(vm, native), &made) < 0) return false;
  other = hostof(vm, &made);
  if (!other) return py_exception(tp_RuntimeError, "no se pudo crear el objeto");
  h->id = other->id; /* self pasa a ser el objeto del juego */
  h->linked = 1;
  other->id = 0;
  remember(vm, h->id, self);
  c = begin(vm);
  push(vm, self);
  if (ask(vm, c, FVM_KLINK, h->id, NULL) < 0) return false;
  if (py_dict_len(&argv[2]) > 0 && !py_dict_apply(&argv[2], setfield, self)) return false; /* super().__init__(x, y, alpha=0.5) */
  py_newnone(py_retval());
  return true;
}

/* funcion de Haxe (...) */
static bool function_call (int argc, py_Ref argv) {
  PyVM *vm = current();
  Call c = begin(vm);
  (void)argc;
  pushargs(vm, &argv[1], &argv[2]);
  return ask(vm, c, FVM_KCALL, idof(vm, &argv[0]), py_retval()) >= 0;
}

static bool host_str (int argc, py_Ref argv) {
  PyVM *vm = current();
  int id = idof(vm, &argv[0]);
  (void)argc;
  if (id <= 0) {
    py_newfstr(py_retval(), "<%t>", argv[0].type);
    return true;
  }
  return ask(vm, begin(vm), FVM_KTOSTRING, id, py_retval()) >= 0;
}

static bool type_str (int argc, py_Ref argv) {
  PyVM *vm = current();
  int id = classid(vm, py_totype(&argv[0]));
  (void)argc;
  if (id <= 0) {
    py_newfstr(py_retval(), "<class '%t'>", py_totype(&argv[0]));
    return true;
  }
  return ask(vm, begin(vm), FVM_KTOSTRING, id, py_retval()) >= 0;
}

static int host_same (py_Ref a, py_Ref b) {
  PyVM *vm = current();
  Call c;
  py_TValue same;
  if (a->is_ptr && b->is_ptr && a->_obj == b->_obj) return 1;
  if (idof(vm, a) <= 0) return 0;
  c = begin(vm);
  push(vm, b);
  if (ask(vm, c, FVM_KEQUALS, idof(vm, a), &same) < 0) return -1;
  return py_isbool(&same) && py_tobool(&same);
}

static bool host_eq (int argc, py_Ref argv) {
  int same = host_same(&argv[0], &argv[1]);
  (void)argc;
  py_newbool(py_retval(), same > 0);
  return same >= 0;
}

static bool host_ne (int argc, py_Ref argv) {
  int same = host_same(&argv[0], &argv[1]);
  (void)argc;
  py_newbool(py_retval(), same <= 0);
  return same >= 0;
}

static bool host_hash (int argc, py_Ref argv) {
  (void)argc;
  py_newint(py_retval(), (py_i64)(intptr_t)argv[0]._obj);
  return true;
}

/* for nota in notes: los de una lista o un grupo; de un Map, las claves */
static bool host_iter (int argc, py_Ref argv) {
  PyVM *vm = current();
  py_TValue list;
  (void)argc;
  if (idof(vm, &argv[0]) <= 0) return nohost(&argv[0]);
  if (ask(vm, begin(vm), argv[0].type == vm->t_map ? FVM_KKEYS : FVM_KITER, idof(vm, &argv[0]), &list) < 0) return false;
  push(vm, &list);
  {
    bool ok = py_iter(&list);
    pop(vm);
    return ok;
  }
}

static bool host_len (int argc, py_Ref argv) {
  PyVM *vm = current();
  (void)argc;
  return ask(vm, begin(vm), FVM_KLENGTH, idof(vm, &argv[0]), py_retval()) >= 0;
}

static int lengthof (PyVM *vm, py_Ref self) {
  py_TValue n;
  if (ask(vm, begin(vm), FVM_KLENGTH, idof(vm, self), &n) < 0) return -1;
  return py_isint(&n) ? (int)py_toint(&n) : 0;
}

static bool callname (PyVM *vm, py_Ref self, const char *name, py_Ref a, py_Ref b) {
  Call c = begin(vm);
  pushtext(vm, name);
  if (a) push(vm, a);
  if (b) push(vm, b);
  return ask(vm, c, FVM_KMETHOD, idof(vm, self), py_retval()) >= 0;
}

/* lista[-1] */
static bool normalkey (PyVM *vm, py_Ref self, py_Ref key, py_TValue *out) {
  *out = *key;
  if (self->type == vm->t_list && py_isint(key) && py_toint(key) < 0) {
    int n = lengthof(vm, self);
    if (n < 0) return false;
    py_newint(out, py_toint(key) + n);
  }
  return true;
}

static bool host_getitem (int argc, py_Ref argv) {
  PyVM *vm = current();
  py_TValue key;
  int n;
  (void)argc;
  if (idof(vm, &argv[0]) <= 0) return nohost(&argv[0]);
  if (argv[1].type == tp_slice) { /* lista[1:3] */
    py_TValue list;
    bool ok;
    if (ask(vm, begin(vm), FVM_KITER, idof(vm, &argv[0]), &list) < 0) return false;
    push(vm, &list);
    ok = py_getitem(&list, &argv[1]);
    pop(vm);
    return ok;
  }
  if (argv[0].type == vm->t_map) { /* mapa['get'] es una clave, y no el metodo */
    if (!callname(vm, &argv[0], "exists", &argv[1], NULL)) return false;
    if (!py_isbool(py_retval()) || !py_tobool(py_retval())) return KeyError(&argv[1]);
    return callname(vm, &argv[0], "get", &argv[1], NULL);
  }
  if (!normalkey(vm, &argv[0], &argv[1], &key)) return false;
  n = hostget(vm, idof(vm, &argv[0]), &key);
  if (n < 0) return false;
  if (n == 1) return true;
  if (n == 2) {
    py_newboundmethod(py_retval(), &argv[0], namedfunction(&vm->methods, py_name(py_tostr(&key)), f_method));
    return true;
  }
  if (argv[0].type == vm->t_list) return py_exception(tp_IndexError, "list index out of range");
  return KeyError(&argv[1]);
}

static bool host_setitem (int argc, py_Ref argv) {
  PyVM *vm = current();
  py_TValue key;
  Call c;
  int n;
  (void)argc;
  if (idof(vm, &argv[0]) <= 0) return nohost(&argv[0]);
  if (!normalkey(vm, &argv[0], &argv[1], &key)) return false;
  c = begin(vm);
  push(vm, &key);
  push(vm, &argv[2]);
  n = ask(vm, c, FVM_KSET, idof(vm, &argv[0]), NULL);
  if (n < 0) return false;
  if (n == 0) return KeyError(&argv[1]);
  py_newnone(py_retval());
  return true;
}

static bool host_contains (int argc, py_Ref argv) {
  PyVM *vm = current();
  Call c;
  int n;
  (void)argc;
  if (idof(vm, &argv[0]) <= 0) return nohost(&argv[0]);
  if (argv[0].type == vm->t_list) return callname(vm, &argv[0], "contains", &argv[1], NULL);
  if (argv[0].type == vm->t_map) return callname(vm, &argv[0], "exists", &argv[1], NULL);
  c = begin(vm);
  push(vm, &argv[1]);
  n = ask(vm, c, FVM_KHAS, idof(vm, &argv[0]), NULL);
  py_newbool(py_retval(), n > 0);
  return n >= 0;
}

/* del lista[0], del mapa['x'] */
static bool host_delitem (int argc, py_Ref argv) {
  PyVM *vm = current();
  py_TValue key, one;
  bool ok;
  (void)argc;
  if (argv[0].type == vm->t_map) ok = callname(vm, &argv[0], "remove", &argv[1], NULL);
  else {
    if (!normalkey(vm, &argv[0], &argv[1], &key)) return false;
    py_newint(&one, 1);
    ok = callname(vm, &argv[0], "splice", &key, &one);
  }
  if (ok) py_newnone(py_retval());
  return ok;
}

/* ------------------------------------------------------------------
** Funciones del preludio (fluxvm_py_prelude.py)
** ------------------------------------------------------------------ */

static int isinstance_one (PyVM *vm, py_Ref obj, py_Ref cls) {
  int id;
  Call c;
  if (!py_checktype(cls, tp_type)) return -1;
  if (py_isinstance(obj, py_totype(cls))) return 1;
  id = classid(vm, py_totype(cls));
  if (id <= 0 || idof(vm, obj) <= 0) return 0;
  c = begin(vm);
  push(vm, obj);
  return ask(vm, c, FVM_KINSTANCE, id, NULL);
}

static bool f_isinstance (int argc, py_Ref argv) {
  PyVM *vm = current();
  int n = 0;
  PY_CHECK_ARGC(2);
  if (py_istuple(&argv[1])) {
    int i;
    for (i = 0; i < py_tuple_len(&argv[1]) && n == 0; i++) n = isinstance_one(vm, &argv[0], py_tuple_getitem(&argv[1], i));
  }
  else n = isinstance_one(vm, &argv[0], &argv[1]);
  py_newbool(py_retval(), n > 0);
  return n >= 0;
}

/* __flux_listen(evento) */
static bool f_listen (int argc, py_Ref argv) {
  PyVM *vm = current();
  Call c;
  PY_CHECK_ARGC(1);
  c = begin(vm);
  push(vm, &argv[0]);
  if (ask(vm, c, FVM_KLISTEN, 0, NULL) < 0) return false;
  py_newnone(py_retval());
  return true;
}

/* __flux_report(mensaje, por donde paso) */
static bool f_report (int argc, py_Ref argv) {
  PyVM *vm = current();
  Call c;
  PY_CHECK_ARGC(2);
  c = begin(vm);
  push(vm, &argv[0]);
  push(vm, &argv[1]);
  if (ask(vm, c, FVM_KPRINT, 3, NULL) < 0) return false;
  py_newnone(py_retval());
  return true;
}

/* __flux_call(objeto, metodo, ...): el metodo de Haxe */
static bool f_call (int argc, py_Ref argv) {
  PyVM *vm = current();
  Call c;
  int i;
  if (argc < 2 || idof(vm, &argv[0]) <= 0) return py_exception(tp_TypeError, "no es un objeto del juego");
  c = begin(vm);
  for (i = 1; i < argc; i++) push(vm, &argv[i]);
  return ask(vm, c, FVM_KMETHOD, idof(vm, &argv[0]), py_retval()) >= 0;
}

/* __flux_items(objeto) */
static bool f_items (int argc, py_Ref argv) {
  PyVM *vm = current();
  PY_CHECK_ARGC(1);
  if (idof(vm, &argv[0]) <= 0) return py_exception(tp_TypeError, "no es un objeto del juego");
  return ask(vm, begin(vm), FVM_KITER, idof(vm, &argv[0]), py_retval()) >= 0;
}

static const char prelude[] =
#include "fluxvm_py_prelude.h"
;

/* ------------------------------------------------------------------
** Lo que pide pocketpy
** ------------------------------------------------------------------ */

static void on_print (const char *text) {
  PyVM *vm = current();
  size_t len = strlen(text);
  char *line;
  Call c;
  if (!vm || vm->closing) return;
  line = (char *)malloc(len + 1);
  memcpy(line, text, len + 1);
  if (len > 0 && line[len - 1] == '\n') line[len - 1] = '\0';
  c = begin(vm);
  pushtext(vm, line);
  free(line);
  if (ask(vm, c, FVM_KPRINT, 0, NULL) < 0) py_clearexc(NULL);
}

static void on_flush (void) {}
static int on_getchr (void) { return EOF; }

static char *on_import (const char *path, int *size) {
  PyVM *vm = current();
  char name[PK_MAX_MODULE_PATH_LEN + 32], *data = NULL;
  size_t i, len = strlen(path);
  const char *from = "";
  int line = 0;
  Call c;
  py_Frame *frame;
  if (!vm || vm->closing || len >= sizeof(name) || len < 4 || strcmp(path + len - 3, ".py") != 0) return NULL;
  for (i = 0; i <= len; i++) name[i] = path[i] == '\\' ? '/' : path[i];
  frame = py_inspect_currentframe();
  if (frame) from = py_Frame_sourceloc(frame, &line);
  c = begin(vm);
  pushtext(vm, name);
  pushtext(vm, from);
  if (fluxvm_dispatch(vm, FVM_KMODULE, 0) == 2) {
    int n = 0;
    const char *code = py_tostrn(&vm->stack[vm->top - 1], &n);
    data = (char *)py_malloc((size_t)n + 1);
    memcpy(data, code, (size_t)n);
    data[n] = '\0';
    if (size) *size = n;
  }
  use(vm);
  end(vm, c);
  return data;
}

static int lookup (const char *name, int keep) {
  PyVM *vm = current();
  py_TValue value;
  Call c;
  int n;
  if (!vm || vm->closing) return 0;
  c = begin(vm);
  pushtext(vm, name);
  n = ask(vm, c, FVM_KGLOBAL, 0, &value);
  if (n <= 0) return n;
  if (n == 3 && keep) py_setdict(vm->machine->builtins, py_name(name), &value); /* una clase o una funcion: no cambia */
  *py_retval() = value;
  return 1;
}

static int on_getglobal (py_Name name) { return lookup(py_name2str(name), 1); }
static int on_importvalue (const char *path) { return strchr(path, '.') ? lookup(path, 0) : 0; }

static int on_setglobal (py_Name name, py_Ref val) {
  PyVM *vm = current();
  Call c;
  if (!vm || vm->closing) return 0;
  c = begin(vm);
  push(vm, py_name2ref(name));
  push(vm, val);
  return ask(vm, c, FVM_KSETGLOBAL, 0, NULL);
}

static bool on_interrupt (void) {
  PyVM *vm = current();
  return vm && vm->b.deadline > 0 && fluxvm_time() > vm->b.deadline;
}

/* ------------------------------------------------------------------
** Correr codigo
** ------------------------------------------------------------------ */

/* saca el error de Python y deja el mensaje y por donde paso */
static int fail (PyVM *vm, py_StackRef p0) {
  py_TValue exc = vm->machine->unhandled_exc;
  char *message = safe_stringify_exception(&exc), *trace = py_formatexc(), *text;
  const char *type = py_tpname(exc.type);
  size_t size = strlen(type) + strlen(message) + 3;
  text = (char *)malloc(size);
  snprintf(text, size, "%s: %s", type, message);
  py_clearexc(p0);
  pushtext(vm, text);
  pushtext(vm, trace);
  free(text);
  py_free(message);
  if (trace) py_free(trace);
  return 1;
}

static int finish (PyVM *vm, bool ok, py_StackRef p0) {
  if (!ok) return fail(vm, p0);
  if (py_retval()->type == tp_generator && !py_isnil(&vm->start)) { /* una funcion con yield: corre como una corrutina */
    py_TValue routine = *py_retval();
    push(vm, &routine);
    ok = py_call(&vm->start, 1, &routine);
    pop(vm);
    if (!ok) return fail(vm, p0);
    py_newnone(py_retval());
  }
  push(vm, py_retval());
  return 0;
}

static int py_run (void *v, const char *name, const char *source, int mode) {
  PyVM *vm = (PyVM *)v;
  py_StackRef p0;
  bool ok;
  enter(vm);
  p0 = vm->machine->stack.sp;
  ok = py_exec(source, name, mode == FVM_EXPRESSION ? EVAL_MODE : EXEC_MODE, vm->module);
  if (ok && mode != FVM_EXPRESSION) py_newnone(py_retval());
  return finish(vm, ok, p0);
}

/* cuantos argumentos se le pasan: si el juego da de mas o de menos, no es un error */
static int arity (py_Ref f, int nargs) {
  int self = 0, required, most;
  const FuncDecl *decl;
  if (f->type == tp_boundmethod) {
    self = 1;
    f = py_getslot(f, 1);
  }
  if (f->type != tp_function) return nargs;
  decl = ((Function *)py_touserdata(f))->decl;
  required = decl->args.length - self;
  most = required + decl->kwargs.length;
  if (nargs < required) return required;
  return decl->starred_arg == -1 && nargs > most ? most : nargs;
}

/* llama a 'f' con lo que hay en la pila desde 'first' */
static int docall (PyVM *vm, py_Ref f, py_Ref self, int first, int nargs, int drop) {
  py_StackRef p0 = vm->machine->stack.sp;
  int i, count = arity(f, self ? nargs + 1 : nargs) - (self ? 1 : 0);
  py_push(f);
  if (self) py_push(self);
  else py_pushnil();
  for (i = 0; i < count; i++) {
    if (i < nargs) py_push(&vm->stack[first + i]);
    else py_pushnone();
  }
  vm->top = drop;
  return finish(vm, py_vectorcall((uint16_t)(count < 0 ? 0 : count), 0), p0);
}

static int py_docall (void *v, int nargs) {
  PyVM *vm = (PyVM *)v;
  int first = vm->top - nargs;
  py_TValue f = vm->stack[first - 1];
  enter(vm);
  return docall(vm, &f, NULL, first, nargs, first - 1);
}

static int py_callmethod (void *v, const char *name, int nargs) {
  PyVM *vm = (PyVM *)v;
  int first = vm->top - nargs;
  py_TValue self = vm->stack[first - 1], f;
  py_StackRef p0;
  enter(vm);
  p0 = vm->machine->stack.sp;
  if (strcmp(name, "__str__") == 0) {
    vm->top = first - 1;
    return finish(vm, py_str(&self), p0);
  }
  if (hostof(vm, &self)) { /* el de la clase del script, y no el de Haxe (que lo volveria a llamar) */
    py_Ref mine = inscript(vm, self.type, py_name(name));
    if (mine && mine->type == tp_function) {
      f = *mine;
      return docall(vm, &f, &self, first, nargs, first - 1);
    }
  }
  if (!py_getattr(&self, py_name(name))) {
    vm->top = first - 1;
    return fail(vm, p0);
  }
  f = *py_retval();
  return docall(vm, &f, NULL, first, nargs, first - 1);
}

static void py_jobs (void *v) { (void)v; }

/* ------------------------------------------------------------------
** Valores
** ------------------------------------------------------------------ */

static int py_gettop (void *v) { PyVM *vm = (PyVM *)v; return vm->top - vm->base; }

static void py_settop (void *v, int idx) {
  PyVM *vm = (PyVM *)v;
  int top = idx >= 0 ? vm->base + idx : vm->top + idx + 1;
  if (top < vm->base) top = vm->base;
  while (vm->top < top) py_newnone(slot(vm));
  vm->top = top;
}

static int py_valuetype (void *v, int idx) {
  PyVM *vm = (PyVM *)v;
  py_TValue *p = at(vm, idx);
  Host *h;
  if (!p) return FVM_NONE;
  use(vm);
  switch (p->type) {
    case 0: case tp_NoneType: case tp_ellipsis: return FVM_NULL;
    case tp_bool: return FVM_BOOL;
    case tp_int: return FVM_INT;
    case tp_float: return FVM_NUMBER;
    case tp_str: return FVM_STRING;
    case tp_list: case tp_tuple: return FVM_LIST;
    case tp_dict: return FVM_MAP;
    case tp_function: case tp_nativefunc: case tp_boundmethod: return FVM_FUNCTION;
    case tp_type: return classid(vm, py_totype(p)) > 0 ? FVM_OBJECT : FVM_FUNCTION;
  }
  h = hostof(vm, p);
  if (h && h->id > 0) return p->type == vm->t_function ? FVM_HOSTFUNCTION : FVM_OBJECT;
  return FVM_OTHER;
}

static int py_toboolean (void *v, int idx) {
  py_TValue *p = at((PyVM *)v, idx);
  return p && py_isbool(p) ? py_tobool(p) : 0;
}

static double py_tonumber (void *v, int idx) {
  py_TValue *p = at((PyVM *)v, idx);
  if (!p) return 0;
  if (py_isint(p)) return (double)py_toint(p);
  return py_isfloat(p) ? py_tofloat(p) : 0;
}

static const char *py_totext (void *v, int idx, int *length) {
  py_TValue *p = at((PyVM *)v, idx);
  *length = -1;
  return p && py_isstr(p) ? py_tostrn(p, length) : NULL;
}

static int py_objectid (void *v, int idx) {
  PyVM *vm = (PyVM *)v;
  py_TValue *p = at(vm, idx);
  int id;
  if (!p) return -1;
  use(vm);
  id = idof(vm, p);
  return id > 0 ? id : -1;
}

static void py_pushnull (void *v) { py_newnone(slot((PyVM *)v)); }
static void py_pushboolean (void *v, int value) { py_newbool(slot((PyVM *)v), value != 0); }
static void py_pushinteger (void *v, int value) { py_newint(slot((PyVM *)v), value); }
static void py_pushnumber (void *v, double value) { py_newfloat(slot((PyVM *)v), value); }
static void py_pushstring (void *v, const char *value) { use((PyVM *)v); pushtext((PyVM *)v, value); }

static void py_pushvalue (void *v, int idx) {
  PyVM *vm = (PyVM *)v;
  py_TValue *p = at(vm, idx), value = p ? *p : *py_None();
  *slot(vm) = value;
}

/* el nombre de la clase, sin el paquete */
static void typename (PyVM *vm, int id, char *out, size_t size) {
  Call c = begin(vm);
  const char *text = "Clase", *dot;
  if (fluxvm_dispatch(vm, FVM_KTOSTRING, id) == 1 && py_isstr(&vm->stack[vm->top - 1])) text = py_tostr(&vm->stack[vm->top - 1]);
  dot = strrchr(text, '.');
  snprintf(out, size, "%s", dot ? dot + 1 : text);
  use(vm);
  end(vm, c);
}

static void py_pushobject (void *v, int id, int kind) {
  PyVM *vm = (PyVM *)v;
  py_TValue obj;
  Host *h;
  use(vm);
  if (kind == FVM_OCLASS) {
    char name[128];
    py_Type type;
    typename(vm, id, name, sizeof(name));
    type = py_newtype(name, vm->t_object, NULL, NULL);
    if (type >= vm->sizeclasses) {
      int i, size = type * 2 + 64;
      vm->classes = (int *)realloc(vm->classes, sizeof(int) * (size_t)size);
      for (i = vm->sizeclasses; i < size; i++) vm->classes[i] = 0;
      vm->sizeclasses = size;
    }
    vm->classes[type] = id;
    obj = *py_tpobject(type);
    remember(vm, id, &obj);
    push(vm, &obj);
    return;
  }
  else {
    py_Type type = kind == FVM_OFUNCTION ? vm->t_function : kind == FVM_OLIST ? vm->t_list : kind == FVM_OMAP ? vm->t_map : vm->t_object;
    h = (Host *)py_newobject(&obj, type, type == vm->t_object ? -1 : 0, sizeof(Host));
    memset(h, 0, sizeof(Host));
  }
  h->id = id;
  remember(vm, id, &obj);
  push(vm, &obj);
}

static int py_pushcached (void *v, int id) {
  PyVM *vm = (PyVM *)v;
  if (id <= 0 || id >= vm->sizecache || py_isnil(&vm->cache[id])) return 0;
  push(vm, &vm->cache[id]);
  return 1;
}

/* solo las del script: las del juego las sabe Haxe */
static int py_getvariable (void *v, const char *name) {
  PyVM *vm = (PyVM *)v;
  py_Ref found;
  use(vm);
  found = py_getdict(vm->module, py_name(name));
  if (!found) return FVM_NONE;
  push(vm, found);
  return py_valuetype(vm, -1);
}

static void py_setvariable (void *v, const char *name) {
  PyVM *vm = (PyVM *)v;
  py_TValue value = pop(vm);
  use(vm);
  py_setdict(vm->module, py_name(name), &value);
}

/* ------------------------------------------------------------------
** Lo que guarda Haxe
** ------------------------------------------------------------------ */

static unsigned hashof (PyObject *key) { return (unsigned)(((uintptr_t)key >> 4) * 2654435761u); }

static int knownref (PyVM *vm, PyObject *key) {
  unsigned i;
  if (vm->sizeknown == 0) return 0;
  for (i = hashof(key) & (unsigned)(vm->sizeknown - 1); vm->known[i].key; i = (i + 1) & (unsigned)(vm->sizeknown - 1))
    if (vm->known[i].key == key) return vm->known[i].ref;
  return 0;
}

static void addknown (PyVM *vm, PyObject *key, int ref) {
  unsigned i;
  if ((vm->nknown + 1) * 2 > vm->sizeknown) {
    int k, old = vm->sizeknown;
    void *before = vm->known;
    struct { PyObject *key; int ref; } *items = before;
    vm->sizeknown = old ? old * 2 : 64;
    vm->known = calloc((size_t)vm->sizeknown, sizeof(*vm->known));
    vm->nknown = 0;
    for (k = 0; k < old; k++)
      if (items[k].key) addknown(vm, items[k].key, items[k].ref);
    free(before);
  }
  for (i = hashof(key) & (unsigned)(vm->sizeknown - 1); vm->known[i].key; i = (i + 1) & (unsigned)(vm->sizeknown - 1)) {}
  vm->known[i].key = key;
  vm->known[i].ref = ref;
  vm->nknown++;
}

static void removeknown (PyVM *vm, PyObject *key) {
  unsigned mask = (unsigned)(vm->sizeknown - 1), i, k;
  if (vm->sizeknown == 0) return;
  for (i = hashof(key) & mask; vm->known[i].key != key; i = (i + 1) & mask)
    if (!vm->known[i].key) return;
  for (k = (i + 1) & mask; vm->known[k].key; k = (k + 1) & mask) { /* corre los que siguen */
    unsigned home = hashof(vm->known[k].key) & mask;
    if (((k - home) & mask) >= ((k - i) & mask)) {
      vm->known[i] = vm->known[k];
      i = k;
    }
  }
  vm->known[i].key = NULL;
  vm->nknown--;
}

/* el mismo numero para la misma funcion u objeto */
static int py_ref (void *v, int idx) {
  PyVM *vm = (PyVM *)v;
  py_TValue *p = at(vm, idx);
  int id;
  if (!p) return 0;
  if (p->is_ptr) {
    id = knownref(vm, p->_obj);
    if (id > 0) return id;
  }
  if (vm->freeref > 0) {
    id = vm->freeref;
    vm->freeref = (int)py_toint(&vm->refs[id]);
  }
  else {
    if (vm->nrefs >= vm->sizerefs) {
      vm->sizerefs = vm->sizerefs * 2 + 32;
      vm->refs = (py_TValue *)realloc(vm->refs, sizeof(py_TValue) * (size_t)vm->sizerefs);
    }
    id = vm->nrefs++;
  }
  vm->refs[id] = *p;
  if (p->is_ptr) addknown(vm, p->_obj, id);
  return id;
}

static void py_getref (void *v, int ref) {
  PyVM *vm = (PyVM *)v;
  push(vm, ref > 0 && ref < vm->nrefs ? &vm->refs[ref] : py_None());
}

static void py_unref (void *v, int ref) {
  PyVM *vm = (PyVM *)v;
  if (ref <= 0 || ref >= vm->nrefs || !vm->refs[ref].is_ptr) return;
  removeknown(vm, vm->refs[ref]._obj);
  py_newint(&vm->refs[ref], vm->freeref);
  vm->freeref = ref;
}

/* ------------------------------------------------------------------
** Listas y diccionarios
** ------------------------------------------------------------------ */

static void py_makelist (void *v) {
  py_TValue value;
  use((PyVM *)v);
  py_newlist(&value);
  push((PyVM *)v, &value);
}

static void py_makemap (void *v) {
  py_TValue value;
  use((PyVM *)v);
  py_newdict(&value);
  push((PyVM *)v, &value);
}

static int py_length (void *v, int idx) {
  py_TValue *p = at((PyVM *)v, idx);
  if (!p) return 0;
  if (p->type == tp_list) return py_list_len(p);
  if (p->type == tp_tuple) return py_tuple_len(p);
  return p->type == tp_dict ? py_dict_len(p) : 0;
}

static void py_geti (void *v, int idx, int i) {
  PyVM *vm = (PyVM *)v;
  py_TValue *p = at(vm, idx);
  if (i >= 0 && i < py_length(v, idx) && p->type != tp_dict) push(vm, p->type == tp_list ? py_list_getitem(p, i) : py_tuple_getitem(p, i));
  else push(vm, py_None());
}

static void py_append (void *v, int idx) {
  PyVM *vm = (PyVM *)v;
  py_TValue *p = at(vm, idx), list = p ? *p : *py_None(), value = pop(vm);
  use(vm);
  if (list.type == tp_list) py_list_append(&list, &value);
}

static int py_getkey (void *v, int idx, const char *key) {
  PyVM *vm = (PyVM *)v;
  py_TValue *p = at(vm, idx);
  int n;
  if (!p) return FVM_NONE;
  use(vm);
  if (p->type == tp_dict) {
    char *rest;
    long number = strtol(key, &rest, 10);
    n = py_dict_getitem_by_str(p, key);
    if (n == 0 && *key && !*rest) n = py_dict_getitem_by_int(p, number); /* {1: 'a'} */
  }
  else n = py_getattr(p, py_name(key)) ? 1 : -1;
  if (n < 0) py_clearexc(NULL);
  if (n <= 0) return FVM_NONE;
  push(vm, py_retval());
  return py_valuetype(vm, -1);
}

static void py_setkey (void *v, int idx, const char *key) {
  PyVM *vm = (PyVM *)v;
  py_TValue *p = at(vm, idx), object = p ? *p : *py_None(), value = pop(vm);
  bool ok;
  use(vm);
  ok = object.type == tp_dict ? py_dict_setitem_by_str(&object, key, &value) : py_setattr(&object, py_name(key), &value);
  if (!ok) py_clearexc(NULL);
}

static bool addkey (py_Ref key, py_Ref val, void *ctx) {
  (void)val;
  if (!py_str(key)) {
    py_clearexc(NULL);
    return true;
  }
  py_list_append((py_Ref)ctx, py_retval());
  return true;
}

static void py_keys (void *v, int idx) {
  PyVM *vm = (PyVM *)v;
  py_TValue *p = at(vm, idx), map = p ? *p : *py_None(), list;
  use(vm);
  py_newlist(&list);
  push(vm, &list);
  if (map.type == tp_dict) py_dict_apply(&map, addkey, &list);
}

static void py_collect (void *v) {
  use((PyVM *)v);
  py_gc_collect();
}

static int py_memorykb (void *v) {
  ManagedHeap *heap = &((PyVM *)v)->machine->heap;
  return (int)((sizeof(VM) + heap->large_total_size + MultiPool__total_allocated_bytes(&heap->small_objects)) / 1024);
}

/* ------------------------------------------------------------------
** Abrir y cerrar
** ------------------------------------------------------------------ */

static void py_close (void *v) {
  PyVM *vm = (PyVM *)v;
  vm->closing = 1;
  use(vm);
  py_closevm(vm->index);
  used[vm->index] = 0;
  free(vm->stack);
  free(vm->refs);
  free(vm->known);
  free(vm->cache);
  free(vm->pinned);
  free(vm->classes);
  free(vm);
}

static const fluxvm_Api py_api = {
  py_close, py_run, py_docall, py_callmethod, py_jobs, py_gettop, py_settop, py_valuetype, py_toboolean, py_tonumber, py_totext,
  py_objectid, py_pushnull, py_pushboolean, py_pushinteger, py_pushnumber, py_pushstring, py_pushvalue, py_pushobject,
  py_pushcached, py_getvariable, py_setvariable, py_ref, py_getref, py_unref, py_makelist, py_makemap, py_length, py_geti, py_append,
  py_getkey, py_setkey, py_keys, py_collect, py_memorykb
};

const char *fluxvm_py_version (void) { return PK_VERSION; }

static void bindhost (py_Type type) {
  py_bindmagic(type, py_name("__str__"), host_str);
  py_bindmagic(type, py_name("__repr__"), host_str);
  py_bindmagic(type, py_name("__eq__"), host_eq);
  py_bindmagic(type, py_name("__ne__"), host_ne);
  py_bindmagic(type, py_name("__hash__"), host_hash);
  py_bindmagic(type, py_name("__iter__"), host_iter);
  py_bindmagic(type, py_name("__getitem__"), host_getitem);
  py_bindmagic(type, py_name("__setitem__"), host_setitem);
  py_bindmagic(type, py_name("__delitem__"), host_delitem);
  py_bindmagic(type, py_name("__contains__"), host_contains);
}

void *fluxvm_py_new (int scriptid) {
  static int ready = 0;
  PyVM *vm;
  py_Callbacks *callbacks;
  py_GlobalRef builtins;
  py_Ref found;
  int index = 1;
  while (index < PK_MAX_VMS && used[index]) index++;
  if (index >= PK_MAX_VMS) return NULL;
  vm = (PyVM *)calloc(1, sizeof(PyVM));
  if (!vm) return NULL;
  if (!ready) {
    ready = 1;
    py_initialize();
  }
  used[index] = 1;
  vm->b.api = &py_api;
  vm->b.scriptid = scriptid;
  vm->index = index;
  vm->nrefs = 1;	/* el 0 no se usa */
  vm->sizerefs = 32;
  vm->refs = (py_TValue *)calloc(32, sizeof(py_TValue));
  py_switchvm(index);
  vm->machine = pk_current_vm;
  py_setvmctx(vm);
  py_newnil(&vm->start);
  py_newobject(&vm->methods, tp_object, -1, 0);
  py_newobject(&vm->supers, tp_object, -1, 0);
  vm->module = py_getmodule("__main__");

  callbacks = py_callbacks();
  callbacks->importfile = on_import;
  callbacks->print = on_print;
  callbacks->flush = on_flush;
  callbacks->getchr = on_getchr;
  callbacks->gc_mark = on_gc_mark;
  callbacks->getglobal = on_getglobal;
  callbacks->setglobal = on_setglobal;
  callbacks->importvalue = on_importvalue;
  callbacks->interrupt = on_interrupt;

  vm->t_object = py_newtype("HaxeObject", tp_object, NULL, host_dtor);
  py_tphookattributes(vm->t_object, host_getattr, host_setattr, NULL, host_getunbound);
  bindhost(vm->t_object);
  py_bind(py_tpobject(vm->t_object), "__new__(cls, *args, **kwargs)", host_new);
  py_bind(py_tpobject(vm->t_object), "__init__(self, *args, **kwargs)", host_init);
  vm->t_list = py_newtype("HaxeArray", vm->t_object, NULL, NULL);
  py_bindmagic(vm->t_list, py_name("__len__"), host_len);
  vm->t_map = py_newtype("HaxeMap", vm->t_object, NULL, NULL);
  py_bindmagic(vm->t_map, py_name("__len__"), host_len);
  vm->t_function = py_newtype("HaxeFunction", vm->t_object, NULL, NULL);
  py_bind(py_tpobject(vm->t_function), "__call__(self, *args, **kwargs)", function_call);
  py_tphookattributes(tp_type, type_getattr, type_setattr, NULL, NULL);
  py_bindmagic(tp_type, py_name("__str__"), type_str);

  builtins = vm->machine->builtins;
  py_bindfunc(builtins, "isinstance", f_isinstance);
  py_bindfunc(builtins, "__flux_listen", f_listen);
  py_bindfunc(builtins, "__flux_report", f_report);
  py_bindfunc(builtins, "__flux_call", f_call);
  py_bindfunc(builtins, "__flux_items", f_items);
  py_setdict(builtins, py_name("__flux_list"), py_tpobject(vm->t_list));
  py_setdict(builtins, py_name("__flux_map"), py_tpobject(vm->t_map));
  py_setdict(builtins, py_name("__flux_generator"), py_tpobject(tp_generator));
  if (!py_exec(prelude, "<fluxvm>", EXEC_MODE, builtins)) {
    char *text = py_formatexc();
    fprintf(stderr, "fluxvm_py: %s\n", text ? text : "error");
    if (text) py_free(text);
    py_clearexc(NULL);
  }
  found = py_getdict(builtins, py_name("start"));
  if (found) vm->start = *found;
  found = py_getdict(builtins, py_name("__event"));
  if (found) py_setdict(vm->module, py_name("__event"), found);
  return vm;
}

#endif /* FLUXVM_OLD_COMPILER */
