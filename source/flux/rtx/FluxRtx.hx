package flux.rtx;

#if FLUX3DRTX_ALLOWED
import flux.foxlite.Flux3D;
import flux.foxlite.FluxFoxLite;
import flux.foxlite.FoxAssets;
import flux3drtx.flixel.RtxAssets;
import flux3drtx.flixel.RtxFunctions;
import flux3drtx.flixel.RtxScene;
import foxlite.loaders.FoxLoaderUtil;
import haxe.io.Bytes;

/**
 * Flux: Flux3DRTXEngine (https://github.com/darnellpsych-funkin/Flux3DRTXEngine, de joaquinalonso; `source/flux/vendor/flux3drtx`) en los
 * scripts de los mods: escenas en 3D con luces, sombras, reflejos y rayos (`makeRTXScene`, `makeRTXModel`...).
 *
 * Usa las mismas conexiones con el juego que las funciones de FoxLite (`Flux3D`), así que este archivo es igual en todos los engines.
 */
class FluxRtx
{
  /**
   * La calidad que eligió el jugador (`auto`, `low`, `medium`, `high`, `rtx` o `ultra`). Lo conecta cada engine.
   */
  public static dynamic function quality():String
    return 'auto';

  /**
   * Si el jugador quiere las notas en 3D aunque el mod no las ponga: `no`, `arrows` (flechas en 3D) o `skin` (sus notas, recortadas en 3D). Lo
   * conecta cada engine.
   */
  public static dynamic function notesStyle():String
    return 'no';

  static var ready:Bool = false;

  public static function setup():Void
  {
    if (ready) return;
    ready = true;
    FluxFoxLite.setPaths();
    RtxFunctions.variables = function() return Flux3D.variables();
    RtxFunctions.findObject = function(name:String):Dynamic return Flux3D.findObject(name);
    RtxFunctions.onError = function(message:String) Flux3D.onError(message);
    RtxFunctions.addScene = function(scene:RtxScene, front:Bool) Flux3D.addScene(scene, front);
    RtxFunctions.spriteProblem = function(sprite:FlxSprite):String return Flux3D.spriteProblem(sprite);
    RtxFunctions.preferredQuality = function() return quality();
    RtxAssets.readFile = readFile;
    RtxAssets.readImage = function(name:String) {
      var graphic:Dynamic = Flux3D.imageOf(name);
      return graphic == null ? null : graphic.bitmap;
    };
  }

  /**
   * Al empezar la cuenta regresiva: las notas en 3D, si el jugador las eligió y ningún script puso las suyas.
   */
  public static function onSongStart():Void
  {
    setup();
    var style:String = notesStyle();
    if (style == 'no' || RtxFunctions.notes != null || !RtxScene.start()) return;
    RtxFunctions.makeNotes(null, {style: style});
  }

  /**
   * Un archivo de los mods (también de uno en `.zip`) o del juego.
   */
  static function readFile(path:String):Null<Bytes>
  {
    var found:String = FoxLoaderUtil.filePath(path);
    return FoxAssets.exists(found) ? FoxAssets.getBytes(found) : null;
  }

  /**
   * Todas las funciones, por su nombre.
   */
  public static function functions():Map<String, Dynamic>
  {
    setup();
    return RtxFunctions.functions();
  }
}
#end
