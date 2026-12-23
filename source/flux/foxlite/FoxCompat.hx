package flux.foxlite;

#if FEATURE_FOXLITE
import openfl.Vector;
import openfl.geom.Matrix3D;
import openfl.geom.Vector3D;

/**
 * Flux: lo que FoxLite usa de Lime y OpenFL y que las versiones más viejas no traen (Psych 1.0.4 usa Lime 8.1.2 y OpenFL 9.3.3).
 * En las nuevas, FoxLite usa las de OpenFL.
 */
class FoxCompat
{
	public static function isMainThread():Bool
	{
		#if (lime >= "8.2.0")
		return lime.system.ThreadPool.isMainThread();
		#else
		return true;
		#end
	}

	public static function transformVectorToOutput(matrix:Matrix3D, vector:Vector3D, output:Vector3D):Vector3D
	{
		var m:Vector<Float> = matrix.rawData;
		var x:Float = vector.x, y:Float = vector.y, z:Float = vector.z;
		output.setTo(x * m[0] + y * m[4] + z * m[8] + m[12], x * m[1] + y * m[5] + z * m[9] + m[13], x * m[2] + y * m[6] + z * m[10] + m[14]);
		output.w = x * m[3] + y * m[7] + z * m[11] + m[15];
		return output;
	}

	public static function crossProductToOutput(a:Vector3D, b:Vector3D, output:Vector3D):Vector3D
	{
		output.setTo(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x);
		output.w = 1;
		return output;
	}
}
#end
