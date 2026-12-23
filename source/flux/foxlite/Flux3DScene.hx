package flux.foxlite;

#if FEATURE_FOXLITE
import flixel.FlxCamera;
import foxlite.FoxCamera;
import foxlite.FoxScene;

/**
 * Flux: la escena 3D de `make3DScene`: un `FoxScene` con su cámara, que ocupa toda la pantalla aunque la cámara del
 * juego se mueva o haga zoom.
 *
 * Es un sprite, así que se usa como los demás (`addLuaSprite`, `alpha`, `cameras`, `shader`...).
 */
class Flux3DScene extends FoxScene
{
  /**
   * Los ojos de la escena (`setProperty('escena.view.x', 3)`).
   */
  public var view(default, null):FoxCamera;

  /**
   * Si ocupa toda la pantalla. Con `false` es un sprite común: se mueve y hace zoom con la cámara del juego.
   */
  public var fitScreen:Bool = true;

  /**
   * El cielo de `set3DSky`.
   */
  public var sky:Null<foxlite.sky.FoxPanoramaSky> = null;

  /**
   * Si un script ya eligió la luz de ambiente (`set3DAmbient`).
   */
  public var ambientChosen:Bool = false;

  /**
   * @param renderWidth El tamaño con el que se dibuja. Uno más chico (640x360) anda mejor en un celular.
   */
  public function new(renderWidth:Int, renderHeight:Int)
  {
    super(renderWidth, renderHeight);
    view = new FoxCamera(0, 1, 5);
    view.fov = 60;
    foxCameras.push(view);
    scrollFactor.set();
    antialiasing = true;
    // Los materiales de `Flux3D` pueden tener niebla: hasta que un script la pida, queda muy lejos.
    environment.fogStart = 1000000;
    environment.fogEnd = 1000001;
  }

  override public function draw():Void
  {
    if (fitScreen && pixels != null)
    {
      var camera:FlxCamera = cameras != null && cameras.length > 0 ? cameras[0] : FlxG.camera;
      var zoom:Float = camera.zoom > 0 ? camera.zoom : 1;
      scale.set(camera.width / frameWidth / zoom, camera.height / frameHeight / zoom);
      offset.set();
      origin.set(frameWidth / 2, frameHeight / 2);
      setPosition((camera.width - frameWidth) / 2, (camera.height - frameHeight) / 2);
    }
    super.draw();
  }
}
#end
