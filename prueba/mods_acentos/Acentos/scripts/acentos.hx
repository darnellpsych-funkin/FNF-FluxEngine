function onCreatePost() {
	var lugar = 40;
	for (nombre in ['sinacento', 'conacento']) {
		var cuadro = new FlxSprite(lugar, 560).makeGraphic(150, 100, 0xFFFFFFFF);
		cuadro.cameras = [game.camHUD];
		var pintura = game.createRuntimeShader(nombre);
		trace('[prueba] shader ' + nombre + ': ' + (pintura != null));
		cuadro.shader = pintura;
		game.add(cuadro);
		lugar += 200;
	}
}
