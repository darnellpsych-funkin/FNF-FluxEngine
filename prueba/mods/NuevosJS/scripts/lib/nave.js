export let contador = 0;
export const sumarNave = n => contador += n;
export default class Nave extends FlxSprite {
	constructor(x, y) {
		super(x, y);
		this.makeGraphic(40, 20, FlxColor.RED);
	}
	volar(cuanto) { this.y -= cuanto; }
	update(elapsed) {
		super.update(elapsed);
		this.x += 20 * elapsed;
	}
}
