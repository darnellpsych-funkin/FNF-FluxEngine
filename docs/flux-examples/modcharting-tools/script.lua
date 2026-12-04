-- Lo mismo que el modchart.json, con las funciones de Lua de Modcharting Tools
function onCreatePost()
	startMod('drunk', 'DrunkXModifier', '', -1)
	startMod('tipsy', 'TipsyYModifier', 'player', -1)

	addPlayfield(0, 0, 0) -- una segunda copia de las flechas (playfield 1)
	startMod('copiaZ', 'ZModifier', '', 1)
	startMod('copiaAlpha', 'StealthModifier', '', 1)
	set(0, '1, copiaAlpha')

	-- beat, duración en beats, ease, 'valor, modificador, ...'
	ease(8, 2, 'cubeOut', [[
		1, drunk,
		2, drunk:speed
	]])
	ease(16, 2, 'cubeInOut', '0, drunk, 1, tipsy')
	ease(24, 4, 'sineInOut', '-400, copiaZ, 0.5, copiaAlpha', 'copia')
end

function onModifierComplete(tag)
	if tag == 'copia' then
		debugPrint('la copia ya llegó atrás')
	end
end
