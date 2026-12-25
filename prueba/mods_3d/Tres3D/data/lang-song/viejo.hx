import foxlite.FoxShader;
function onSongStart() {
	getVar('viejo').meshes[0].material.shader = FoxShader.fromAsset('viejo');
	getVar('malo').meshes[0].material.shader = FoxShader.fromAsset('malo');
	var cuenta = 0;
	for (i in 0...5) cuenta++;
	trace('[prueba] cuenta ' + cuenta);
}
