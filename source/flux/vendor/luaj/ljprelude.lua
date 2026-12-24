-- ljprelude.lua
-- La parte de la biblioteca de LuaJ que está escrita en Lua. Va adentro del
-- programa (en ljprelude.h, que se genera con herramientas/incrustar.lua) y
-- se carga al abrir la biblioteca, antes que los scripts.

-- 'lib' es la tabla con las funciones internas: las que llama el código que
-- genera el compilador, en las posiciones LUAJ_B... de luaj.h
local lib = ...

local type, next, pairs, ipairs = type, next, pairs, ipairs
local pcall, error, select, tostring, tonumber = pcall, error, select, tostring, tonumber
local rawget, rawset, setmetatable, getmetatable = rawget, rawset, setmetatable, getmetatable
local pack, unpack, remove, sort = table.pack, table.unpack, table.remove, table.sort
local floor, tointeger, huge = math.floor, math.tointeger, math.huge
local debug = debug  -- puede no estar


-- Tabla con lo que usa el programa que tiene la VM (el engine) y datos para
-- los scripts
LuaJ = {
	version = lib.version,
	-- idioma de los mensajes de error: "es" o "en"
	language = "es",
	-- dialecto([nuevo]) y dialecto de un archivo por su extensión
	dialect = lib.dialect,
	dialectof = lib.dialectof,
}


--------------------------------------------------------------------------------
-- try ... catch ... finally
--------------------------------------------------------------------------------

-- Cada bloque es una función. Si adentro hay un return, un break o un
-- continue, la función devuelve qué hay que hacer (1, 2 o 4) y los valores
-- del return.
lib[3] = function(body, catch, finally, ...)
	local r = pack(pcall(body, ...))
	if not r[1] then
		if catch then
			local e = r[2]
			if type(e) == "string" then e = LuaJ.translate(e) end
			r = pack(pcall(catch, e, ...))
		elseif not finally then
			return  -- un try sin catch ignora el error
		end
	end
	if finally then
		local f = pack(true, finally(...))
		if f[2] then return f[2], f end
	end
	if not r[1] then error(r[2], 0) end
	return r[2], r
end

-- valores de un return que estaba en un try
lib[4] = function(r)
	return unpack(r, 3, r.n)
end


--------------------------------------------------------------------------------
-- class
--------------------------------------------------------------------------------

-- métodos especiales que se pueden definir en una clase
local events = {
	"__add", "__sub", "__mul", "__div", "__mod", "__pow", "__unm", "__idiv",
	"__band", "__bor", "__bxor", "__shl", "__shr", "__bnot", "__concat",
	"__len", "__eq", "__lt", "__le", "__call", "__tostring", "__close",
	"__gc", "__iter", "__pairs",
}

-- 'super' de las clases que no se extienden de otra
local base = {__new = function() end}

-- Junta los 'get' (o 'set') de una clase y de las clases de arriba
local function properties(cls, what)
	local all
	while cls do
		local own = rawget(cls, what)
		if own then
			all = all or {}
			for name, f in next, own do
				if all[name] == nil then all[name] = f end
			end
		end
		cls = rawget(cls, "__super")
	end
	return all
end

-- Arma la metatabla de los objetos de una clase, al crear el primero
local function seal(cls)
	local mt = {__name = cls.__name, __class = cls}
	for _, name in ipairs(events) do
		mt[name] = cls[name]
	end
	local get, set = properties(cls, "__get"), properties(cls, "__set")
	local index, newindex = cls.__index, cls.__newindex  -- de la clase
	if get or index then
		mt.__index = function(obj, key)
			local g = get and get[key]
			if g then return g(obj) end
			local v = cls[key]
			if v == nil and index then return index(obj, key) end
			return v
		end
	else
		mt.__index = cls
	end
	if get or set or newindex then
		mt.__newindex = function(obj, key, value)
			local s = set and set[key]
			if s then
				s(obj, value)
			elseif get and get[key] then
				error("property '" .. tostring(key) .. "' is read-only", 2)
			elseif newindex then
				newindex(obj, key, value)
			else
				rawset(obj, key, value)
			end
		end
	end
	rawset(cls, "__meta", mt)
	return mt
end

local function initfields(cls, obj)
	local super = rawget(cls, "__super")
	if super then initfields(super, obj) end
	local list = rawget(cls, "__fields")
	if list then
		for i = 1, #list do
			local f = list[i]
			local value = f[2]
			if f[3] then value = value(obj) end  -- se calcula para cada objeto
			obj[f[1]] = value
		end
	end
end

