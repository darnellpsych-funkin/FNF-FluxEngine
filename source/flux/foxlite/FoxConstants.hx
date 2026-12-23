package flux.foxlite;

#if (FEATURE_FOXLITE || macro)
#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.MacroStringTools;
import haxe.macro.Type.ClassField;
#end

/**
 * Flux: los valores de FoxLite que para Haxe son abstracts (`FoxBlendMode.ADD`, `FoxQuadFace.Y`...). Cuando el juego
 * corre no existen como clase, así que los scripts reciben un objeto con los mismos valores.
 */
class FoxConstants
{
  #if !macro
  /**
   * El nombre completo (`foxlite.material.FoxBlendMode`) -> sus valores.
   */
  public static final ALL:Map<String, Dynamic> = build([
    'foxlite.animation.FoxEaseType', 'foxlite.animation.FoxTrackType', 'foxlite.instancing.FoxInstanceUpdateMode',
    'foxlite.lights.FoxAreaLightShape', 'foxlite.lights.FoxLightType', 'foxlite.material.FoxBlendMode', 'foxlite.material.FoxDepthCompareMode',
    'foxlite.material.FoxTriangleFace', 'foxlite.math.EulerOrder', 'foxlite.mesh.FoxQuadFace', 'foxlite.mesh.buffer.FoxVertexBufferType',
    'foxlite.physics.FoxPhysicsBodyType', 'foxlite.stencil.FoxStencilActionType', 'foxlite.texture.FoxCubemapSide', 'foxlite.texture.FoxMipFilter',
    'foxlite.texture.FoxTextureFilter', 'foxlite.texture.FoxWrapMode'
  ]);

  /**
   * El valor de una constante por su nombre, sin importar mayúsculas (`'add'` -> `FoxBlendMode.ADD`), o `null`.
   */
  public static function find(type:String, name:Dynamic):Null<Int>
  {
    if (Std.isOfType(name, Int)) return name;
    var values:Dynamic = ALL.get(type);
    var wanted:String = Std.string(name).trim().toUpperCase();
    for (key in Reflect.fields(values))
    {
      if (key.toUpperCase() == wanted) return Reflect.field(values, key);
    }
    return null;
  }
  #end

  static macro function build(paths:ExprOf<Array<String>>):Expr
  {
    var entries:Array<Expr> = [];
    var list:Array<String> = haxe.macro.ExprTools.getValue(paths);
    for (path in list)
    {
      var fields:Array<ObjectField> = [];
      switch (Context.getType(path))
      {
        case TAbstract(ref, _):
          for (field in (ref.get().impl.get().statics.get() : Array<ClassField>))
          {
            // (Solo los valores: `fromString`, `toString`... no hacen falta en un script.)
            if (!field.isPublic || !field.kind.match(FVar(_, _))) continue;
            fields.push({field: field.name, expr: MacroStringTools.toFieldExpr((path + '.' + field.name).split('.'))});
          }
        default:
          Context.error('$path no es un abstract', Context.currentPos());
      }
      var object:Expr = {expr: EObjectDecl(fields), pos: Context.currentPos()};
      entries.push(macro $v{path} => ($object : Dynamic));
    }
    return {expr: EArrayDecl(entries), pos: Context.currentPos()};
  }
}
#end
