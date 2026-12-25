/**
 * Philly Streets en 3D (Darnell, Lit Up, 2hot), con FoxLite.
 *
 * El escenario original no se cambia: sigue andando con sus mecánicas (la lata, la pistola, Nene con el cuchillo, las
 * cinemáticas, la lluvia). Solo se esconden sus imágenes de fondo, y atrás de los personajes va esta escena 3D.
 *
 * Una unidad de la escena son 100 píxeles del juego, y el plano z = 0 es donde están parados los personajes.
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

// ===================== la calle =====================

// Los caminos (los hace el programa que arma los modelos): x, z cada un metro, y el de la autopista x, y, z cada dos
var LLEGAN = [36.31, -72.59, 35.95, -71.66, 35.59, -70.73, 35.24, -69.79, 34.88, -68.86, 34.52, -67.92, 34.16, -66.99, 33.8, -66.06, 33.44, -65.12, 33.09, -64.19, 32.73, -63.26, 32.37, -62.32, 32.01, -61.39, 31.65, -60.46, 31.29, -59.52, 30.94, -58.59, 30.58, -57.66, 30.22, -56.72, 29.86, -55.79, 29.5, -54.85, 29.14, -53.92, 28.79, -52.99, 28.43, -52.05, 28.07, -51.12, 27.71, -50.19, 27.35, -49.25, 26.99, -48.32, 26.64, -47.39, 26.28, -46.45, 25.92, -45.52, 25.56, -44.59, 25.2, -43.65, 24.84, -42.72, 24.49, -41.78, 24.13, -40.85, 23.77, -39.92, 23.41, -38.98, 23.05, -38.05, 22.69, -37.12, 22.33, -36.18, 21.98, -35.25, 21.62, -34.32, 21.26, -33.38, 20.9, -32.45, 20.54, -31.52, 20.18, -30.58, 19.83, -29.65, 19.47, -28.71, 19.11, -27.78, 18.75, -26.85, 18.39, -25.91, 18.03, -24.98, 17.68, -24.05, 17.32, -23.11, 16.96, -22.18, 16.6, -21.25, 16.24, -20.31, 15.88, -19.38, 15.53, -18.45, 15.17, -17.51, 14.81, -16.58, 14.45, -15.64, 14.09, -14.71, 13.73, -13.78, 13.38, -12.84, 13.02, -11.91, 12.66, -10.98, 12.3, -10.04, 11.92, -9.12, 11.52, -8.2, 11.23, -7.25, 11.01, -6.27, 10.84, -5.29, 10.74, -4.29, 10.75, -3.29, 10.9, -2.3, 11.14, -1.33, 11.48, -0.39, 11.92, 0.5, 12.52, 1.31, 13.29, 1.93, 14.18, 2.38, 15.13, 2.7, 16.1, 2.96, 17.07, 3.19, 18.04, 3.43, 19.02, 3.63, 20.01, 3.79, 21, 3.93, 21.99, 4.04, 22.99, 4.14, 23.98, 4.22, 24.98, 4.3, 25.98, 4.36, 26.98, 4.39, 27.98, 4.41, 28.98, 4.42, 29.98, 4.41, 30.98, 4.4, 31.98, 4.4, 32.98, 4.39, 33.98, 4.4];
var SE_VAN = [34, 1.3, 33, 1.33, 32, 1.37, 31, 1.41, 30, 1.44, 29, 1.48, 28, 1.51, 27, 1.54, 26, 1.57, 25.01, 1.6, 24.01, 1.65, 23.01, 1.72, 22.01, 1.8, 21.01, 1.87, 20.01, 1.87, 19.02, 1.78, 18.05, 1.56, 17.09, 1.26, 16.17, 0.88, 15.33, 0.34, 14.76, -0.46, 14.73, -1.46, 14.97, -2.42, 15.3, -3.37, 15.64, -4.31, 15.94, -5.26, 16.28, -6.2, 16.66, -7.13, 17.04, -8.05, 17.41, -8.98, 17.77, -9.92, 18.13, -10.85, 18.48, -11.78, 18.84, -12.72, 19.2, -13.65, 19.56, -14.58, 19.92, -15.52, 20.28, -16.45, 20.64, -17.38, 20.99, -18.32, 21.35, -19.25, 21.71, -20.19, 22.07, -21.12, 22.43, -22.05, 22.79, -22.99, 23.14, -23.92, 23.5, -24.85, 23.86, -25.79, 24.22, -26.72, 24.58, -27.65, 24.94, -28.59, 25.29, -29.52, 25.65, -30.45, 26.01, -31.39, 26.37, -32.32, 26.73, -33.26, 27.09, -34.19, 27.44, -35.12, 27.8, -36.06, 28.16, -36.99, 28.52, -37.92, 28.88, -38.86, 29.24, -39.79, 29.59, -40.72, 29.95, -41.66, 30.31, -42.59, 30.67, -43.52, 31.03, -44.46, 31.39, -45.39, 31.74, -46.33, 32.1, -47.26, 32.46, -48.19, 32.82, -49.13, 33.18, -50.06, 33.54, -50.99, 33.89, -51.93, 34.25, -52.86, 34.61, -53.79, 34.97, -54.73, 35.33, -55.66, 35.69, -56.6, 36.04, -57.53, 36.4, -58.46, 36.76, -59.4, 37.12, -60.33, 37.48, -61.26, 37.84, -62.2, 38.2, -63.13, 38.55, -64.06, 38.91, -65, 39.27, -65.93, 39.63, -66.86, 39.99, -67.8, 40.35, -68.73, 40.7, -69.67, 41.06, -70.6];
var AUTOPISTA = [-84, 10.2, -58, -82.2, 10.2, -57.1, -80.5, 10.2, -56.1, -78.7, 10.2, -55.1, -77, 10.2, -54.2, -75.2, 10.1, -53.2, -73.5, 10.1, -52.2, -71.7, 10.1, -51.2, -70, 10.1, -50.3, -68.2, 10.1, -49.3, -66.5, 10.1, -48.3, -64.7, 10.1, -47.4, -63, 10.1, -46.4, -61.2, 10.1, -45.5, -59.4, 10, -44.6, -57.6, 10, -43.7, -55.8, 10, -42.8, -54, 10, -41.9, -52.2, 10, -41.1, -50.4, 10, -40.3, -48.6, 10, -39.5, -46.7, 10, -38.8, -44.8, 10, -38, -43, 10, -37.3, -41.1, 9.9, -36.6, -39.2, 9.9, -35.9, -37.3, 9.9, -35.3, -35.4, 9.9, -34.7, -33.5, 9.9, -34.1, -31.6, 9.9, -33.5, -29.7, 9.9, -32.9, -27.7, 9.9, -32.4, -25.8, 9.9, -31.9, -23.9, 9.9, -31.5, -21.9, 9.9, -31, -19.9, 9.9, -30.6, -18, 9.9, -30.3, -16, 9.9, -30, -14, 9.9, -29.7, -12, 9.9, -29.4, -10.1, 10, -29.2, -8.1, 10, -29, -6.1, 10, -28.8, -4.1, 10, -28.7, -2.1, 10, -28.6, -0.1, 10.1, -28.5, 1.9, 10.1, -28.5, 3.9, 10.1, -28.5, 5.9, 10.2, -28.5, 7.9, 10.2, -28.5, 9.9, 10.3, -28.6, 11.9, 10.3, -28.7, 13.9, 10.4, -28.8, 15.9, 10.4, -29, 17.9, 10.5, -29.2, 19.9, 10.5, -29.6, 21.8, 10.6, -29.9, 23.8, 10.6, -30.4, 25.7, 10.7, -30.9, 27.6, 10.7, -31.5, 29.5, 10.8, -32.2, 31.4, 10.9, -32.9, 33.2, 10.9, -33.6, 35, 11, -34.4, 36.8, 11, -35.3, 38.6, 11.1, -36.2, 40.4, 11.1, -37.1, 42.1, 11.2, -38.1, 43.9, 11.2, -39.1, 45.6, 11.3, -40.1, 47.3, 11.3, -41.2, 48.9, 11.4, -42.3, 50.6, 11.4, -43.4, 52.2, 11.5, -44.6, 53.8, 11.5, -45.8, 55.4, 11.5, -47, 57, 11.6, -48.2, 58.6, 11.6, -49.5, 60.1, 11.6, -50.7, 61.6, 11.7, -52, 63.2, 11.7, -53.3, 64.7, 11.7, -54.6, 66.2, 11.8, -55.9, 67.7, 11.8, -57.2, 69.2, 11.8, -58.5, 70.7, 11.8, -59.8, 72.3, 11.9, -61.1, 73.8, 11.9, -62.4, 75.3, 11.9, -63.7, 76.8, 12, -65];
var FRENAN_EN = 67; // dónde paran con el semáforo en rojo

var tinte = null;      // un fondo escondido: de ahí sale cuánto se oscurece la calle con el disparo
var semaforo = null;
var luzVieja = -1;
var rojo = false;
var amarillo = 0.0;
var grua = null;
var autos = [];
var libres = [];
var autitos = [];
var humos = [];
var hayAutos = true;
var latido = 0.0;
var refBF = null;
var refDad = null;
var deQuienBF = null;
var deQuienDad = null;
var brilloCalle = [];
var fuerzaLluvia = 0.4;
var escondidos = [];   // los fondos de siempre
var alejados = [];     // lo que se mueve distinto con la cámara, y cómo se movía antes

function onCreate() {
	etapa = game.stages != null ? game.stages[0] : null;
	if (etapa == null || etapa.darkenable == null) return; // el escenario es de otro mod
	leerOpciones();
	hayAutos = opcion('autos', true) == true;
	if (!armarCalle('phillyStreets/phillySkybox', '6A7171', 14, 140, 1)) return;

	for (fondo in etapa.darkenable) {
		if (fondo == etapa.picoFade) continue;
		if (tinte == null) tinte = fondo;
		if (fondo.visible) escondidos.push(fondo);
		fondo.visible = false;
	}

	partes(getVar('calle'), function(parte) if (parte.name == 'brillo') brilloCalle.push(parte.meshes[0].material));

	semaforo = modelo('semaforo', 'weekend1/semaforo');
	reflejo('semaforo', 'weekend1/semaforo');
	grua = modelo('grua', 'weekend1/grua');
	set3DPosition(grua, -9.5, 27, -45);

	if (hayAutos) {
		for (i in 1...5) {
			var auto = {modelo: modelo('auto' + i, 'weekend1/auto' + i), reflejo: reflejo('auto' + i, 'weekend1/auto' + i), camino: null, avance: 0.0, velocidad: 0.0, crucero: 15.0};
			mostrar(auto, false);
			libres.push(auto);
		}
		if (calidad != 'Baja') for (i in 0...5) {
			autitos.push({modelo: modelo('autito' + i, 'weekend1/autito'), avance: i * 0.21 + FlxG.random.float(0, 0.1), velocidad: FlxG.random.float(15, 21), ida: i % 2 == 0});
		}
	}
	if (calidad != 'Baja') {
		for (lugar in [[2.9, 1.3], [-3.2, -1.1], [12.4, -14.0]]) for (i in 0...2) {
			var humo = modelo('humo' + humos.length, 'weekend1/vapor');
			humos.push({modelo: humo, x: lugar[0], z: lugar[1], fase: i * 0.5 + FlxG.random.float(0, 0.2)});
		}
	}
	pintarSemaforo();
}

function onCreatePost() {
	if (escena == null) return;

	// Nene y el ABot están en la vereda, más atrás que los demás: se mueven un poco menos con la cámara
	alejar(game.gfGroup, 0.74, true);
	if (etapa.abot != null) alejar(etapa.abot, 0.74, false);

	if (calidad != 'Baja') {
		sombra('sombraDad', game.dad, 2.6, -0.5);
		sombra('sombraBF', game.boyfriend, 2.5, 0.05);
		var nene = modelo('sombraNene', 'weekend1/sombra');
		set3DPosition(nene, 2.2, 0.262, -3.5);
		nene.setScale(5.4, 1, 2.4);
	}
	reflejar();
}

// (Si la placa de video no pudo con el 3D)
function devolverEscenario() {
	for (fondo in escondidos) fondo.visible = true;
	for (cosa in alejados.copy()) alejar(cosa.grupo, cosa.antes, cosa.esLaChica);
}

// Pone un grupo a otra distancia sin que se note con la cámara en el medio de la calle
function alejar(grupo, cuanto, esLaChica) {
	if (grupo == null) return;
	var antes = grupo.scrollFactor.x;
	alejados.push({grupo: grupo, antes: antes, esLaChica: esLaChica});
	grupo.scrollFactor.set(cuanto, cuanto);
	var dx = 945 * (cuanto - antes);
	var dy = 507 * (cuanto - antes);
	grupo.x += dx;
	grupo.y += dy;
	if (esLaChica && game.girlfriendCameraOffset != null) {
		game.girlfriendCameraOffset[0] -= dx;
		game.girlfriendCameraOffset[1] -= dy;
	}
}

function sombra(nombre, quien, ancho, z) {
	if (quien == null) return;
	var mancha = modelo(nombre, 'weekend1/sombra');
	set3DPosition(mancha, (quien.x + quien.width / 2 - 1400) / 100, 0.02, z);
	mancha.setScale(ancho, 1, 2.2);
}

// Los personajes también se ven en el piso mojado
function reflejar() {
	if (!reflejos) return;
	if (deQuienBF != game.boyfriend) {
		deQuienBF = game.boyfriend;
		if (refBF != null) escena.remove(refBF);
		refBF = reflejoDe('bfReflejo', deQuienBF);
	}
	if (deQuienDad != game.dad) {
		deQuienDad = game.dad;
		if (refDad != null) escena.remove(refDad);
		refDad = reflejoDe('dadReflejo', deQuienDad);
	}
}

function reflejoDe(nombre, quien) {
	if (quien == null || quien.isAnimateAtlas) return null; // (los atlas de Adobe Animate todavía no se pueden)
	var x = (quien.x - quien.offset.x + quien.frameWidth / 2 - 1400) / 100;
	var y = (1200 - (quien.y - quien.offset.y + quien.frameHeight)) / 100;
	var dibujo = make3DSprite(nombre, escena, quien, null, x, y, 0, false); // (desde los pies para abajo)
	if (dibujo == null) return null;
	dibujo.setScale(1, -1, 1);
	dibujo.material.shader = pintura(['CORTE', 'FOG']);
	dibujo.material.renderPriority = 3;
	dibujo.material.depthWrite = false;
	return dibujo;
}

function onEvent(nombre, valor1, valor2, cuando) {
	if (escena != null && nombre == 'Change Character') reflejar();
}

// La cámara 3D copia a la del juego: lo que está en z = 0 queda justo donde lo dibuja Flixel
function acomodar() {
	var camara = FlxG.camera;
	var zoom = camara.zoom > 0.05 ? camara.zoom : 0.05;
	var cx = camara.scroll.x + camara.width / 2;
	var cy = camara.scroll.y + camara.height / 2;
	var lejos = 10.03 * Math.sqrt(0.77 / zoom);
	var giro = 0.0;
	if (mueve) giro = (FlxMath.bound((cx - 1391) / 300, -1.4, 1.4) * 1.5 + Math.sin(tiempo * 0.31) * 0.6) * Math.PI / 180;
	var alto = 3.6 / zoom;
	ojo.x = (cx - 1400) / 100 + lejos * Math.sin(giro);
	ojo.y = (1200 - cy) / 100 + 0.88;
	ojo.z = lejos * Math.cos(giro);
	ojo.angleY = giro * 180 / Math.PI;
	ojo.fov = 2 * Math.atan(alto / lejos) * 180 / Math.PI;
	ojo.projectionOrigin.y = -(0.88 / alto) / (2 * 16 / 9);
}

function onUpdatePost(elapsed) {
	if (escena == null) return;
	if (seVe < 0) {
		volverA2D();
		return;
	}
	tiempo += elapsed;
	if (tinte != null) escena.color = tinte.color;

	if (etapa.rainShader != null) fuerzaLluvia = FlxMath.bound(0.3 + etapa.rainShader.intensity * 1.8, 0.3, 1);
	moverClima(elapsed, ojo.x, fuerzaLluvia);

	// las luces laten con la música
	latido *= Math.exp(-elapsed * 6);
	var luz = 0.9 + latido * 0.35;
	for (material in brilloCalle) material.params.set('color', [luz, luz, luz, 1]);

	if (grua != null) grua.angleY = 160 + Math.sin(tiempo * 0.06) * 55;

	if (etapa.lightsStop != rojo) {
		rojo = etapa.lightsStop;
		if (rojo) amarillo = 1.1;
	}
	if (amarillo > 0) amarillo -= elapsed;
	pintarSemaforo();

	for (auto in autos.copy()) manejar(auto, elapsed);
	for (auto in autitos) {
		auto.avance += elapsed * auto.velocidad / (AUTOPISTA.length / 3 * 2);
		if (auto.avance > 1) auto.avance -= 1;
		ponerEnAutopista(auto);
	}

	for (humo in humos) {
		var p = (tiempo * 0.23 + humo.fase) % 1;
		var grande = 0.35 + p * 1.5;
		set3DPosition(humo.modelo, humo.x + p * 0.7 + Math.sin(tiempo + humo.fase * 9) * 0.08, 0.15 + p * 2.4, humo.z);
		humo.modelo.setScale(grande, grande * 1.25, 1);
		colorear(humo.modelo, null, 1, 1, 1, 0.34 * Math.sin(p * Math.PI));
	}
}

function pintarSemaforo() {
	var cual = rojo ? (amarillo > 0 ? 1 : 0) : 2;
	if (cual == luzVieja || semaforo == null) return;
	luzVieja = cual;
	var colores = [[1.0, 0.22, 0.16], [1.0, 0.78, 0.2], [0.25, 0.95, 0.5]];
	var nombres = ['rojo', 'amarillo', 'verde'];
	for (cosa in [semaforo, getVar('semaforoReflejo')]) for (i in 0...3) {
		var k = i == cual ? 1.0 : 0.16;
		var c = colores[i];
		colorear(cosa, nombres[i], c[0] * k, c[1] * k, c[2] * k, 1);
		k = i == cual ? 1.0 : 0.0;
		colorear(cosa, 'luz_' + nombres[i], c[0] * k, c[1] * k, c[2] * k, 1);
	}
}

// ===================== autos =====================

function mostrar(auto, si) {
	auto.modelo.visible = si;
	if (auto.reflejo != null) auto.reflejo.visible = si;
}

function onBeatHit() {
	if (escena == null) return;
	latido = 1;
	if (!hayAutos || libres.length < 1) return;
	if (FlxG.random.bool(22) && !ocupado(LLEGAN)) salir(LLEGAN);
	else if (FlxG.random.bool(16) && !rojo && !ocupado(SE_VAN)) salir(SE_VAN);
}

function ocupado(camino) {
	for (auto in autos) if (auto.camino == camino) return true;
	return false;
}

function salir(camino) {
	if (libres.length < 1) return;
	var auto = libres[FlxG.random.int(0, libres.length - 1)];
	libres.remove(auto);
	auto.camino = camino;
	auto.avance = 0;
	auto.crucero = FlxG.random.float(13, 19);
	auto.velocidad = auto.crucero;
	autos.push(auto);
	mostrar(auto, true);
	manejar(auto, 0);
}

function manejar(auto, elapsed) {
	var fin = auto.camino.length / 2 - 2;
	var quiere = auto.crucero;
	if (auto.camino == LLEGAN) {
		var falta = FRENAN_EN - auto.avance;
		if (rojo && falta > -0.3) quiere = Math.min(quiere, Math.sqrt(Math.max(0, 2 * 7.5 * (falta - 0.2)))); // frena de a poco
		if (falta < 9 && falta > -9) quiere = Math.min(quiere, 11); // dobla más despacio
	}
	else if (auto.avance < 16) quiere = Math.min(quiere, 9);
	var cambio = elapsed * (quiere < auto.velocidad ? 14 : 6);
	auto.velocidad += FlxMath.bound(quiere - auto.velocidad, -cambio, cambio);
	auto.avance += auto.velocidad * elapsed;
	if (auto.avance >= fin) {
		mostrar(auto, false);
		autos.remove(auto);
		libres.push(auto);
		return;
	}
	var i = Std.int(auto.avance);
	var t = auto.avance - i;
	var c = auto.camino;
	var dx = c[i * 2 + 2] - c[i * 2];
	var dz = c[i * 2 + 3] - c[i * 2 + 1];
	var dx2 = c[i * 2 + 4] - c[i * 2 + 2];
	var dz2 = c[i * 2 + 5] - c[i * 2 + 3];
	var x = c[i * 2] + dx * t;
	var z = c[i * 2 + 1] + dz * t;
	var giro = Math.atan2(-(dz + (dz2 - dz) * t), dx + (dx2 - dx) * t) * 180 / Math.PI;
	set3DPosition(auto.modelo, x, 0, z);
	auto.modelo.angleY = giro;
	if (auto.reflejo != null) {
		set3DPosition(auto.reflejo, x, 0, z);
		auto.reflejo.angleY = giro;
	}
}

function ponerEnAutopista(auto) {
	var cuantos = AUTOPISTA.length / 3 - 1;
	var p = (auto.ida ? auto.avance : 1 - auto.avance) * (cuantos - 0.001);
	var i = Std.int(p) * 3;
	var t = p - Std.int(p);
	var dx = AUTOPISTA[i + 3] - AUTOPISTA[i];
	var dy = AUTOPISTA[i + 4] - AUTOPISTA[i + 1];
	var dz = AUTOPISTA[i + 5] - AUTOPISTA[i + 2];
	var lado = auto.ida ? 0.85 : -0.85; // cada uno por su carril
	set3DPosition(auto.modelo, AUTOPISTA[i] + dx * t - dz * lado, AUTOPISTA[i + 1] + dy * t + 0.45, AUTOPISTA[i + 2] + dz * t + dx * lado);
	auto.modelo.angleY = Math.atan2(-dz, dx) * 180 / Math.PI + (auto.ida ? 0 : 180);
}
