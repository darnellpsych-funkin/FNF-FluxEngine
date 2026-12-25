/**
 * La pelea de Blazin' en 3D, con FoxLite: la misma esquina, de noche, con la cámara baja y fuera de foco.
 *
 * El escenario original no se cambia: sigue andando con sus golpes, sus rayos y su lluvia. Solo se sacan sus imágenes
 * de fondo, y atrás de los personajes va esta escena 3D, que gira despacio alrededor de la pelea.
 */
import flux.foxlite.FluxFoxLite;
import flux.foxlite.FoxConstants;
import lime.graphics.Image;
import lime.graphics.ImageBuffer;

// ===================== lo que usan los dos escenarios =====================

// En una compu con OpenGL viejo, FoxLite avisa que sus lienzos están "NOT COMPLETE" mientras los está armando. Quedan bien,
// así que ese aviso no se muestra (los demás sí).
var avisar = FluxFoxLite.onWarning;
FluxFoxLite.onWarning = function(texto) {
	if (texto.indexOf('FRAMEBUFFER NOT COMPLETE') < 0 && avisar != null) avisar(texto);
};

import foxlite.FoxLog;
import foxlite.FoxModel;
import foxlite.FoxShader;
import foxlite.renderer.FoxRenderer;
import foxlite.texture.FoxTexture;

// Las constantes de FoxLite (la forma de mezclar, qué lado se ve y cómo se repite una imagen)
var FoxBlendMode = FoxConstants.ALL.get('foxlite.material.FoxBlendMode');
var FoxTriangleFace = FoxConstants.ALL.get('foxlite.material.FoxTriangleFace');
var FoxWrapMode = FoxConstants.ALL.get('foxlite.texture.FoxWrapMode');

var escena = null;   // la escena 3D (es un sprite más del juego)
var ojo = null;      // su cámara
var etapa = null;    // el escenario de siempre: sigue andando atrás (latas, balas, cinemáticas, lluvia...)
var tiempo = 0.0;
var calidad = 'Alta';
var reflejos = true;
var hayLluvia = true;
var mueve = true;    // si la cámara 3D se mueve sola
var lluvia = null;
var gotas = null;
var cielos = [];

function opcion(nombre, siNo) {
	var valor = null;
	try { valor = getModSetting(nombre); } catch (e:Dynamic) {}
	return valor == null ? siNo : valor;
}

function leerOpciones() {
	calidad = opcion('calidad', 'Automática');
	if (calidad == 'Automática') {
		if (ClientPrefs.data.lowQuality) calidad = 'Baja';
		else calidad = (buildTarget == 'android' || buildTarget == 'ios' || placaVieja()) ? 'Media' : 'Alta';
	}
	reflejos = opcion('reflejos', true) == true && calidad != 'Baja';
	hayLluvia = opcion('lluvia', true) == true;
	mueve = opcion('camara', true) == true;
}

// Una placa de video de antes de 2012, más o menos (la integrada de un i3 de segunda generación, por ejemplo)
function placaVieja() {
	var version = null;
	try { version = Std.parseInt(FoxRenderer.getGLSLVersion()); } catch (e:Dynamic) {}
	return version != null && version > 100 && version < 150;
}

// El shader de la escena (shaders/calle3D). Es propio y cortito: el de FoxLite usa cosas que las placas viejas no tienen.
function pintura(partesDelShader) {
	return FoxShader.fromAsset('calle3D', partesDelShader);
}

// Recorre todas las partes de un modelo
function partes(objeto, hacer) {
	if (objeto == null) return;
	if (Std.isOfType(objeto, FoxModel)) hacer(objeto);
	else if (objeto.members != null) for (hijo in objeto.members) partes(hijo, hacer);
}

/**
 * La luz ya viene pintada en los modelos (en el color de sus vértices), así que no hace falta calcularla: por eso anda
 * bien en una compu sin placa de video. Acá se elige cómo se dibuja cada material y en qué orden:
 * cielo (0), reflejo (1 a 3), calle (4), piso mojado (5), y arriba lo transparente (6 a 9).
 */
