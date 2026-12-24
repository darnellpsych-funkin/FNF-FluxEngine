// El 3D de Codename Engine y T-Bar Engine (Flx3D, con las clases de Away3D), que en Flux anda encima de FoxLite.
// Se guarda como mods/MiMod/data/<canción>/flx3d.hx y no necesita ningún archivo.
import flx3d.Flx3DView;
import away3d.entities.Mesh;
import away3d.lights.DirectionalLight;
import away3d.materials.ColorMaterial;
import away3d.materials.lightpickers.StaticLightPicker;
import away3d.primitives.CubeGeometry;
import away3d.primitives.PlaneGeometry;
import openfl.geom.Vector3D;

var vista;
var cubo;

function onCreate()
{
	vista = new Flx3DView(0, 0, 1280, 720);
	vista.antialiasing = true;
	vista.cameras = [game.camOther]; // adelante de todo, sin moverse con la cámara
	add(vista);

	// Sin un lightPicker, los colores se ven tal cual. Con uno, le llega la luz.
	var luz = new DirectionalLight(0.5, -1, 1);
	luz.ambient = 0.4;
	vista.addChild(luz);
	var conLuz = new StaticLightPicker([luz]);

	var piso = new Mesh(new PlaneGeometry(700, 700), new ColorMaterial(0x3A5A40, 0.8));
	piso.y = -160;
	vista.addChild(piso);

	cubo = new Mesh(new CubeGeometry(160, 160, 160), new ColorMaterial(0xFF6B6B));
	cubo.material.lightPicker = conLuz;
	vista.addChild(cubo);

	// Un modelo del mod (models/isla.obj, .glb o .gltf):
	// vista.addModel(Paths.obj('isla'), function(event) { event.asset.scale(100); }, Paths.image('isla'));

	vista.view.camera.position = new Vector3D(0, 250, -900);
	vista.view.camera.lookAt(new Vector3D(0, 0, 0));
}

function onUpdate(elapsed)
{
	cubo.rotationY += 60 * elapsed;
}

function onBeatHit()
{
	cubo.y = 60;
	FlxTween.cancelTweensOf(cubo);
	FlxTween.tween(cubo, {y: 0}, 0.3, {ease: FlxEase.quadIn});
}
