// Lo que tienen todos los scripts de JavaScript además de lo del juego (ver fluxvm_js.c).
(function () {
	'use strict';
	const print = __print, load = __module, run = __eval, call = __call, keysOf = __keys, textOf = __text, itemsOf = __items, isInstance = __instance, listen = __listen;
	for (const name of ['__print', '__listen', '__module', '__eval', '__call', '__keys', '__text', '__items', '__instance']) delete globalThis[name];
	const define = (target, name, value) => Object.defineProperty(target, name, { value, writable: true, configurable: true, enumerable: false });

	// ---------- los objetos del juego ----------

	const objects = {};
	define(objects, 'toString', function () { return textOf(this); });
	define(objects, 'toJSON', function () { // un objeto sin clase (los datos de un .json) sale con sus campos
		const text = textOf(this);
		return text[0] === '{' ? Object.fromEntries(keysOf(this).map(key => [key, this[key]])) : text;
	});
	define(objects, 'hasOwnProperty', function (name) { return name in this; });
	// for (const nota of notes) -> los de un grupo, un Map...
	define(objects, Symbol.iterator, function () { return itemsOf(this)[Symbol.iterator](); });

	// sprite instanceof FlxSprite
	const classes = Object.create(Function.prototype);
	define(classes, Symbol.hasInstance, function (value) {
		const known = isInstance(this, value); // null: this es una clase del script que hereda de una del juego
		return known === null ? Function.prototype[Symbol.hasInstance].call(this, value) : known;
	});
	define(classes, 'toString', function () { return textOf(this) || Function.prototype.toString.call(this); });

	const lists = Object.create(Array.prototype);
	for (const name of ['push', 'pop', 'shift', 'unshift', 'splice', 'sort', 'reverse', 'remove', 'contains', 'insert', 'copy', 'resize'])
		if (!(name in Array.prototype) || /^(push|pop|shift|unshift|reverse)$/.test(name))
			define(lists, name, function (...args) {
				if (name !== 'push' || args.length < 2) return call(this, name, ...args);
				for (const value of args) call(this, 'push', value);
				return this.length;
			});
	define(lists, 'splice', function (start, count, ...items) {
		const removed = call(this, 'splice', start, count === undefined ? this.length : count);
		items.forEach((item, i) => call(this, 'insert', start + i, item));
		return [...removed];
	});
	define(lists, 'sort', function (compare) {
		call(this, 'sort', compare || ((a, b) => (String(a) < String(b) ? -1 : String(a) > String(b) ? 1 : 0)));
		return this;
	});
	define(lists, 'toJSON', function () { return [...this]; });
	define(lists, 'toString', function () { return '[' + [...this].join(', ') + ']'; });

	// ---------- textos ----------

	const show = (value, level = 0, seen = []) => {
		switch (typeof value) {
			case 'string': return level > 0 ? JSON.stringify(value) : value;
			case 'function': return value.name ? `[función ${value.name}]` : '[función]';
			case 'symbol': return value.toString();
			case 'bigint': return value + 'n';
			case 'object': break;
			default: return String(value);
		}
		if (value === null) return 'null';
		const game = textOf(value);
		if (game !== null) return game;
		if (value instanceof Error) return value.stack ? `${value}\n${value.stack}`.trimEnd() : String(value);
		if (seen.includes(value)) return '[circular]';
		if (level > 4) return Array.isArray(value) ? '[...]' : '{...}';
		const inside = [...seen, value];
		if (Array.isArray(value)) return '[' + value.map(v => show(v, level + 1, inside)).join(', ') + ']';
		if (value instanceof Map) return 'Map {' + [...value].map(([k, v]) => show(k, level + 1, inside) + ' => ' + show(v, level + 1, inside)).join(', ') + '}';
		if (value instanceof Set) return 'Set {' + [...value].map(v => show(v, level + 1, inside)).join(', ') + '}';
		if (value instanceof Date || value instanceof RegExp) return String(value);
		if (value instanceof Promise) return 'Promise';
		const type = value.constructor && value.constructor !== Object ? value.constructor.name + ' ' : '';
		return type + '{' + Object.keys(value).map(k => k + ': ' + show(value[k], level + 1, inside)).join(', ') + '}';
	};
	const format = args => {
		if (typeof args[0] === 'string' && args.length > 1 && /%[sdifoO]/.test(args[0])) {
			const rest = args.slice(1);
			const text = args[0].replace(/%([sdifoO%])/g, (all, kind) => {
				if (kind === '%') return '%';
				if (rest.length === 0) return all;
				const value = rest.shift();
				return kind === 'd' || kind === 'i' ? String(Math.trunc(value)) : kind === 'f' ? String(Number(value)) : show(value);
			});
			return [text, ...rest.map(v => show(v))].join(' ');
		}
		return args.map(v => show(v)).join(' ');
	};

	let indent = '';
	const log = kind => (...args) => print(kind, indent + format(args));
	const counts = new Map(), times = new Map();
	define(globalThis, 'console', {
		log: log(0), info: log(0), debug: log(0), warn: log(1), error: log(2), trace: log(0), dir: log(0),
		assert(ok, ...args) { if (!ok) print(2, args.length ? format(args) : 'assert'); },
		group(...args) { if (args.length) print(0, indent + format(args)); indent += '  '; },
		groupEnd() { indent = indent.slice(2); },
		count(name = 'default') { counts.set(name, (counts.get(name) || 0) + 1); print(0, `${name}: ${counts.get(name)}`); },
		time(name = 'default') { times.set(name, Date.now()); },
		timeEnd(name = 'default') { if (times.has(name)) print(0, `${name}: ${Date.now() - times.get(name)} ms`); times.delete(name); },
		table(value) { print(0, format([value])); },
		clear() {},
	});
	define(globalThis, 'print', log(0));
	define(globalThis, 'alert', log(0));

	// un error en algo que no llamó el juego directo (un timer): se avisa y lo demás sigue
	const report = error => print(3, String(error), error instanceof Error && error.stack ? error.stack : '');

	// ---------- tiempo: avanza con el juego (se detiene en la pausa) ----------

	let clock = 0, lastId = 0;
	const timers = new Map();
	const start = (fn, seconds, repeat, args) => {
		const id = ++lastId;
		timers.set(id, { fn, at: clock + Math.max(0, seconds || 0), every: repeat ? Math.max(0.001, seconds || 0) : 0, args });
		return id;
	};
	define(globalThis, 'setTimeout', (fn, ms, ...args) => start(typeof fn === 'function' ? fn : () => run(String(fn), 'setTimeout'), ms / 1000, false, args));
	define(globalThis, 'setInterval', (fn, ms, ...args) => start(typeof fn === 'function' ? fn : () => run(String(fn), 'setInterval'), ms / 1000, true, args));
	for (const name of ['clearTimeout', 'clearInterval']) define(globalThis, name, id => { timers.delete(id); });
	define(globalThis, 'queueMicrotask', fn => { Promise.resolve().then(fn); });
	// await wait(1.5), o wait(1.5, función)
	define(globalThis, 'wait', (seconds, fn, ...args) => (typeof fn === 'function' ? start(fn, seconds, false, args) : new Promise(done => start(done, seconds, false, []))));

	// await waitBeat(4), await waitStep(2), await waitFor('onSongStart')
	const waiting = [];
	const waitCount = (...events) => (count = 1) => new Promise(done => {
		events.forEach(event => listen(event));
		waiting.push({ events, left: Math.max(1, count), done });
	});
	define(globalThis, 'waitBeat', waitCount('onBeatHit'));
	define(globalThis, 'waitStep', waitCount('onStepHit'));
	define(globalThis, 'waitFor', name => waitCount(name, eventName(name))(1));

	// ---------- on('beatHit', función): varias funciones para el mismo evento ----------

	const listeners = new Map();
	const eventName = name => (/^on[A-Z]/.test(name) || !/^[a-z]/.test(name) ? name : 'on' + name[0].toUpperCase() + name.slice(1));
	define(globalThis, 'on', (name, fn) => {
		for (const key of new Set([name, eventName(name)])) {
			if (!listeners.has(key)) {
				listeners.set(key, []);
				listen(key);
			}
			listeners.get(key).push(fn);
		}
		return fn;
	});
	define(globalThis, 'off', (name, fn) => {
		for (const key of new Set([name, eventName(name)]))
			if (listeners.has(key)) listeners.set(key, fn ? listeners.get(key).filter(f => f !== fn) : []);
	});

	// ---------- require('archivo') y module.exports ----------

	const modules = new Map();
	const requireFrom = from => name => {
		const found = load(String(name), from);
		if (!found) throw new Error(`no existe el archivo "${name}"`);
		const [path, source] = found;
		if (modules.has(path)) return modules.get(path).exports;
		const module = { exports: {}, id: path, filename: path, loaded: false };
		modules.set(path, module);
		try {
			if (/\.json$/i.test(path)) module.exports = JSON.parse(source);
			else run(`(function (module, exports, require, __filename) {${source}\n})`, path).call(module.exports, module, module.exports, requireFrom(path), path);
		} catch (error) {
			modules.delete(path);
			throw error;
		}
		module.loaded = true;
		return module.exports;
	};
	define(globalThis, 'require', name => requireFrom('')(name));

	// ---------- lo que llama Haxe ----------

	const evaluate = (0, eval);
	const absent = new Set(); // los nombres que no son let, const ni class: el juego los pregunta en cada cuadro
	define(globalThis, '__lexical', name => {
		if (name === undefined) { // el script corrió algo: puede haber nuevos
			absent.clear();
			return;
		}
		if (absent.has(name)) return;
		try {
			return evaluate(name);
		} catch (error) {
			absent.add(name);
		}
	});
	// lo primero en cada evento del juego; devuelve las funciones de on('evento', ...)
	define(globalThis, '__event', (name, first) => {
		if (name === 'onUpdate') {
			clock += first || 0;
			for (const [id, timer] of [...timers]) {
				if (timer.at > clock || !timers.has(id)) continue;
				if (timer.every > 0) timer.at = Math.max(timer.at + timer.every, clock - timer.every);
				else timers.delete(id);
				try {
					timer.fn(...timer.args);
				} catch (error) {
					report(error);
				}
			}
		}
		for (let i = 0; i < waiting.length; i++) {
			const item = waiting[i];
			if (!item.events.includes(name) || --item.left > 0) continue;
			waiting.splice(i--, 1);
			item.done(first);
		}
		const list = listeners.get(name);
		return list && list.length > 0 ? [...list] : undefined;
	});

	return [new Map(), lists, objects, classes];
})()