function preparar(objeto, espejo) {
	partes(objeto, function(parte) {
		var que = parte.name;
		var brilla = que == 'brillo' || que == 'luz_rojo' || que == 'luz_amarillo' || que == 'luz_verde';
		var sinNiebla = brilla || que == 'nube' || que == 'gota' || que == 'vapor' || que == 'sombra';
		for (malla in parte.meshes) {
			var material = malla.material;
			var partesDelShader = ['VERTEX_COLORS'];
			if (material.textures.get('bitmap') == null) partesDelShader.push('SOLID');
			if (!sinNiebla) partesDelShader.push('FOG');
			material.shader = pintura(partesDelShader);
			if (brilla) material.blendMode = FoxBlendMode.ADD;
			var transparente = brilla || que == 'asfalto' || que == 'calcos' || que == 'reja' || que == 'gota' || que == 'vapor' || que == 'sombra';
			material.depthWrite = !transparente && que != 'nube';
			if (que == 'nube') material.renderPriority = espejo ? 1 : 0;
			else if (espejo) material.renderPriority = transparente ? 3 : 2;
			else if (que == 'asfalto') material.renderPriority = 5;
			else if (que == 'calcos' || que == 'sombra') material.renderPriority = 6;
			else if (que == 'reja') material.renderPriority = 7;
			else material.renderPriority = transparente ? 9 : 4;
			// (Lo reflejado está dado vuelta: se ve por el otro lado.)
			if (espejo && material.culling == FoxTriangleFace.BACK) material.culling = FoxTriangleFace.FRONT;
		}
	});
	return objeto;
}

function modelo(nombre, archivo) {
	return preparar(make3DModel(nombre, escena, archivo), false);
}

// Lo mismo, pero abajo del piso y cabeza abajo: eso es lo que se ve en los charcos
function reflejo(nombre, archivo) {
	if (!reflejos) return null;
	var objeto = preparar(make3DModel(nombre + 'Reflejo', escena, archivo), true);
	if (objeto != null) objeto.setScale(1, -1, 1);
	return objeto;
}

function colorear(objeto, que, r, g, b, a) {
	partes(objeto, function(parte) {
		if (que != null && parte.name != que) return;
		for (malla in parte.meshes) malla.material.params.set('color', [r, g, b, a]);
	});
}

// La escena, con la calle, el cielo y la lluvia. Devuelve false si este dispositivo no puede dibujar en 3D.
function armarCalle(imagenDelCielo, niebla, desde, hasta, achicar) {
	var alto = 720;
	if (calidad == 'Ultra') alto = 1080;
	if (calidad == 'Media') alto = 540;
	if (calidad == 'Baja') alto = 360;
	alto = Std.int(alto / achicar);
	escena = make3DScene('calle3D', Math.ceil(alto * 8 / 9) * 2, alto);
	FluxFoxLite.onWarning = avisar;
	if (escena == null) return false;
	set3DFog(escena, niebla, desde, hasta);
	ojo = escena.view;
	ojo.near = 0.3;
	ojo.far = 420;
	ojo.active = false; // la mueve acomodar(), justo antes de dibujar
	escena.onPreDraw.add(function() {
		acomodar();
		ojo.update(0);
	});
	escena.onPostDraw.add(comprobar);

	for (espejo in (reflejos ? [false, true] : [false])) {
		var cielo = make3DModel(espejo ? 'cieloReflejo' : 'cielo', escena, 'weekend1/cielo');
		// La imagen es la del juego
		var imagen = FoxTexture.wrap(Paths.image(imagenDelCielo).bitmap);
		imagen.wrapMode = FoxWrapMode.REPEAT;
		partes(cielo, function(parte) for (malla in parte.meshes) malla.material.textures.set('bitmap', imagen));
		preparar(cielo, espejo);
		if (espejo) cielo.setScale(1, -1, 1);
		cielos.push(cielo);
	}
	modelo('calle', 'weekend1/calle');
	reflejo('calle', 'weekend1/calle');
	modelo('piso', 'weekend1/piso');
	if (!reflejos) {
		// Los charcos son transparentes: sin reflejo, abajo va un color parecido al del cielo
		var fondo = make3DPlane('fondoDelPiso', escena, 400, 400, '464D51');
		fondo.y = -0.05;
		fondo.meshes[0].material.shader = pintura(['SOLID', 'FOG']);
		fondo.meshes[0].material.renderPriority = 2;
	}

	if (hayLluvia) {
		lluvia = modelo('lluvia', 'weekend1/lluvia');
		if (calidad != 'Baja') gotas = modelo('salpica', 'weekend1/salpica');
	}
	game.insert(0, escena); // atrás de todo
	return true;
}

