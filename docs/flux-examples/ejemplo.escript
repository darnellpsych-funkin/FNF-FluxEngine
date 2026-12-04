// EScript (.escript): el lenguaje de Claudius Jähn (https://github.com/EScript).
// Va en mods/TuMod/scripts/ o en mods/TuMod/data/<canción>/, como un .lua o un .hx.
// (Un .escriptg en mods/TuMod/scripts/ es un script global.)
//
// EScript no tiene closures: las variables "var" de acá arriba NO se ven dentro de las
// funciones. Lo que comparten las funciones va en "static" (o en GLOBALS).

static notas = 0;
static texto = new FlxText(20, 120, 0, "", 24); // las clases de Haxe se crean con new

// Un tipo propio (como una clase), con constructor
static Racha = new Type;
Racha.nombre := "";
Racha._constructor ::= fn(combo){
	if(combo >= 100)
		this.nombre = "¡" + combo + " seguidas!";
	else if(combo >= 10)
		this.nombre = "" + combo + " seguidas"; // número + texto suma números: el texto va primero
};

// Las funciones que llama el juego van en GLOBALS (o en un "var" de arriba)
GLOBALS.onCreatePost := fn(){
	texto.camera = game.camHUD; // los campos del juego se cambian con =
	add(texto);
};

GLOBALS.goodNoteHit := fn(note){
	if(note.isSustainNote)
		return;
	notas++;
	texto.text = "Notas: " + notas + "  " + (new Racha(game.combo)).nombre;
};

GLOBALS.onBeatHit := fn(beat){
	if(beat % 4 == 0)
		game.camGame.zoom += 0.03;
};

GLOBALS.onSongStart := fn(){
	// los Map van al juego como objetos (sirven para los tweens)
	tween(texto, {"alpha" : 0.5}, 2);
	// y las funciones como callbacks
	timer(1, fn(t){ outln("pasó un segundo"); }, 1);
	foreach( [1,2,3].map(fn(i, x){ return x*x; }) as var x )
		outln(x);
};
