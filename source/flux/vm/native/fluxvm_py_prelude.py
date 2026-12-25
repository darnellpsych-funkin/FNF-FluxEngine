# Lo que tienen todos los scripts de Python además de lo del juego (ver fluxvm_py.c).
import traceback


class _Flux:
    pass


_flux = _Flux()
_flux.clock = 0.0
_flux.timers = []
_flux.waiting = []  # [eventos, cuántos faltan, corrutina]
_flux.listeners = {}
_flux.listen = __flux_listen
_flux.report = __flux_report
_flux.call = __flux_call
_flux.items = __flux_items
_flux.generator = __flux_generator


def _report():
    text = traceback.format_exc().rstrip()
    _flux.report(text.split('\n')[-1], text)


# ---------- listas y Map del juego ----------

def _list_append(self, value):
    _flux.call(self, 'push', value)


def _list_extend(self, values):
    for value in values:
        _flux.call(self, 'push', value)


def _list_pop(self, index=-1):
    if len(self) == 0:
        raise IndexError('pop from empty list')
    value = self[index]
    del self[index]
    return value


def _list_insert(self, index, value):
    _flux.call(self, 'insert', index, value)


def _list_remove(self, value):
    if not _flux.call(self, 'remove', value):
        raise ValueError('list.remove(x): x not in list')


def _list_index(self, value):
    index = _flux.call(self, 'indexOf', value)
    if index < 0:
        raise ValueError('value is not in list')
    return index


def _list_count(self, value):
    return len([x for x in self if x == value])


def _list_reverse(self):
    _flux.call(self, 'reverse')


def _list_sort(self, compare=None, key=None, reverse=False):
    if compare is not None:  # como en Haxe: lista.sort(lambda a, b: a - b)
        _flux.call(self, 'sort', compare)
        return
    values = sorted(_flux.items(self), key=key, reverse=reverse)
    for i in range(len(values)):
        self[i] = values[i]


def _list_clear(self):
    _flux.call(self, 'resize', 0)


def _list_copy(self):
    return _flux.items(self)


for _name in ['append', 'extend', 'pop', 'insert', 'remove', 'index', 'count', 'reverse', 'sort', 'clear', 'copy']:
    setattr(__flux_list, _name, globals()['_list_' + _name])


def _map_get(self, key, default=None):
    return self[key] if key in self else default


def _map_items(self):
    return [(pair[0], pair[1]) for pair in _flux.items(self)]


def _map_keys(self):
    return [pair[0] for pair in _flux.items(self)]


def _map_values(self):
    return [pair[1] for pair in _flux.items(self)]


def _map_pop(self, key, default=None):
    value = _map_get(self, key, default)
    _flux.call(self, 'remove', key)
    return value


def _map_update(self, other):
    for key in other:
        self[key] = other[key]


for _name in ['get', 'items', 'keys', 'values', 'pop', 'update']:
    setattr(__flux_map, _name, globals()['_map_' + _name])


# ---------- tiempo: avanza con el juego (se detiene en la pausa) ----------

class _Timer:
    def __init__(self, seconds, fn, args, repeat):
        self.at = _flux.clock + max(0, seconds)
        self.every = max(0.001, seconds) if repeat else 0
        self.fn = fn
        self.args = args
        self.active = True

    def cancel(self):
        self.active = False


def after(seconds, fn, *args):
    """after(0.5, funcion): la llama una vez."""
    timer = _Timer(seconds, fn, args, False)
    _flux.timers.append(timer)
    return timer


def every(seconds, fn, *args):
    """every(1, funcion): la llama siempre; every(...).cancel() la detiene."""
    timer = _Timer(seconds, fn, args, True)
    _flux.timers.append(timer)
    return timer


# ---------- funciones con yield: esperan sin detener el juego ----------

class _Wait:
    def __init__(self, events, count):
        self.events = events
        self.count = count


def _names(name):
    # 'beatHit' también es 'onBeatHit'
    first = name[:1]
    if first != first.lower() or first == first.upper() or (name[:2] == 'on' and name[2:3] != name[2:3].lower()):
        return [name]
    return [name, 'on' + first.upper() + name[1:]]


def wait(seconds, *args):
    """yield wait(1.5), o wait(1.5, funcion)"""
    if args:
        return after(seconds, *args)
    return _Wait(None, seconds)


def waitBeat(count=1):
    return _Wait(['onBeatHit'], max(1, count))


def waitStep(count=1):
    return _Wait(['onStepHit'], max(1, count))


def waitFor(event):
    return _Wait(_names(event), 1)


def _step(routines):
    # routines: la que corre es la última; las otras esperan que termine
    while routines:
        try:
            what = next(routines[-1])
        except StopIteration:
            routines.pop()
            continue
        except Exception:
            _report()
            return
        if type(what) is _flux.generator:
            routines.append(what)
            continue
        if isinstance(what, _Wait):
            if what.events is not None:
                for event in what.events:
                    _flux.listen(event)
                _flux.waiting.append([what.events, what.count, routines])
                return
            what = what.count
        after(what if type(what) in (int, float) else 0, _step, routines)
        return


def start(routine):
    """start(intro()): corre una función que tiene yield."""
    _step([routine])


# ---------- on('beatHit'): varias funciones para el mismo evento ----------

def on(name, fn=None):
    def add(fn):
        for key in _names(name):
            if key not in _flux.listeners:
                _flux.listeners[key] = []
                _flux.listen(key)
            _flux.listeners[key].append(fn)
        return fn
    return add if fn is None else add(fn)


def off(name, fn=None):
    for key in _names(name):
        if key in _flux.listeners:
            _flux.listeners[key] = [] if fn is None else [f for f in _flux.listeners[key] if f is not fn]


# ---------- lo que llama Haxe ----------

def __event(name, first=None):
    if name == 'onUpdate':
        _flux.clock += first or 0
        if _flux.timers:
            now = _flux.clock
            due = [timer for timer in _flux.timers if timer.at <= now]
            if due:
                for timer in due:
                    if not timer.active:
                        continue
                    if timer.every > 0:
                        timer.at = max(timer.at + timer.every, now - timer.every)
                    else:
                        timer.active = False
                    try:
                        result = timer.fn(*timer.args)
                        if type(result) is _flux.generator:
                            start(result)
                    except Exception:
                        _report()
                _flux.timers = [timer for timer in _flux.timers if timer.active]
    if _flux.waiting:
        ready = []
        for item in _flux.waiting:
            if name in item[0]:
                item[1] -= 1
                if item[1] <= 0:
                    ready.append(item)
        if ready:
            _flux.waiting = [item for item in _flux.waiting if item[1] > 0]
            for item in ready:
                _step(item[2])
    fns = _flux.listeners.get(name)
    return list(fns) if fns else None


def exit(code=0):
    close()  # el del script, y no el del juego


quit = exit


def _sleep(seconds):
    raise RuntimeError('time.sleep detendría todo el juego: en una función usa  yield ' + str(seconds))


import time
time.sleep = _sleep
del time