// ===================== ¿se ve? =====================

// Hay placas de video que aceptan la escena y después no dibujan nada: quedaría todo el fondo negro. Por eso, apenas
// empieza, se mira una vez lo que quedó dibujado, y si no hay nada vuelve el escenario de siempre.
var dibujadas = 0;
var seVe = 0; // 0: todavía no se sabe, 1: sí, -1: no
var cuantoSeVe = '';

function comprobar() {
	if (seVe != 0) return;
	dibujadas += 1; // (con ++ no cuenta: es un error del intérprete de los scripts)
	if (dibujadas < 3) return;
	seVe = 1; // si algo de acá no se puede saber, la calle se queda

	// ¿Hay algún shader que la placa no entendió?
	var rotos = [];
	for (objeto in escena.foxGroup.members) partes(objeto, function(parte) for (malla in parte.meshes) {
		var shader = malla.material.shader;
		if (shader != null && shader.program == null && shader.__needsCompiling == false) rotos.push(parte.name);
	});
	if (rotos.length > 0) {
		cuantoSeVe = 'Shaders que no andan: ' + rotos.length;
		seVe = -1;
		return;
	}

	// ¿Quedó algo dibujado? Si parece que no, se pinta todo de blanco y se mira otra vez, para saber si se puede mirar.
	var lienzo = escena.renderTargets.get('default');
	var pintados = contar(lienzo);
	if (pintados < 0) return;
	cuantoSeVe = 'Se ve ' + pintados + ' de ' + lienzo.height;
	trace('[prueba] ' + cuantoSeVe + ', calidad ' + calidad + ', placa ' + FoxRenderer.glDeviceName + ' GLSL ' + FoxRenderer.getGLSLVersion());
	if (pintados > lienzo.height / 4) return;
	var gl = escena.context.gl;
	gl.bindFramebuffer(36160, lienzo.glTexture.__glFramebuffer);
	gl.clearColor(1, 1, 1, 1);
	gl.clear(16384); // (solo el color)
	if (contar(lienzo) > lienzo.height / 2) seVe = -1;
}

// Cuántos puntos de la columna del medio están pintados (el cielo y el piso tapan todo), o -1 si no se puede saber
function contar(lienzo) {
	var alto = lienzo.height;
	var datos = lienzo.readPixels(Std.int(lienzo.width / 2), 0, 1, alto);
	if (datos == null) return -1;
	var imagen = new Image(new ImageBuffer(datos, 1, alto, 32));
	if (imagen == null || imagen.getPixel32 == null) return -1;
	var cuantos = 0;
	for (i in 0...alto) {
		var punto = imagen.getPixel32(0, i); // rojo, verde, azul y transparencia
		if (punto == null) return -1;
		if ((punto & 255) > 0) cuantos += 1;
	}
	return cuantos;
}

// Saca la escena y deja el escenario como si el mod no estuviera
function volverA2D() {
	var placa = '?';
	try { placa = FoxRenderer.glDeviceName + ' (GLSL ' + FoxRenderer.getGLSLVersion() + ')'; } catch (e:Dynamic) {}
	var motivo = FoxLog.lastLog == null || FoxLog.lastLog.indexOf('Error') < 0 ? '' : FoxLog.lastLog;
	if (motivo.length > 300) motivo = motivo.substr(0, 300) + '...';
	game.remove(escena, true);
	escena.destroy();
	escena = null;
	lluvia = null;
	gotas = null;
	cielos = [];
	devolverEscenario();
	debugPrint('Placa: ' + placa + '. ' + cuantoSeVe + '. ' + motivo, 0xFFFFFF00);
	debugPrint('Weekend 1 en 3D: tu placa de video no pudo dibujar la calle en 3D, así que queda la de siempre. (Con una captura de esto se puede arreglar.)', 0xFFFFFF00);
}