local function create(cls, ...)
	local obj = setmetatable({}, rawget(cls, "__meta") or seal(cls))
	initfields(cls, obj)
	cls.__new(obj, ...)
	return obj
end

-- class NOMBRE [extends PADRE]: devuelve la clase y su 'super'
lib[5] = function(name, parent)
	if parent == nil then
		error("class '" .. name .. "' extends a class that does not exist", 2)
	elseif parent and (type(parent) ~= "table" or rawget(parent, "__new") == nil) then
		if LuaJ.extend then parent = LuaJ.extend(parent, name) end
		if type(parent) ~= "table" or rawget(parent, "__new") == nil then
			error("class '" .. name .. "' cannot extend a value that is not a class", 2)
		end
	end
	local super = parent or base
	if parent and LuaJ.super then super = LuaJ.super(parent) end
	local cls = {__name = name, __super = parent or nil}
	-- el constructor, si la clase no tiene uno, es el de la clase de arriba
	cls.__new = function(...) return super.__new(...) end
	cls.new = function(first, ...)
		if first == cls then return create(cls, ...) end  -- Clase:new(...)
		return create(cls, first, ...)
	end
	setmetatable(cls, {
		__index = parent or nil,
		__call = create,
		__tostring = function() return "class " .. name end,
		__name = "class",
	})
	return cls, super
end

