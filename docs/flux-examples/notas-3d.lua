-- Las notas en 3D (Flux3DRTXEngine).
-- Se guarda como mods/MiMod/data/<canción>/notas-3d.lua y no necesita ninguna imagen.
-- Para tenerlas en todas las canciones sin ningún script: Opciones > Flux Options > Pantalla > Notas en 3D.

function onCreatePost()
	-- 'arrows': flechas en 3D. 'skin': tus notas de siempre, recortadas en 3D.
	-- 'model': un modelo de la carpeta models/ del mod: {style = 'model', model = 'miflecha', receptorModel = 'miaro'}
	makeRTXNotes('notas', {style = 'arrows', thickness = 1.2})

	-- los modcharts también las mueven, y con profundidad de verdad
	startModchart()
	addModifier('drunk')
	addModifier('bumpy')
	addModifier('fieldRotate')

	-- beat 8: van y vienen
	easeModifier('drunk', 8, 2, 0.8, 'quadOut')
	easeModifier('bumpy', 8, 2, 1.5, 'quadOut')

	-- beat 16: cada lado mira para el medio
	easeModifier('fieldRotateY', 16, 2, 30, 'cubeInOut', 0)
	easeModifier('fieldRotateY', 16, 2, -30, 'cubeInOut', 1)

	-- beat 24: todo vuelve a su lugar
	for _, nombre in ipairs({'drunk', 'bumpy', 'fieldRotateY'}) do easeModifier(nombre, 24, 2, 0, 'quadInOut') end
end

function onBeatHit()
	if curBeat == 28 then
		-- se acuestan como una pista
		startTween('acostar', 'notas.field', {angleX = -35}, 0.8, {ease = 'cubeOut'})
	elseif curBeat == 36 then
		startTween('acostar', 'notas.field', {angleX = 0}, 0.8, {ease = 'cubeInOut'})
	elseif curBeat == 40 then
		-- y se pueden cambiar en el medio de la canción
		setRTXNotes('notas', {style = 'skin', thickness = 2})
	elseif curBeat == 48 then
		removeRTXNotes('notas') -- vuelven las de siempre
	end
end