var saltito = 0.0;
function moverClima(elapsed, x, fuerza) {
	for (cielo in cielos) cielo.angleY += elapsed * 0.7;
	if (lluvia != null) {
		lluvia.x = x;
		lluvia.y = -((tiempo * 21) % 14);
		colorear(lluvia, null, 1, 1, 1, fuerza);
	}
	if (gotas != null) {
		saltito += elapsed;
		if (saltito > 0.07) {
			saltito = 0;
			gotas.x = x * 0.5 + FlxG.random.float(-3, 3);
			gotas.z = FlxG.random.float(-1.2, 1.2);
			colorear(gotas, null, 1, 1, 1, fuerza);
		}
	}
}

// ===================== la pelea =====================

var materiales = [];   // los de la calle, para oscurecerla y para la luz de los rayos
var materialesCielo = [];
var rayos = [];
var rayoViejo = false;
var luzRayo = 0.0;
var luzCielo = 0.0;
var golpe = 0.0;
var OSCURO = [0.50, 0.56, 0.62];
var sacados = [];      // los fondos de siempre, y en qué lugar estaba cada uno

function onCreate() {
	etapa = game.stages != null ? game.stages[0] : null;
	if (etapa == null || etapa.abot == null) return; // el escenario es de otro mod
	leerOpciones();
	if (!armarCalle('phillyBlazin/skyBlur', '2C3236', 6, 120, 1.5)) return;

	// Los fondos de siempre son todo lo que está atrás del ABot. (El destello blanco de los rayos se queda.)
	var hasta = game.members.indexOf(etapa.abot);
	for (i in 1...hasta) {
		var fondo = game.members[i];
		if (fondo != null && fondo != etapa.additionalLighten) sacados.push({fondo: fondo, lugar: i - 1}); // (-1: el de la escena)
	}
	for (cosa in sacados) game.remove(cosa.fondo, true);

	// Un auto espera con las luces prendidas a que cambie el semáforo
	var cosas = ['calle', 'calleReflejo', 'piso', 'semaforo', 'semaforoReflejo', 'auto', 'autoReflejo'];
	modelo('semaforo', 'weekend1/semaforo');
	reflejo('semaforo', 'weekend1/semaforo');
	if (opcion('autos', true) == true) for (auto in [modelo('auto', 'weekend1/auto2'), reflejo('auto', 'weekend1/auto2')]) if (auto != null) {
		set3DPosition(auto, 12.66, 0, -10.98);
		auto.angleY = -111.0;
	}
	for (semaforo in [getVar('semaforo'), getVar('semaforoReflejo')]) {
		colorear(semaforo, 'rojo', 1, 0.22, 0.16, 1);
		colorear(semaforo, 'amarillo', 0.12, 0.09, 0.03, 1);
		colorear(semaforo, 'verde', 0.03, 0.11, 0.06, 1);
		colorear(semaforo, 'luz_rojo', 0.9, 0.2, 0.14, 1);
		colorear(semaforo, 'luz_amarillo', 0, 0, 0, 1);
		colorear(semaforo, 'luz_verde', 0, 0, 0, 1);
	}
	var deLuz = ['rojo', 'amarillo', 'verde', 'luz_rojo', 'luz_amarillo', 'luz_verde'];
	for (cosa in cosas) partes(getVar(cosa), function(parte) {
		if (!deLuz.contains(parte.name)) for (malla in parte.meshes) materiales.push({material: malla.material, brilla: parte.name == 'brillo'});
	});
	for (cielo in cielos) partes(cielo, function(parte) for (malla in parte.meshes) materialesCielo.push(malla.material));
	if (etapa.lightning != null) for (i in 1...3) {
		var rayo = modelo('rayo' + i, 'weekend1/rayo' + i);
		rayo.visible = false;
		rayos.push(rayo);
	}
	if (!reflejos) materiales.push({material: getVar('fondoDelPiso').meshes[0].material, brilla: false, base: 0.3});
	iluminar();

	// Fuera de foco, como en el original (si están prendidos los shaders)
	if (ClientPrefs.data.shaders && opcion('desenfoque', true) == true) {
		var borroso = game.createRuntimeShader('desenfoque3D');
		if (borroso != null) {
			borroso.setFloatArray('paso', [1 / escena.frameWidth, 1 / escena.frameHeight]);
			borroso.setFloat('radio', escena.frameHeight / 480 * 2.6);
			escena.shader = borroso;
		}
	}
}