-- NOMBRE = valor
lib[6] = function(cls, name, value, isfunction)
	local list = rawget(cls, "__fields")
	if not list then
		list = {}
		rawset(cls, "__fields", list)
	end
	list[#list + 1] = {name, value, isfunction}
end

-- get NOMBRE() ... end, set NOMBRE(valor) ... end
lib[7] = function(cls, what, name, f)
	local list = rawget(cls, "__" .. what)
	if not list then
		list = {}
		rawset(cls, "__" .. what, list)
	end
	list[name] = f
end

-- objeto.metodo: el método unido a su objeto (la VM llama a esta función la
-- primera vez y después lo busca en la tabla, así siempre es el mismo)
local bound = setmetatable({}, {__mode = "k"})

lib[9] = function(obj, method)
	local list = bound[obj]
	if not list then
		list = {}
		bound[obj] = list
	end
	local f = function(...) return method(obj, ...) end
	list[method] = f
	return f
end

lib[10] = bound

-- is(objeto, Clase): el objeto es de esa clase o de una que la extiende?
function is(obj, cls)
	local mt = getmetatable(obj)
	local c = type(mt) == "table" and rawget(mt, "__class")
	while c do
		if c == cls then return true end
		c = rawget(c, "__super")
	end
	return false
end


--------------------------------------------------------------------------------
-- import
--------------------------------------------------------------------------------

-- El engine pone acá la función que busca las clases del juego
function LuaJ.import(name)
	error("class '" .. tostring(name) .. "' not found", 0)
end

function import(name)
	local c = LuaJ.import(name)
	if c == nil then
		error("class '" .. tostring(name) .. "' not found", 2)
	end
	return c
end

lib[8] = import


--------------------------------------------------------------------------------
-- Lo que tenían Lua 5.1 y LuaJIT y ya no está en Lua 5.5
--------------------------------------------------------------------------------

_G.unpack = unpack

if load then
	function loadstring(text, name) return load(text, name or text) end
end

function table.getn(t) return #t end

function table.maxn(t)
	local max = 0
	for k in next, t do
		if type(k) == "number" and k > max then max = k end
	end
	return max
end

function table.foreach(t, f)
	for k, v in next, t do
		local r = f(k, v)
		if r ~= nil then return r end
	end
end

function table.foreachi(t, f)
	for i = 1, #t do
		local r = f(i, t[i])
		if r ~= nil then return r end
	end
end

if string.gmatch then string.gfind = string.gmatch end

math.mod = math.fmod
math.pow = math.pow or function(a, b) return a ^ b end
math.log10 = math.log10 or function(x) return math.log(x, 10) end
math.ldexp = math.ldexp or function(m, e) return m * 2.0 ^ e end
math.cosh = math.cosh or function(x) return (math.exp(x) + math.exp(-x)) / 2 end
math.sinh = math.sinh or function(x) return (math.exp(x) - math.exp(-x)) / 2 end
math.tanh = math.tanh or function(x)
	local a, b = math.exp(x), math.exp(-x)
	if a == huge then return 1 elseif b == huge then return -1 end
	return (a - b) / (a + b)
end

if debug and debug.getupvalue and debug.upvaluejoin then
	local function envindex(f)
		for i = 1, 255 do
			local name = debug.getupvalue(f, i)
			if name == "_ENV" then return i end
			if name == nil then return nil end
		end
	end

	local function getfunction(f, level)
		if type(f) == "function" then return f end
		local info = debug.getinfo((f or 1) + level, "f")
		return info and info.func
	end

	function setfenv(f, env)
		local func = getfunction(f, 3)
		local i = func and envindex(func)
		if i then
			debug.upvaluejoin(func, i, function() return env end, 1)
		end
		return func
	end

	function getfenv(f)
		if f == 0 then return _G end
		local func = getfunction(f, 3)
		local i = func and envindex(func)
		if i then
			local _, env = debug.getupvalue(func, i)
			return env
		end
		return _G
	end
end

-- La biblioteca 'bit' de LuaJIT (números de 32 bits con signo)
do
	local function norm(x)
		local n = tonumber(x)
		if n == nil then
			error("bad argument to 'bit' (number expected, got " .. type(x) .. ")", 3)
		end
		return (tointeger(n) or floor(n + 0.5)) & 0xFFFFFFFF
	end

	local function signed(x)
		x = x & 0xFFFFFFFF
		return x >= 0x80000000 and x - 0x100000000 or x
	end

	local function fold(op)
		return function(a, ...)
			local r = norm(a)
			for i = 1, select("#", ...) do
				r = op(r, norm((select(i, ...))))
			end
			return signed(r)
		end
	end

	bit = {
		tobit = function(x) return signed(norm(x)) end,
		bnot = function(x) return signed(~norm(x)) end,
		band = fold(function(a, b) return a & b end),
		bor = fold(function(a, b) return a | b end),
		bxor = fold(function(a, b) return a ~ b end),
		lshift = function(x, n) return signed(norm(x) << (norm(n) & 31)) end,
		rshift = function(x, n) return signed(norm(x) >> (norm(n) & 31)) end,
		arshift = function(x, n) return signed(signed(norm(x)) // (1 << (norm(n) & 31))) end,
		rol = function(x, n)
			x, n = norm(x), norm(n) & 31
			return signed((x << n) | (x >> (32 - n)))
		end,
		ror = function(x, n)
			x, n = norm(x), norm(n) & 31
			return signed((x >> n) | (x << (32 - n)))
		end,
		bswap = function(x)
			x = norm(x)
			return signed((x >> 24) | ((x >> 8) & 0xFF00) | ((x << 8) & 0xFF0000) | (x << 24))
		end,
		tohex = function(x, n)
			n = n or 8
			local fmt = n < 0 and "%08X" or "%08x"
			return string.sub(string.format(fmt, norm(x)), -math.abs(n))
		end,
	}
end


--------------------------------------------------------------------------------
-- Funciones que se agregan a las bibliotecas (varias son las de Luau)
--------------------------------------------------------------------------------

function math.clamp(x, min, max)
	if x < min then return min elseif x > max then return max end
	return x
end

function math.lerp(a, b, t) return a + (b - a) * t end

function math.round(x)
	if x < 0 then return -floor(-x + 0.5) end
	return floor(x + 0.5)
end

function math.sign(x) return x > 0 and 1 or x < 0 and -1 or 0 end

-- pasa 'x' del rango (a1, b1) al rango (a2, b2)
function math.map(x, a1, b1, a2, b2)
	return a2 + (x - a1) * (b2 - a2) / (b1 - a1)
end

-- posición de un valor en una lista (nil si no está)
function table.find(t, value, first)
	for i = first or 1, #t do
		if t[i] == value then return i end
	end
	return nil
end

function table.contains(t, value)
	for _, v in next, t do
		if v == value then return true end
	end
	return false
end

function table.clear(t)
	for k in next, t do t[k] = nil end
end

function table.clone(t)
	local r = {}
	for k, v in next, t do r[k] = v end
	return setmetatable(r, getmetatable(t))
end

-- table.map({1, 2, 3}, x -> x * 2)
function table.map(t, f)
	local r = {}
	for i = 1, #t do r[i] = f(t[i], i) end
	return r
end

-- table.filter({1, 2, 3}, x -> x > 1)
function table.filter(t, f)
	local r = {}
	for i = 1, #t do
		if f(t[i], i) then r[#r + 1] = t[i] end
	end
	return r
end

function table.shuffle(t)
	for i = #t, 2, -1 do
		local j = math.random(1, i)
		t[i], t[j] = t[j], t[i]
	end
	return t
end

-- un elemento al azar
function table.random(t) return t[math.random(1, #t)] end

if string then
	local find, sub, match = string.find, string.sub, string.match

	function string.split(s, sep)
		local r, n = {}, 0
		if sep == "" then  -- cada letra
			for c in string.gmatch(s, "[%z\1-\127\194-\244][\128-\191]*") do
				n = n + 1; r[n] = c
			end
			return r
		end
		sep = sep or ","
		local from = 1
		while true do
			local a, b = find(s, sep, from, true)
			n = n + 1
			if not a then
				r[n] = sub(s, from)
				return r
			end
			r[n] = sub(s, from, a - 1)
			from = b + 1
		end
	end

	function string.trim(s) return (match(s, "^%s*(.-)%s*$")) end
	function string.startsWith(s, start) return sub(s, 1, #start) == start end
	function string.endsWith(s, ending) return ending == "" or sub(s, -#ending) == ending end
	function string.contains(s, text) return find(s, text, 1, true) ~= nil end

	-- "Puntos: " + 10 junta los textos, como en HScript. Si los dos son
	-- números ("5" + 1) suma, como en Lua.
	local mt = getmetatable("")
	local add = mt and mt.__add
	if add then
		mt.__add = function(a, b)
			if tonumber(a) and tonumber(b) then return add(a, b) end
			local m = getmetatable(b)
			if type(b) ~= "string" and type(m) == "table" and rawget(m, "__add") then
				return m.__add(a, b)
			end
			return tostring(a) .. tostring(b)
		end
	end
end

function throw(value, level)
	if type(value) == "string" then error(value, (level or 1) + 1) end
	error(value, 0)
end


--------------------------------------------------------------------------------
-- Tareas: esperar(2), cada(0.5, f), esperarBeat(4)...
--------------------------------------------------------------------------------

if coroutine then
	local create, resume, yield = coroutine.create, coroutine.resume, coroutine.yield
	local status, running, isyieldable = coroutine.status, coroutine.running, coroutine.isyieldable

	local now = 0      -- tiempo que pasó según el engine
	local clock = 0    -- hora de la tarea que se está ejecutando
	local timers = {}  -- tareas que esperan un tiempo: {co, hora}
	local waiting = {} -- tareas que esperan un evento: {co, cuántas veces, hasta qué valor}
	local last = {}    -- último valor de cada evento
	local DONE = {}    -- lo que devuelve una corrutina cuando queda libre
	local idle         -- corrutina libre

	-- Las corrutinas se vuelven a usar: cuando termina una función, espera la
	-- siguiente
	local function worker(f, ...)
		return worker(yield(DONE, f(...)))
	end

	local function failed(co, e)
		if type(e) == "string" then e = LuaJ.translate(e) end
		LuaJ.onerror(e, co)
	end

	-- Sigue una corrutina que estaba esperando
	local function continue(co, ...)
		if status(co) ~= "suspended" then return end  -- se canceló
		local ok, r = resume(co, ...)
		if not ok then failed(co, r)
		elseif r == DONE then idle = co end
	end

	-- Lo que pasa cuando una tarea da un error. El engine la cambia.
	function LuaJ.onerror(e, co)
		if print then print(e) end
	end

	local function result(co, ok, r, ...)
		if not ok then
			if type(r) == "string" then r = LuaJ.translate(r) end
			return false, r, co
		end
		if r == DONE then
			idle = co
			return true, ...
		end
		return true  -- quedó esperando
	end

	-- Llama a una función de un script de forma que adentro se pueda usar
	-- esperar(). Devuelve true y los resultados, o false, el error y la
	-- corrutina.
	function LuaJ.run(f, ...)
		local co = idle or create(worker)
		idle = nil
		return result(co, resume(co, f, ...))
	end

	-- El engine la llama en cada cuadro con el tiempo que pasó (en segundos)
	function LuaJ.update(elapsed)
		now = now + elapsed
		clock = now
		local n = #timers
		if n == 0 then return end
		local due, left = nil, 0
		for i = 1, n do
			local t = timers[i]
			if t[2] <= now then
				due = due or {}
				t[3] = i
				due[#due + 1] = t
			else
				left = left + 1
				timers[left] = t
			end
		end
		if not due then return end
		for i = left + 1, n do timers[i] = nil end
		if #due > 1 then
			sort(due, function(a, b)
				if a[2] ~= b[2] then return a[2] < b[2] end
				return a[3] < b[3]
			end)
		end
		for i = 1, #due do
			local t = due[i]
			-- la hora exacta, para que un bucle con esperar() no se atrase
			clock = now - t[2] < 0.25 and t[2] or now
			continue(t[1])
		end
		clock = now
	end

	-- El engine avisa que pasó algo (LuaJ.signal("beat", 32))
	function LuaJ.signal(name, value)
		last[name] = value
		local list = waiting[name]
		if not list then return end
		waiting[name] = nil
		for i = 1, #list do
			local t = list[i]
			local ready
			if t[3] then
				ready = value ~= nil and value >= t[3]
			else
				t[2] = t[2] - 1
				ready = t[2] <= 0
			end
			if ready then
				continue(t[1], value)
			elseif status(t[1]) == "suspended" then
				local w = waiting[name]
				if not w then w = {}; waiting[name] = w end
				w[#w + 1] = t
			end
		end
	end

	-- Para volver a empezar (otra canción, por ejemplo): olvida las tareas
	function LuaJ.reset()
		now, clock, timers, waiting, last = 0, 0, {}, {}, {}
	end

	local function check(name)
		if not isyieldable() then
			error("cannot use '" .. name .. "' here", 3)
		end
	end

	-- espera esa cantidad de segundos
	local function wait(seconds)
		check("wait")
		local start = now
		timers[#timers + 1] = {(running()), clock + (seconds or 0)}
		yield()
		return now - start
	end

	local function waitevent(event, times, value)
		local w = waiting[event]
		if not w then w = {}; waiting[event] = w end
		w[#w + 1] = {(running()), times, value}
		return yield()
	end

	-- espera un evento (o que pase esa cantidad de veces)
	local function waitfor(event, times)
		check("waitFor")
		return waitevent(event, times or 1)
	end

	local function spawn(f, ...)
		if type(f) == "thread" then
			continue(f, ...)
			return f
		end
		local co = create(worker)
		continue(co, f, ...)
		return co
	end

	-- llama a 'f' dentro de un tiempo
	local function delay(seconds, f, ...)
		local co = f
		if type(f) ~= "thread" then
			local args = pack(...)
			local g = f
			co = create(function() return g(unpack(args, 1, args.n)) end)
		end
		timers[#timers + 1] = {co, clock + (seconds or 0)}
		return co
	end

	-- llama a 'f' cada cierto tiempo (hasta que devuelve false, o 'times' veces)
	local function every(seconds, f, times)
		return spawn(function()
			for i = 1, times or huge do
				wait(seconds)
				if f(i) == false then return end
			end
		end)
	end

	local function cancel(co)
		if type(co) == "thread" and status(co) == "suspended" then
			if co == idle then idle = nil end
			coroutine.close(co)
			return true
		end
		return false
	end

	local function beats(event, name)
		return function(n)
			check(name)
			return waitevent(event, n or 1)
		end
	end

	local function untilvalue(event, name)
		return function(n)
			check(name)
			local value = last[event]
			if value ~= nil and value >= n then return value end
			return waitevent(event, 0, n)
		end
	end

	-- en inglés y en español
	_G.wait, esperar = wait, wait
	waitFor, esperarEvento = waitfor, waitfor
	waitBeat, esperarBeat = beats("beat", "waitBeat"), beats("beat", "esperarBeat")
	waitStep, esperarStep = beats("step", "waitStep"), beats("step", "esperarStep")
	untilBeat, hastaBeat = untilvalue("beat", "untilBeat"), untilvalue("beat", "hastaBeat")
	untilStep, hastaStep = untilvalue("step", "untilStep"), untilvalue("step", "hastaStep")
	after, despues = delay, delay
	_G.every, cada = every, every
	_G.spawn, alMismoTiempo = spawn, spawn
	_G.cancel, cancelar = cancel, cancel

	-- los nombres de Luau
	task = {
		wait = wait,
		spawn = spawn,
		delay = delay,
		defer = function(f, ...) return delay(0, f, ...) end,
		cancel = cancel,
	}
end


--------------------------------------------------------------------------------
-- Mensajes de error en español
--------------------------------------------------------------------------------

do
	local gsub, match, format, sub = string.gsub, string.match, string.format, string.sub

	local types = {
		["nil"] = "nil", boolean = "un booleano", number = "un número",
		string = "un texto", table = "una tabla", ["function"] = "una función",
		userdata = "un objeto", thread = "una corrutina",
		["no value"] = "nada", integer = "un número entero",
		light = "un objeto",
	}
	local function typename(t) return types[t] or t end

	local kinds = {
		["global"] = "la variable", ["local"] = "la variable", upvalue = "la variable",
		field = "el campo", method = "el método", constant = "el texto",
	}

	-- Qué se quiso hacer con un valor: %s es el valor
	local verbs = {
		index = "no se puede leer ni cambiar un campo de %s",
		call = "no se puede llamar a %s como si fuera una función",
		concatenate = "no se puede unir %s con un texto",
		["perform arithmetic on"] = "no se puede hacer una cuenta con %s",
		["perform bitwise operation on"] = "no se puede hacer una operación de bits con %s",
		["get length of"] = "no se puede medir (#) %s",
	}

	-- Cantidad de letras que cambian entre dos palabras (hasta 'max')
	local function distance(a, b, max)
		if math.abs(#a - #b) > max then return max + 1 end
		local before, last = nil, {}
		for j = 0, #b do last[j] = j end
		for i = 1, #a do
			local row = {[0] = i}
			local ca, min = a:byte(i), i
			for j = 1, #b do
				local cb = b:byte(j)
				local d = last[j - 1] + (ca == cb and 0 or 1)
				if last[j] + 1 < d then d = last[j] + 1 end
				if row[j - 1] + 1 < d then d = row[j - 1] + 1 end
				-- dos letras al revés
				if before and ca == b:byte(j - 1) and cb == a:byte(i - 1)
					and before[j - 2] + 1 < d then
					d = before[j - 2] + 1
				end
				row[j] = d
				if d < min then min = d end
			end
			if min > max then return max + 1 end
			before, last = last, row
		end
		return last[#b]
	end

	-- La función que tiene el nombre más parecido. Busca en las del script y
	-- en LuaJ.names (el engine pone ahí una lista con los nombres de las
	-- suyas, o una función que la devuelve).
	local function similar(name)
		local lower = name:lower()
		local best
		local bestd = #name > 5 and 3 or 2  -- tiene que ser menos que esto
		local function check(other)
			local d = distance(lower, other:lower(), bestd)
			if d < bestd or (d == bestd and best and other < best) then
				best, bestd = other, d
			end
		end
		for k, v in next, _G do
			if type(k) == "string" and type(v) == "function" then check(k) end
		end
		local names = LuaJ.names
		if type(names) == "function" then names = names() end
		for _, other in ipairs(names or {}) do check(other) end
		return best
	end

	local function attempt(verb, t, kind, name)
		local text = verbs[verb]
		if not text then return nil end
		if kind == "for iterator" then
			return "no se puede recorrer eso con 'for', porque es " .. typename(t)
		end
		if not kind then return format(text, typename(t)) end
		if t == "nil" then
			if verb == "call" and kind == "method" then
				return format("el método '%s' no existe en ese objeto", name)
			elseif verb == "call" then
				local other = kind == "global" and similar(name)
				return format("la función '%s' no existe", name)
					.. (other and format(" (¿quisiste decir '%s'?)", other) or "")
			elseif kind == "global" then
				return format(text, format("'%s', porque no existe (es nil)", name))
			end
		end
		text = format(text, format("%s '%s'", kinds[kind] or kind, name))
		text = gsub(text, " de el ", " del ") .. ", porque es " .. typename(t)
		if t == "nil" and kind == "local" and name == "self" then
			text = text .. " (la función se llama con ':', como objeto:funcion())"
		end
		return text
	end

	-- lo que va entre paréntesis en "bad argument"
	local details = {
		{"^(.-) expected, got (.+)$", function(a, b)
			return format("tenía que ser %s y es %s", typename(a), typename(b))
		end},
		{"^value expected$", "falta el valor"},
		{"^number has no integer representation$", "tiene que ser un número entero"},
		{"^invalid option '(.-)'$", "la opción '%s' no existe"},
		{"^index out of range$", "ese número no está en la lista"},
		{"^position out of bounds$", "esa posición no está en la lista"},
		{"^interval is empty$", "el primer número es mayor que el segundo"},
		{"^table expected$", "tenía que ser una tabla"},
		{"^invalid key to 'next'$", "la tabla cambió mientras se recorría"},
		{"^(.+)$", "%s"},
	}

	local translate

	local rules = {
		{"^attempt to (.-) a (.-) value %((.-) '(.-)'%)$", attempt},
		{"^attempt to (.-) a (.-) value$", attempt},
		{"^attempt to compare two (.-) values$", function(a)
			return format("no se puede comparar cuál es mayor entre dos valores que son %s", typename(a))
		end},
		{"^attempt to compare (.-) with (.-)$", function(a, b)
			return format("no se puede comparar %s con %s", typename(a), typename(b))
		end},
		{"^bad argument #(%d+) to '(.-)' %((.*)%)$", function(n, name, extra)
			if name == "for iterator" then
				return "no se puede recorrer eso con 'for' (" .. translate(extra, details) .. ")"
			end
			return format("el valor número %s de %s() está mal: %s", n, name, translate(extra, details))
		end},
		{"^calling '(.-)' on bad self", "el método '%s' se llamó sin su objeto (usa ':' y no '.')"},
		{"^number.- has no integer representation$", "esa operación necesita números enteros"},
		{"^attempt to divide by zero$", "no se puede dividir por cero"},
		{"^attempt to perform 'n%%0'$", "no se puede sacar el resto de dividir por cero"},
		{"^bad 'for' (.-) %(number expected, got (.-)%)$", function(what, t)
			what = what == "initial value" and "primer" or what == "limit" and "segundo" or "tercer"
			return format("el %s valor del 'for' tiene que ser un número (es %s)", what, typename(t))
		end},
		{"^'for' step is zero$", "el tercer valor del 'for' no puede ser 0"},
		{"^C?%s?stack overflow", "una función se llama a sí misma sin parar"},
		{"^not enough memory$", "se acabó la memoria"},
		{"^assertion failed!$", "no se cumplió un assert"},
		{"^index is nil$", "el índice de la tabla es nil"},
		{"^index is NaN$", "el índice de la tabla no es un número válido"},
		{"^table index is nil$", "el índice de la tabla es nil"},
		{"^table index is NaN$", "el índice de la tabla no es un número válido"},
		{"^attempt to yield from outside a coroutine$", "acá no se puede esperar"},
		{"^attempt to yield across a C%-call boundary$", "acá no se puede esperar"},
		{"^cannot use '(.-)' here$", "acá no se puede usar esperar() (%s)"},
		{"^cannot resume (.-) coroutine$", "esa corrutina ya terminó"},
		{"^'__index' chain too long; possible loop$", "un __index se busca a sí mismo sin parar"},
		{"^'__newindex' chain too long; possible loop$", "un __newindex se llama a sí mismo sin parar"},
		{"^invalid value %((.-)%) at index (%d+) in table for 'concat'$", function(t, i)
			return format("table.concat no puede unir el elemento %s de la tabla, que es %s", i, typename(t))
		end},
		{"^malformed pattern %((.-)%)$", "el patrón de búsqueda está mal escrito (%s)"},
		{"^invalid use of '%%' in replacement string$", "en el texto de reemplazo, el signo % se escribe %%"},
		{"^invalid conversion '(.-)' to 'format'$", "string.format no conoce '%s'"},
		{"^global '(.-)' already defined$", "la variable global '%s' ya existe"},
		{"^invalid order function for sorting$", "la función de table.sort no ordena bien (tiene que dar true solo si el primero va antes)"},
		{"^wrong number of arguments to '(.-)'$", "a %s() le faltan o le sobran valores"},
		{"^module '(.-)' not found:.*", "no se encontró el módulo '%s'"},
		{"^class '(.-)' not found$", "no existe la clase '%s' (o el juego no la trae)"},
		{"^class '(.-)' extends a class that does not exist$", "la clase '%s' se extiende de una clase que no existe"},
		{"^class '(.-)' cannot extend a value that is not a class$", "la clase '%s' no se puede extender de algo que no es una clase"},
		{"^property '(.-)' is read%-only$", "la propiedad '%s' no se puede cambiar (no tiene 'set')"},
		{"^script timeout$", "el script tardó demasiado (¿hay un bucle que no termina?)"},

		-- los modcharts de los .luajxx (haxe/modchart.luajx)
		{"^modifier '(.-)' not found %(did you mean '(.-)'%?%)$", "no existe el modificador '%s' (¿quisiste decir '%s'?)"},
		{"^modifier '(.-)' not found$", "no existe el modificador '%s'"},
		{"^modifier name expected, got (.+)$", "falta el nombre de un modificador"},
		-- las escenas 3D (haxe/escena3d.luajx)
		{"^3D option '(.-)' not found %(did you mean '(.-)'%?%)$", "no existe la opción '%s' (¿quisiste decir '%s'?)"},
		{"^3D option '(.-)' not found$", "no existe la opción '%s'"},
		{"^3D is not available in this engine %((.-)%)$", "este engine no tiene 3D (falta la función %s)"},
		{"^(.-) expected in value (%d+), got (.+)$", function(what, n, t)
			what = what == "beat" and "el beat" or what == "beats" and "la cantidad de beats" or "un número"
			return format("el valor número %s tenía que ser %s y es %s", n, what, typename(t))
		end},
		{"^function expected, got (.+)$", function(t)
			return "tenía que ir una función (es " .. typename(t) .. ")"
		end},
		{"^no strums yet", "todavía no hay flechas (usa playfield() en onCreatePost)"},

		-- errores al compilar
		{"^attempt to assign to const variable '(.-)'$", "'%s' es una constante, no se puede cambiar"},
		{"^variable '(.-)' not declared$", "la variable '%s' no está declarada"},
		{"^(.-) expected %(to close (.-) at line (%d+)%)$", function(what, open, line)
			if what == "'end'" then
				return format("falta un 'end' para cerrar el %s de la línea %s", open, line)
			end
			return format("falta %s para cerrar %s de la línea %s", what, open, line)
		end},
		{"^<name> expected$", "tenía que ir un nombre"},
		{"^function arguments expected$", "tenían que ir los valores de la función, entre paréntesis"},
		{"^'=' or 'in' expected$", "en el 'for' falta '=' o 'in'"},
		{"^<eof> expected$", "sobra algo (¿hay un 'end' de más?)"},
		{"^malformed list of parameters$", "la lista de parámetros está mal escrita"},
		{"^<name> or '...' expected$", "tenía que ir el nombre de un parámetro"},
		{"^(.-) expected$", "falta %s"},
		{"^unexpected symbol$", "algo está mal escrito"},
		{"^syntax error$", "algo está mal escrito"},
		{"^unfinished string$", "falta cerrar un texto con comillas"},
		{"^unfinished long (.-) %(starting at line (%d+)%)$", function(what, line)
			return format("falta cerrar el %s que empieza en la línea %s",
				what == "comment" and "comentario" or "texto", line)
		end},
		{"^malformed number$", "ese número está mal escrito"},
		{"^invalid escape sequence$", "después de '\\' va una letra que no existe (para escribir '\\' se pone '\\\\')"},
		{"^break outside loop$", "hay un 'break' fuera de un bucle"},
		{"^continue outside loop$", "hay un 'continue' fuera de un bucle"},
		{"^no visible label '(.-)' for <?goto>? at line (%d+)$", "no existe la etiqueta '%s' del goto de la línea %s"},
		{"^label '(.-)' already defined on line (%d+)$", "la etiqueta '%s' ya está en la línea %s"},
		{"^cannot use '...' outside a vararg function", "'...' solo se puede usar en una función que lo tenga en sus parámetros"},
		{"^too many (.-) %(limit is (%d+)%) in (.-)$", function(what, limit)
			return format("hay demasiadas variables o valores en la misma función (el máximo es %s)", limit)
		end},
		{"^unknown attribute '(.-)'$", "no existe el atributo '%s'"},
	}

	-- busca 'msg' en una lista de {patrón, texto o función}
	function translate(msg, list)
		for i = 1, #list do
			local a, b, c, d = match(msg, list[i][1])
			if a then
				local r = list[i][2]
				if type(r) == "function" then
					r = r(a, b, c, d)
					if r then return r end
				else
					return (gsub(r, "%%s", function()
						local v = a
						a, b, c = b, c, d
						return v
					end))
				end
			end
		end
		return nil
	end

	local tokens = {
		["<eof>"] = "del final del archivo", ["<name>"] = "de un nombre",
	}

	-- signos que se copian de un chat o de un documento
	local function copied(near)
		for _, c in ipairs{"“", "”", "„", "‘", "’", "«", "»", "´"} do
			if near:find(c, 1, true) then
				return " (las comillas tienen que ser \" o ')"
			end
		end
		if near:find("–", 1, true) or near:find("—", 1, true) then
			return " (para restar se usa -)"
		end
		return ""
	end

	-- Traduce un mensaje (con el archivo y la línea adelante, si los tiene).
	-- Devuelve el mismo si no lo conoce. En inglés solo agrega el nombre que
	-- se quiso escribir.
	function LuaJ.translate(msg)
		if type(msg) ~= "string" then return msg end
		if LuaJ.language ~= "es" then
			local name = match(msg, "attempt to call a nil value %(global '(.-)'%)$")
			local other = name and similar(name)
			if other then return format("%s (did you mean '%s'?)", msg, other) end
			if match(msg, "attempt to index a nil value %(local 'self'%)$") then
				return msg .. " (call the function with ':', like object:func())"
			end
			return msg
		end
		local place, text = match(msg, "^(.-:%d+: )(.*)$")
		if not place then place, text = "", msg end
		local body, near = match(text, "^(.-) near (.+)$")
		if body then
			local t = translate(body, rules)
			if not t then return msg end
			local token = match(near, "^'?(<%a+>)'?$")
			if near == "'='" and (body == "'then' expected" or body == "'do' expected") then
				return place .. t .. " (para comparar se usa '==')"
			end
			return place .. t .. ", cerca " .. (tokens[token or ""] or "de " .. near) .. copied(near)
		end
		local t = translate(text, rules)
		return t and place .. t or msg
	end
end
