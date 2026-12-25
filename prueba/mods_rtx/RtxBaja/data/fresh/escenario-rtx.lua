-- Un escenario en 3D con luces, sombras y reflejos, atrás de los personajes (Flux3DRTXEngine).
-- Se guarda como mods/MiMod/data/<canción>/escenario-rtx.lua y no necesita ninguna imagen.
-- La calidad se elige en Opciones > Flux Options > Pantalla. Con RTX, la luz se calcula con rayos.

local colores = {'C24B99', '00FFFF', '12FA05', 'F9393F'} -- los de las notas
local giros = {90, 180, 0, -90}
local latido = {0, 0, 0, 0}

function onCreatePost()
	if not makeRTXScene('escena') then debugPrint('sin escena 3D') return end
	setRTXQuality('escena', 'low') -- (esta placa de video no puede: queda el escenario de siempre)

	-- de noche, con un poco de luz violeta y niebla
	setRTXSky('escena', '05060F', '1A1030', '050508')
	setRTXSun('escena', 'FFFFFF', 0)
	setRTXAmbient('escena', '8080B0', 0.4)
	setRTXFog('escena', '1A1230', 8, 45, 0.6)

	-- la cámara copia a la del juego: los personajes quedan parados en el piso
	local pies = getProperty('boyfriend.y') + getProperty('boyfriend.height') - 20
	local medio = (getMidpointX('dad') + getMidpointX('boyfriend')) / 2
	followRTXCamera('escena', medio, pies, 130, 9, 1.8)

	-- un piso mojado y una pared
	makeRTXShape('piso', 'escena', 'floor', 60, 60, nil, '4A5264')
	setRTXMaterial('piso', {roughness = 0.12})
	setRTXMirror('escena', 0)
	makeRTXShape('pared', 'escena', 'wall', 40, 12, nil, '6A4A5A')
	setRTXPosition('pared', 0, 6, -5)

	-- cuatro flechas de neón, cada una con su luz
	for i = 1, 4 do
		local x = (i - 2.5) * 2.4
		makeRTXShape('flecha' .. i, 'escena', 'arrow', 1.5, 1.5, 0.3, '101010')
		setRTXPosition('flecha' .. i, x, 5, -4.2)
		setRTXAngle('flecha' .. i, 0, 0, giros[i])
		setRTXMaterial('flecha' .. i, {lightColor = colores[i], light = 2, flat = true})
		addRTXLight('luz' .. i, 'escena', 'point', colores[i], 8, x, 5, -3.4, 14)
	end

	-- una bola de espejos
	makeRTXShape('bola', 'escena', 'sphere', 1.4, nil, nil, 'F0F0F8')
	setRTXMaterial('bola', {roughness = 0.04, metal = 1})
	setRTXPosition('bola', 0, 3, -2)

	-- los personajes hacen sombra y se reflejan en el piso
	reflectRTXSprite('reflejoBf', 'escena', 'boyfriend')
	reflectRTXSprite('reflejoDad', 'escena', 'dad')
	reflectRTXSprite('reflejoGf', 'escena', 'gf', -0.6)

	addRTXScene('escena', false)
	runTimer('dato', 3)
end

function onTimerCompleted(t) if t == 'dato' then local i = getRTXInfo('escena') if type(i) == 'table' then for k, v in pairs(i) do debugPrint(k .. ' = ' .. tostring(v)) end else debugPrint(tostring(i)) end end end

-- cada nota prende la flecha de su color
function goodNoteHit(id, direction) latido[direction % 4 + 1] = 1 end
function opponentNoteHit(id, direction) latido[direction % 4 + 1] = 1 end

function onUpdatePost(elapsed)
	for i = 1, 4 do
		latido[i] = latido[i] * math.exp(-elapsed * 5)
		setProperty('flecha' .. i .. '.material.light', 1.5 + latido[i] * 5)
		setProperty('luz' .. i .. '.power', 5 + latido[i] * 22)
	end
	setProperty('bola.angleY', getProperty('bola.angleY') + elapsed * 40)
end
