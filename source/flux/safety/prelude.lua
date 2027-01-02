-- SKEngine: io, os, package y ffi con el modo seguro (ver FluxFileGuard.hx).
-- Cada función pregunta en Haxe antes de tocar un archivo; con el modo seguro apagado queda todo como siempre.
local check = __fluxFile
__fluxFile = nil
local type, tostring, error = type, tostring, error
local find = string.find
local DENIED = 'Modo seguro (SK Options > Archivos de los mods)'

local mine = {} -- las funciones de acá: debug no muestra lo que tienen adentro
local function own(f) mine[f] = true return f end
own(own)

local function no(path) return nil, tostring(path) .. ': ' .. DENIED, 13 end
local function need(what, path)
	if not check(what, tostring(path)) then error(tostring(path) .. ': ' .. DENIED, 3) end
end
own(no) own(need)

if io then
	local open, lines, input, output, popen = io.open, io.lines, io.input, io.output, io.popen
	io.open = own(function(path, mode)
		local what = (type(mode) == 'string' and find(mode, '[wa+]')) and 'write' or 'read'
		if not check(what, tostring(path)) then return no(path) end
		return open(path, mode)
	end)
	io.lines = own(function(path, ...)
		if path == nil then return lines() end
		need('read', path)
		return lines(path, ...)
	end)
	io.input = own(function(file)
		if file == nil then return input() end
		if type(file) == 'string' then need('read', file) end
		return input(file)
	end)
	io.output = own(function(file)
		if file == nil then return output() end
		if type(file) == 'string' then need('write', file) end
		return output(file)
	end)
	if popen then
		io.popen = own(function(command, mode)
			if not check('run', tostring(command)) then return no(command) end
			return popen(command, mode)
		end)
	end
end

if os then
	local remove, rename, execute = os.remove, os.rename, os.execute
	os.remove = own(function(path)
		if not check('delete', tostring(path)) then return no(path) end
		return remove(path)
	end)
	os.rename = own(function(from, to)
		if not check('delete', tostring(from)) then return no(from) end
		if not check('write', tostring(to)) then return no(to) end
		return rename(from, to)
	end)
	if execute then
		os.execute = own(function(command)
			if command == nil then return execute() end
			if not check('run', tostring(command)) then return no(command) end
			return execute(command)
		end)
	end
end

for _, name in ipairs({'loadfile', 'dofile'}) do
	local old = _G[name]
	if old then
		_G[name] = own(function(path, ...)
			if path ~= nil then need('read', path) end
			return old(path, ...)
		end)
	end
end

if package then
	local loadlib = package.loadlib
	if loadlib then
		package.loadlib = own(function(path, name)
			if not check('run', tostring(path)) then return no(path) end
			return loadlib(path, name)
		end)
	end
	-- require('algo') con un .dll o un .so
	local loaders = package.loaders or package.searchers
	if loaders then
		for i = 3, 4 do
			local old = loaders[i]
			if old then
				loaders[i] = own(function(name, ...)
					if not check('library', name) then return '\n\t' .. DENIED end
					return old(name, ...)
				end)
			end
		end
	end

	-- ffi: los mods lo usan para efectos de la ventana. Se puede, menos las funciones de archivos y de programas
	local openffi = package.preload and package.preload.ffi
	if openffi then
		package.preload.ffi = own(function(...)
			local ffi = openffi(...)
			local cdef, load = ffi.cdef, ffi.load
			ffi.cdef = own(function(text, ...)
				if not check('cdef', tostring(text)) then error(DENIED, 2) end
				return cdef(text, ...)
			end)
			ffi.load = own(function(name, ...)
				if not check('dll', tostring(name)) then error(tostring(name) .. ': ' .. DENIED, 2) end
				return load(name, ...)
			end)
			return ffi
		end)
	end
end

if debug then
	for _, name in ipairs({'getupvalue', 'setupvalue', 'upvalueid', 'upvaluejoin'}) do
		local old = debug[name]
		if old then
			debug[name] = own(function(f, a, g, ...)
				if mine[f] or mine[g] then return nil end
				return old(f, a, g, ...)
			end)
		end
	end
end