// (Si la placa de video no pudo con el 3D)
function devolverEscenario() {
	for (cosa in sacados) game.insert(cosa.lugar, cosa.fondo);
	materiales = [];
	materialesCielo = [];
	rayos = [];
}

function acomodar() {
	var camara = FlxG.camera;
	var zoom = (camara.zoom > 0.05 ? camara.zoom : 0.05) / 0.75;
	var giro = 24.0;
	var alto = 1.55;
	if (mueve) {
		giro += Math.sin(tiempo * 0.13) * 13;
		alto += Math.sin(tiempo * 0.19) * 0.35;
	}
	// da vueltas alrededor de un punto un poco más atrás de la pelea; con cada golpe se acerca
	var lejos = 9.2 - golpe * 0.35;
	var rad = giro * Math.PI / 180;
	ojo.x = 1.0 - lejos * Math.sin(rad);
	ojo.y = alto;
	ojo.z = -2.4 + lejos * Math.cos(rad);
	ojo.angleY = -giro;
	ojo.angleZ = mueve ? Math.sin(tiempo * 0.23) * 0.8 : 0;
	ojo.fov = 2 * Math.atan(Math.tan(27 * Math.PI / 180) / zoom) * 180 / Math.PI;
	ojo.projectionOrigin.y = 0.10;
}

function onUpdatePost(elapsed) {
	if (escena == null) return;
	if (seVe < 0) {
		volverA2D();
		return;
	}
	tiempo += elapsed;
	golpe *= Math.exp(-elapsed * 5);
	moverClima(elapsed, ojo.x * 0.6, 1);

	var hayRayo = etapa.lightning != null && etapa.lightning.visible;
	if (hayRayo && !rayoViejo) caer();
	rayoViejo = hayRayo;
	if (luzCielo > 0.002) {
		luzRayo *= Math.exp(-elapsed * 5.5);
		luzCielo *= Math.exp(-elapsed * 2.6);
		iluminar();
	}
}

// Un rayo: el escenario ya hizo sonar el trueno
function caer() {
	luzRayo = 1;
	luzCielo = 1;
	for (rayo in rayos) rayo.visible = false;
	var rayo = rayos[FlxG.random.int(0, rayos.length - 1)];
	var hacia = (ojo.angleY + FlxG.random.float(-24, 24)) * Math.PI / 180;
	set3DPosition(rayo, ojo.x - Math.sin(hacia) * 130, 0, ojo.z - Math.cos(hacia) * 130);
	rayo.setScale(1.5, 1.5, 1);
	rayo.angleY = ojo.angleY;
	rayo.visible = true;
}

function iluminar() {
	for (cosa in materiales) {
		var k = cosa.brilla ? 0.75 : 1.0;
		var luz = cosa.brilla ? 0.0 : luzRayo;
		if (cosa.base != null) { // un color liso
			k *= cosa.base;
			luz *= cosa.base;
		}
		cosa.material.params.set('color', [OSCURO[0] * k + luz * 0.62, OSCURO[1] * k + luz * 0.70, OSCURO[2] * k + luz * 0.82, 1]);
	}
	for (material in materialesCielo) material.params.set('color', [0.62 + luzCielo * 1.1, 0.68 + luzCielo * 1.15, 0.74 + luzCielo * 1.25, 1]);
	for (rayo in rayos) if (rayo.visible) {
		var a = FlxMath.bound(luzRayo * 1.6 - (luzRayo < 0.75 && luzRayo > 0.6 ? 0.7 : 0), 0, 1); // titila
		colorear(rayo, null, 1, 1, 1, a);
		if (luzRayo < 0.02) rayo.visible = false;
	}
}

function goodNoteHit(nota) golpe = 1;
function opponentNoteHit(nota) golpe = 1;
