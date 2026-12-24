-- preludio.lua
-- Lo que se agrega a los scripts cuando LuaJ corre dentro de un juego hecho en
-- Haxe. Va adentro del programa (haxe/preludio.h, que se genera con
-- herramientas/incrustar.lua) y lo carga luaj.LuaJ antes que el script.

-- Funciones de Haxe:
local hprint,     -- (texto) print
	herror,        -- (texto) error en una tarea
	hglobal,       -- (nombre) busca una variable que el script no tiene
	hisfield,      -- (nombre) es un campo del juego?
	hshadow,       -- (nombre) el script tiene una variable con el nombre de un campo del juego
	hmodule,       -- (nombre) archivo de un módulo (nil si no está)
	hread,         -- (archivo) su texto
	hother,        -- (archivo) lo que devuelve un módulo de otro lenguaje
	himport,       -- (nombre) clase del juego
	hhasfield,     -- (objeto, nombre) el objeto tiene ese campo?
	hhandler,      -- (evento, hay) el script tiene (o ya no) funciones de on()
	hnames         -- () nombres de las funciones del engine
	= ...

local type, tostring, select, rawset, rawget = type, tostring, select, rawset, rawget
local error, load, concat = error, load, table.concat
local getmetatable, setmetatable = getmetatable, setmetatable
local LuaJ = LuaJ

local function text(...)
	local n = select("#", ...)
	local t = {...}
	for i = 1, n do t[i] = tostring(t[i]) end
	return concat(t, "  ", 1, n)
end

function print(...) hprint(text(...)) end
trace = print

function LuaJ.onerror(e) herror(tostring(e)) end

LuaJ.names = hnames


--------------------------------------------------------------------------------
-- Un script no puede tocar nada fuera de la carpeta del juego
--------------------------------------------------------------------------------

do
	local open, lines = io.open, io.lines

	local function safe(path)
		path = tostring(path)
		return not (path:find("^[/\\]") or path:find("^%a:") or path:find("%.%.[/\\]")
			or path:find("[/\\]%.%.$") or path == "..")
	end

	io = {
		open = function(path, mode)
			if not safe(path) then return nil, tostring(path) .. ": Permission denied", 13 end
			return open(path, mode)
		end,
		lines = function(path, ...)
			if path == nil or not safe(path) then
				error(tostring(path) .. ": Permission denied", 2)
			end
			return lines(path, ...)
		end,
		type = io.type,
		write = function(...) hprint(concat({...})) end,
	}

	os = {
		time = os.time, clock = os.clock, date = os.date, difftime = os.difftime,
		getenv = function() return nil end,
	}

	debug = {traceback = debug.traceback, getinfo = debug.getinfo}
end


--------------------------------------------------------------------------------
-- Módulos: require("util") busca util.luajx, util.luaj, util.lua, util.luau...
--------------------------------------------------------------------------------

do
	local loaded = {
		_G = _G, coroutine = coroutine, table = table, io = io, os = os,
		string = string, math = math, utf8 = utf8, debug = debug, bit = bit,
	}
	package = {loaded = loaded, preload = {}, path = "", cpath = "", config = "/\n;\n?\n!\n-\n"}

	local modes = {[4] = "tl", [5] = "tj", [7] = "tx"}

	local function compile(path, env)
		return load(hread(path), "@" .. path, modes[LuaJ.dialectof(path)] or "t", env or _G)
	end

	function require(name)
		name = tostring(name)
		local value = loaded[name]
		if value ~= nil then return value end
		local f, path = package.preload[name], nil
		if not f then
			path = hmodule(name)
			if path == nil then
				error("module '" .. name .. "' not found:", 2)
			end
			value = loaded[path]  -- el mismo archivo con otro nombre
			if value ~= nil then
				loaded[name] = value
				return value
			end
			if LuaJ.dialectof(path) < 0 then
				value = hother(path)
			else
				local e
				f, e = compile(path)
				if not f then error(e, 0) end
			end
		end
		if f then value = f(name, path) end
		if value == nil then value = loaded[name] end
		if value == nil then value = true end
		loaded[name] = value
		if path then loaded[path] = value end
		return value
	end

	function loadfile(name, _, env)
		local path = hmodule(tostring(name))
		if path == nil then return nil, "cannot open " .. tostring(name) end
		return compile(path, env)
	end

	function dofile(name)
		local f, e = loadfile(name)
		if not f then error(e, 0) end
		return f()
	end

	-- como en los otros lenguajes: corre otro archivo en este mismo script
	function importScript(name)
		dofile(name)
		return true
	end
end


--------------------------------------------------------------------------------
-- Clases y variables del juego
--------------------------------------------------------------------------------

