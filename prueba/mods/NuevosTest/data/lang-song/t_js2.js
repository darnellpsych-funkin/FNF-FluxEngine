// sin import: un script normal
var veces = 0;
const util = require('lib/util');
setVar('js2_require', util.doble(4) + util.nombre);

function onUpdate(elapsed) {
	veces++;
	if (veces === 5) setVar('js2_veces', veces);
	const nulo = null;
	if (veces > 20 && veces < 40) nulo.z = 3;
}

function onTweenCompleted(tag) { setVar('js2_tweenCompleted', tag); }
function onTimerCompleted(tag, loops, left) { setVar('js2_timerCompleted', tag + loops + left); }

function onCreatePost() {
	makeLuaSprite('jsCuadro', 'cuadro', 700, 100);
	setObjectCamera('jsCuadro', 'hud');
	addLuaSprite('jsCuadro', true);
	doTweenAngle('jsGiro', 'jsCuadro', 90, 0.5, 'linear');
	runTimer('jsReloj', 0.3, 2);
	jsCuadro.alpha = 0.5;
	setVar('js2_cuadro', getProperty('jsCuadro.alpha') + ' ' + jsCuadro.width);
	setVar('js2_notas', [...strumLineNotes].length + ' ' + strumLineNotes.members.length);
	setVar('js2_claves', Object.keys({ a: 1, b: 2 }).join() + ' ' + ('alpha' in jsCuadro) + ' ' + ('nada' in jsCuadro));
	jsCuadro.miDato = [1, 2];
	jsCuadro.miDato.push(3);
	setVar('js2_dato', jsCuadro.miDato.length);
	setVar('js2_error', (() => { try { jsCuadro.noTiene(); } catch (e) { return e.name; } })());
	makeSprit(1);
}
