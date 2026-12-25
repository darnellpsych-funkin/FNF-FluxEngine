// Ejemplo de JavaScript (.js).
// Ponlo en mods/TuMod/scripts/ (todas las canciones) o en mods/TuMod/data/<canción>/
import { azar } from 'lib/utiles.js'; // scripts/lib/utiles.js

// una clase del script, que hereda de una del juego
class Globo extends FlxSprite {
	#altura = 0;

	constructor(x) {
		super(x, 720);
		this.velocidad = azar(80, 160);
		this.makeGraphic(40, 50, FlxColor.fromHSB(azar(0, 360), 0.8, 1));
	}

	update(elapsed) {
		super.update(elapsed);
		this.#altura += this.velocidad * elapsed;
		this.y = 720 - this.#altura;
		this.x += Math.sin(this.#altura / 40);
		if (this.y < -60) this.kill();
	}
}

const poner = x => {
	const globo = new Globo(x);
	globo.cameras = [camHUD];
	add(globo);
	return globo;
};

// con async se puede esperar sin detener el juego
export async function onSongStart() {
	makeLuaText('cartel', '¡Ya!', 1280, 0, 300);
	setTextSize('cartel', 64);
	addLuaText('cartel');
	await wait(1);        // segundos
	cartel.text = 'Globos en 8 beats';
	await waitBeat(8);
	cartel.visible = false;
	for (const x of [200, 600, 1000]) {
		poner(x);
		await waitStep(2);
	}
}

// varias funciones para el mismo evento
on('beatHit', beat => {
	if (beat % 16 === 0) poner(azar(0, 1200));
});

let racha = 0;
export function goodNoteHit(nota) {
	racha++;
	if (racha === 50) {
		health = 2; // los campos del juego se cambian sin game.
		console.log(`¡Racha de ${racha}!`, { nota: nota.noteData, tipo: nota.noteType || 'normal' });
	}
}
export const noteMiss = () => { racha = 0; };