LuaJ.import = function(name)
	local c = himport(name)
	if c == nil then error("class '" .. tostring(name) .. "' not found", 0) end
	return c
end

-- class Estrella extends FlxSprite: el objeto de Lua tiene adentro uno de Haxe
-- (en __obj), y lo que no está en la clase se busca en él
do
	local proxies = {}
	local views = setmetatable({}, {__mode = "k"})

	local function native(obj) return rawget(obj, "__obj") end

	function LuaJ.extend(parent, name)
		if type(parent) ~= "userdata" then return parent end
		local proxy = proxies[parent]
		if proxy then return proxy end
		proxy = {
			__name = tostring(parent),
			__native = parent,
			__new = function(self, ...)
				local obj = parent(...)
				rawset(self, "__obj", obj)
				-- los campos de la clase que son del objeto de Haxe
				for key, value in next, self do
					if key ~= "__obj" and hhasfield(obj, key) then
						obj[key] = value
						self[key] = nil
					end
				end
			end,
			-- lo que no está en el objeto ni en la clase
			__index = function(self, key)
				local obj = native(self)
				if obj == nil then return nil end
				local v = obj[key]
				if type(v) == "function" then
					local f = v
					v = function(first, ...)
						if first == self then return f(...) end
						return f(first, ...)
					end
				end
				return v
			end,
			__newindex = function(self, key, value)
				local obj = native(self)
				if obj ~= nil and type(value) ~= "function" and hhasfield(obj, key) then
					obj[key] = value
				else
					rawset(self, key, value)
				end
			end,
			__tostring = function(self) return tostring(native(self)) end,
		}
		proxies[parent] = proxy
		return proxy
	end

	-- super.metodo(...): el de la clase de arriba o el del objeto de Haxe
	function LuaJ.super(parent)
		if parent.__native == nil then return parent end
		local view = views[parent]
		if not view then
			view = setmetatable({}, {__index = function(_, key)
				local v = parent[key]
				if v ~= nil then return v end
				return function(self, ...) return native(self)[key](...) end
			end})
			views[parent] = view
		end
		return view
	end
end

setmetatable(_G, {
	-- Una variable que el script no tiene: puede ser una función del engine, un
	-- campo del juego, un objeto con un nombre corto (bf) o una clase
	__index = function(t, name)
		if type(name) ~= "string" then return nil end
		local value, fixed = hglobal(name)
		if fixed and value ~= nil then rawset(t, name, value) end  -- no cambia
		return value
	end,
	__newindex = function(t, name, value)
		rawset(t, name, value)
		if value ~= nil and type(name) == "string" and type(value) ~= "function"
			and hisfield(name) then
			hshadow(name)
		end
	end,
})


--------------------------------------------------------------------------------
-- on("beatHit", f): varias funciones para el mismo evento
--------------------------------------------------------------------------------

local handlers = {}  -- evento -> lista de funciones

-- "beatHit" y "onBeatHit" son el mismo evento
local function names(event)
	event = tostring(event)
	if event:find("^on%u") then return event, event:sub(3, 3):lower() .. event:sub(4) end
	return event, "on" .. event:sub(1, 1):upper() .. event:sub(2)
end

function on(event, f)
	if type(f) ~= "function" then
		error("bad argument #2 to 'on' (function expected, got " .. type(f) .. ")", 2)
	end
	local a, b = names(event)
	local list = handlers[a]
	if not list then
		list = {}
		handlers[a], handlers[b] = list, list
		hhandler(a, true)
		hhandler(b, true)
	end
	list[#list + 1] = f
	return f
end

-- off("beatHit", f) quita esa función; off("beatHit") las quita todas
function off(event, f)
	local a, b = names(event)
	local list = handlers[a]
	if not list then return end
	if f ~= nil then
		local left = {}  -- otra lista: se puede quitar una mientras se llaman
		for _, g in ipairs(list) do
			if g ~= f then left[#left + 1] = g end
		end
		if #left > 0 then
			handlers[a], handlers[b] = left, left
			return
		end
	end
	handlers[a], handlers[b] = nil, nil
	hhandler(a, false)
	hhandler(b, false)
end

-- Llama a las funciones de un evento. Devuelve lo que devolvió la primera que
-- devolvió algo.
local function fire(event, ...)
	local list = handlers[event]
	if not list then return nil end
	local result
	for i = 1, #list do
		local ok, value = LuaJ.run(list[i], ...)
		if not ok then LuaJ.onerror(value)
		elseif result == nil then result = value end
	end
	return result
end


-- para el engine: funciones que usa luaj.LuaJ
return LuaJ.run, LuaJ.update, LuaJ.signal, LuaJ.reset, LuaJ.translate, fire
