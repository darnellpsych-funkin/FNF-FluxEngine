// prueba de JavaScript en una canción
import Nave, { sumarNave, contador } from 'lib/nave.js';

class Estrella extends FlxSprite {
	static creadas = 0;
	poder = { tipo: 'fuego', cuanto: 3 };
	#vueltas = 0;

	constructor(x, y, velocidad = 100) {
		super(x, y);
		this.velocidad = velocidad;
		Estrella.creadas++;
		this.makeGraphic(24, 24, FlxColor.YELLOW);
	}

	get vueltas() { return this.#vueltas; }

	update(elapsed) {
		super.update(elapsed);
		this.y += this.velocidad * elapsed;
		this.angle += this.poder.cuanto * 60 * elapsed;
		this.#vueltas++;
	}

	describir() { return `Estrella ${this.velocidad} ${this.poder.tipo}`; }
}

class Doble extends Estrella {
	extra = 5;
	constructor(x) { super(x, 40, 50); }
	describir() { return super.describir() + ` doble ${this.extra}`; }
}

const pasos = [];
let estrella, doble, nave;
let eventos = [];

export function onCreate() {
	setVar('js_create', true);
	setVar('js_texto', `Hola ${boyfriend.curCharacter}`.toUpperCase());
	setVar('js_song', songName + ' ' + downscroll + ' ' + screenWidth + ' ' + curBpm);
	setVar('js_lista', [...Array(5).keys()].filter(i => i % 2 === 0).map(i => i * i).join());
	const mapa = new Map([['a', 1], ['b', 2]]);
	let total = 0;
	for (const [clave, valor] of mapa) total += valor;
	setVar('js_mapa', total);
	const { x, ...resto } = { x: 1, y: 2, z: 3 };
	setVar('js_resto', JSON.stringify(resto) + (null ?? 'nada') + (undefined?.algo ?? '!'));
	try { throw new Error('uy'); } catch (e) { setVar('js_try', 'atajado ' + e.message); }
	setVar('js_regex', 'nota-12'.replace(/(\w+)-(\d+)/, '$2 $1'));
	setVar('js_this', typeof game + ' ' + (game === PlayState.instance) + ' ' + (bf === boyfriend));
}

export function onCreatePost() {
	estrella = add(new Estrella(300, 20)) || estrella;
	setVar('js_creada', String(estrella instanceof Estrella) + ' ' + (estrella instanceof FlxSprite));
	estrella.cameras = [camHUD];
	doble = new Doble(380);
	doble.cameras = [camHUD];
	doble.color = 0xFF00FFFF;
	add(doble);
	setVar('js_describir', estrella.describir() + ' | ' + doble.describir() + ' | ' + Estrella.creadas);
	nave = new Nave(600, 200);
	nave.cameras = [camHUD];
	add(nave);
	nave.volar(50);
	setVar('js_nave', nave.y + ' ' + sumarNave(2) + ' ' + contador);

	makeLuaText('jsTexto', 'JavaScript', 400, 20, 200);
	addLuaText('jsTexto');
	setVar('js_luatext', jsTexto.text);

	FlxTween.tween(estrella, { x: 500 }, 1, { ease: FlxEase.quadOut, onComplete: () => setVar('js_tween', Math.round(estrella.x)) });
	new FlxTimer().start(0.5, () => setVar('js_timer', true));
	new FlxTimer().start(0.2, () => { noExisteEsto(); });
	setTimeout(() => eventos.push('timeout'), 300);
	const id = setInterval(() => { eventos.push('i'); if (eventos.filter(e => e === 'i').length === 3) clearInterval(id); }, 200);
	health = 1.4;
	health += 0.1;
	setVar('js_health', health);
	const grupo = new FlxSpriteGroup(5, 5);
	grupo.add(new FlxSprite(1, 1));
	setVar('js_grupo', grupo.length + ' ' + grupo.members[0].x);
	secuencia();
}

async function secuencia() {
	await wait(0.4);
	eventos.push('wait');
	await waitBeat(2);
	eventos.push('beat');
	await Promise.all([wait(0.1), waitStep(3)]);
	setVar('js_async', eventos.join());
	throw new Error('desde async');
}

on('beatHit', beat => { if (beat === 4) setVar('js_on', 'beat ' + beat); });
export const onBeatHit = beat => { pasos.push(beat); };
export function goodNoteHit(nota) { setVar('js_nota', nota.noteData + ' ' + (nota instanceof Note)); }
export function onSongStart() { setVar('js_songstart', true); }
export function leer() { return [pasos.length > 3, estrella.y > 40, estrella.vueltas > 10, estrella.angle > 10, nave.x > 610, unspawnNotes.length > 0]; }
