package flux.langs.escript;

import flux.langs.escript.EsParser.EsFlag;
import flux.langs.escript.EsValues;

/**
 * Los tipos y funciones de EScript (Objects/*.cpp, StdLib, MathLib, JSON y Runtime de
 * EScript 0.7.2). No están IOLib ni system/exec: un script del juego no toca archivos ni
 * corre programas.
 */
class EsLib
{
	static inline var TYPE:Int = EsFlag.TYPE;
	static inline var CONST:Int = EsFlag.CONST;

	public static function init(vm:EsVM):Void
	{
		// los tipos
		var tType:EsType = new EsType(null, null);
		var tObject:EsType = new EsType(null, tType);
		tType.type = tType;
		tType.base = tObject;
		vm.T_TYPE = tType;
		vm.T_OBJECT = tObject;
		vm.T_FUNCTION = new EsType(tObject, tType);
		vm.T_EXTOBJECT = new EsType(tObject, tType);
		vm.T_NAMESPACE = new EsType(vm.T_EXTOBJECT, tType);
		vm.globals = new EsNamespace(vm.T_NAMESPACE);
		vm.T_NUMBER = new EsType(tObject, tType);
		vm.T_STRING = new EsType(tObject, tType);
		vm.T_BOOL = new EsType(tObject, tType);
		vm.T_VOID = new EsType(tObject, tType);
		vm.T_IDENTIFIER = new EsType(tObject, tType);
		vm.T_COLLECTION = new EsType(tObject, tType);
		vm.T_ARRAY = new EsType(vm.T_COLLECTION, tType);
		vm.T_MAP = new EsType(vm.T_COLLECTION, tType);
		vm.T_ITERATOR = new EsType(tObject, tType);
		vm.T_YIELDITERATOR = new EsType(tObject, tType);
		vm.T_USERFUNCTION = new EsType(vm.T_EXTOBJECT, tType);
		vm.T_FNBINDER = new EsType(tObject, tType);
		vm.T_EXCEPTION = new EsType(vm.T_EXTOBJECT, tType);
		vm.T_RUNTIME = new EsType(vm.T_EXTOBJECT, tType);
		vm.T_HOST = new EsType(tObject, tType);

		tObject.allowsInheritance = true;
		vm.T_EXTOBJECT.allowsInheritance = true;
		vm.T_EXCEPTION.allowsInheritance = true;
		vm.T_ITERATOR.allowsInheritance = true;
		vm.T_NUMBER.callByValue = true;
		vm.T_STRING.callByValue = true;
		vm.T_BOOL.callByValue = true;

		var g:EsNamespace = vm.globals;
		inline function declareType(t:EsType, name:String):Void
		{
			t.setAttr('_printableName', new EsAttr(name, TYPE | CONST));
			g.setAttr(name, new EsAttr(t, CONST));
		}
		declareType(tType, 'Type');
		declareType(tObject, 'Object');
		declareType(vm.T_FUNCTION, 'Function');
		declareType(vm.T_EXTOBJECT, 'ExtObject');
		declareType(vm.T_NAMESPACE, 'Namespace');
		declareType(vm.T_NUMBER, 'Number');
		declareType(vm.T_STRING, 'String');
		declareType(vm.T_BOOL, 'Bool');
		declareType(vm.T_VOID, 'Void');
		declareType(vm.T_IDENTIFIER, 'Identifier');
		declareType(vm.T_COLLECTION, 'Collection');
		declareType(vm.T_ARRAY, 'Array');
		declareType(vm.T_MAP, 'Map');
		declareType(vm.T_ITERATOR, 'Iterator');
		declareType(vm.T_YIELDITERATOR, 'YieldIterator');
		declareType(vm.T_USERFUNCTION, 'UserFunction');
		declareType(vm.T_FNBINDER, 'FnBinder');
		declareType(vm.T_EXCEPTION, 'Exception');
		declareType(vm.T_RUNTIME, 'Runtime');
		vm.T_HOST.setAttr('_printableName', new EsAttr('HaxeObject', TYPE | CONST));
		g.setAttr('GLOBALS', new EsAttr(g, CONST));
		g.setAttr('SGLOBALS', new EsAttr(g, CONST));

		initObject(vm);
		initType(vm);
		initNumber(vm);
		initString(vm);
		initBool(vm);
		initCollection(vm);
		initArray(vm);
		initMap(vm);
		initIterators(vm);
		initFunctions(vm);
		initException(vm);
		initRuntime(vm);
		initStdLib(vm);
		initIO(vm);
		initMath(vm);

		var escript:EsNamespace = new EsNamespace(vm.T_NAMESPACE);
		g.setAttr('EScript', new EsAttr(escript, CONST));
		inline function c(ns:EsObj, name:String, v:Dynamic):Void
			ns.setAttr(name, new EsAttr(v, CONST));
		c(escript, 'VERSION', 702);
		c(escript, 'VERSION_STRING', 'EScript 0.7.2 Egon (https://github.com/EScript) - Flux Engine (Haxe)');
		c(escript, 'ATTR_NORMAL_ATTRIBUTE', 0);
		c(escript, 'ATTR_CONST_BIT', EsFlag.CONST);
		c(escript, 'ATTR_PRIVATE_BIT', EsFlag.PRIVATE);
		c(escript, 'ATTR_TYPE_ATTR_BIT', EsFlag.TYPE);
		c(escript, 'ATTR_INIT_BIT', EsFlag.INIT);
		c(escript, 'ATTR_REFERENCE_BIT', EsFlag.REFERENCE);
		c(escript, 'ATTR_OVERRIDE_BIT', EsFlag.OVERRIDE);

		for (t in [
			vm.T_NUMBER, vm.T_STRING, vm.T_BOOL, vm.T_ARRAY, vm.T_MAP, vm.T_COLLECTION, vm.T_OBJECT, vm.T_VOID, vm.T_IDENTIFIER
		])
			t.builtin = true;
	}

	// ---------------------------------------------------------------------
	// ayudas

	static inline function def(vm:EsVM, t:EsObj, name:String, min:Int, max:Int, fn:EsNativeFn):Void
		t.setAttr(name, new EsAttr(new EsNative(vm.T_FUNCTION, name, min, max, fn), TYPE));

	static inline function gdef(vm:EsVM, ns:EsObj, name:String, min:Int, max:Int, fn:EsNativeFn):Void
		ns.setAttr(name, new EsAttr(new EsNative(vm.T_FUNCTION, name, min, max, fn), 0));

	static inline function arg(args:Array<Dynamic>, i:Int):Dynamic
		return i < args.length ? args[i] : null;

	static function thisArr(vm:EsVM, self:Dynamic):Array<Dynamic>
	{
		if (self != null && Std.isOfType(self, Array))
			return cast self;
		throw vm.error("Wrong object type: '" + vm.toDbg(self) + "' is not an Array.");
	}

	static function thisMap(vm:EsVM, self:Dynamic):EsMap
	{
		if (self != null && Std.isOfType(self, EsMap))
			return cast self;
		throw vm.error("Wrong object type: '" + vm.toDbg(self) + "' is not a Map.");
	}

	static function thisType(vm:EsVM, self:Dynamic):EsType
	{
		if (self != null && Std.isOfType(self, EsType))
			return cast self;
		throw vm.error("Wrong object type: '" + vm.toDbg(self) + "' is not a Type.");
	}

	static function thisStr(vm:EsVM, self:Dynamic):String
		return self != null && Std.isOfType(self, String) ? (self : String) : vm.toStr(self);

	static function asType(v:Dynamic):EsType
		return v != null && Std.isOfType(v, EsType) ? cast v : null;

	public static function isA(vm:EsVM, v:Dynamic, t:Dynamic):Bool
	{
		var tt:EsType = asType(t);
		return tt != null && vm.typeOf(v).hasBase(tt);
	}

	static function uintParam(vm:EsVM, v:Dynamic, def:Int):Int
	{
		if (v == null)
			return def;
		var n:Int = vm.paramInt(v);
		return n < 0 ? 0 : n;
	}

	public static function cloneValue(v:Dynamic):Dynamic
	{
		if (v == null)
			return null;
		if (Std.isOfType(v, EsObj))
			return (cast v : EsObj).clone();
		if (Std.isOfType(v, Array))
			return (cast v : Array<Dynamic>).copy();
		if (Std.isOfType(v, EsMap))
			return (cast v : EsMap).copy();
		if (Std.isOfType(v, EsIdent))
			return new EsIdent((cast v : EsIdent).name);
		return v;
	}

	static function attrMap(vm:EsVM, o:Dynamic, which:Int):EsMap
	{
		// which: 0 todos, 1 de objeto, 2 de tipo
		var m:EsMap = new EsMap();
		if (o != null && Std.isOfType(o, EsObj))
		{
			var obj:EsObj = cast o;
			if (obj.attrs != null)
				for (k in obj.attrs.keys())
				{
					var a:EsAttr = obj.attrs.get(k);
					if (which == 1 && a.isTypeAttr())
						continue;
					if (which == 2 && !a.isTypeAttr())
						continue;
					m.set(k, k, a.value);
				}
		}
		return m;
	}

	static function localAttr(o:Dynamic, name:String):EsAttr
	{
		if (o != null && Std.isOfType(o, EsObj))
			return (cast o : EsObj).accessAttr(name, true);
		return null;
	}

	static function hashString(s:String):Int
	{
		var h:Int = 0x811c9dc5;
		for (i in 0...s.length)
		{
			h ^= StringTools.fastCodeAt(s, i);
			h *= 0x01000193;
		}
		return h & 0x7fffffff;
	}

	// ---------------------------------------------------------------------
	// Object

	static function initObject(vm:EsVM):Void
	{
		var t:EsType = vm.T_OBJECT;
		def(vm, t, '_constructor', 0, 0, (vm, self, args) -> new EsPlainObj(thisType(vm, self)));
		def(vm, t, 'clone', 0, 0, (vm, self, args) -> cloneValue(self));
		def(vm, t, 'toNumber', 0, 0, (vm, self, args) -> vm.toNumber(self));
		def(vm, t, 'toString', 0, 0, (vm, self, args) -> vm.toStr(self));
		def(vm, t, 'toDbgString', 0, 0, (vm, self, args) -> vm.toDbg(self));
		def(vm, t, 'isA', 1, 1, (vm, self, args) -> isA(vm, self, args[0]));
		def(vm, t, '---|>', 1, 1, (vm, self, args) -> isA(vm, self, args[0]));
		def(vm, t, '!=', 1, 1, (vm, self, args) -> !vm.equals(self, args[0]));
		def(vm, t, '==', 1, 1, (vm, self, args) -> vm.rtEqual(self, args[0]));
		vm.equalsNative = cast t.attrs.get('==').value;
		def(vm, t, '===', 1, 1, (vm, self, args) -> vm.identical(self, args[0]));
		def(vm, t, '!==', 1, 1, (vm, self, args) -> !vm.identical(self, args[0]));
		def(vm, t, '!_pre', 0, 0, (vm, self, args) -> !EsVM.toBool(self));
		def(vm, t, 'getTypeName', 0, 0, (vm, self, args) -> vm.typeNameOf(self));
		def(vm, t, 'getType', 0, 0, (vm, self, args) -> vm.typeOf(self));
		def(vm, t, 'hash', 0, 0, (vm, self, args) -> hashString(vm.toStr(self)));
		def(vm, t, 'getAttribute', 1, 1, (vm, self, args) -> vm.getAttrValue(self, vm.toStr(args[0])));
		def(vm, t, 'getAttributeProperties', 1, 1, function(vm, self, args):Dynamic {
			var a:EsAttr = vm.lookupAttr(self, vm.toStr(args[0]));
			return a == null ? 0 : a.flags;
		});
		def(vm, t, 'getLocalAttribute', 1, 1, function(vm, self, args):Dynamic {
			var a:EsAttr = localAttr(self, vm.toStr(args[0]));
			return a == null ? null : a.value;
		});
		def(vm, t, 'isSet', 1, 1, (vm, self, args) -> vm.lookupAttr(self, vm.toStr(args[0])) != null);
		def(vm, t, 'isSetLocally', 1, 1, (vm, self, args) -> localAttr(self, vm.toStr(args[0])) != null);
		def(vm, t, 'setAttribute', 2, 3, function(vm, self, args):Dynamic {
			var flags:Int = args.length > 2 ? vm.paramInt(args[2]) : 0;
			if (self != null && Std.isOfType(self, EsObj))
				return (cast self : EsObj).setAttr(vm.toStr(args[0]), new EsAttr(args[1], flags));
			if (EsVM.isHost(self))
				return vm.setAttribute(self, vm.toStr(args[0]), args[1], 0);
			return false;
		});
		def(vm, t, 'assignAttribute', 2, 2, function(vm, self, args):Dynamic {
			var name:String = vm.toStr(args[0]);
			var a:EsAttr = vm.lookupAttr(self, name);
			if (a == null)
				return false;
			if (a.isConst())
				throw vm.error("Cannot assign to const attribute '" + name + "'.");
			if (EsVM.isHost(self))
				flux.scripting.FluxFields.set(self, name, vm.toHost(args[1]));
			else
				a.value = args[1];
			return true;
		});
		def(vm, t, '_getAttributes', 0, 0, (vm, self, args) -> attrMap(vm, self, 0));
		def(vm, t, '_checkConstraint', 1, 1, function(vm, self, args):Dynamic {
			if (self != null && Std.isOfType(self, EsType))
				return isA(vm, args[0], self);
			return vm.rtEqual(self, args[0]);
		});
		def(vm, t, '->', 1, 1, (vm, self, args) -> new EsBinder(vm.T_FNBINDER, self, true, args[0], []));
	}

	// ---------------------------------------------------------------------
	// Type, ExtObject, Namespace

	static function initType(vm:EsVM):Void
	{
		var t:EsType = vm.T_TYPE;
		def(vm, t, '_constructor', 0, 1, function(vm, self, args):Dynamic {
			var base:EsType = args.length == 0 ? vm.T_EXTOBJECT : asType(args[0]);
			if (base == null)
				throw vm.error('Type expected.');
			if (!base.allowsInheritance)
				throw vm.error("Basetype '" + vm.toStr(base) + "' does not allow user inheritance.");
			var nt:EsType = new EsType(base, vm.T_TYPE);
			nt.allowsInheritance = true;
			return nt;
		});
		def(vm, t, 'getBaseType', 0, 0, (vm, self, args) -> thisType(vm, self).base);
		def(vm, t, 'getObjAttributes', 0, 0, (vm, self, args) -> attrMap(vm, thisType(vm, self), 1));
		def(vm, t, 'getTypeAttributes', 0, 0, (vm, self, args) -> attrMap(vm, thisType(vm, self), 2));
		def(vm, t, 'hasBase', 1, 1, (vm, self, args) -> thisType(vm, self).hasBase(asType(args[0])));
		def(vm, t, 'isBaseOf', 1, 1, (vm, self, args) -> thisType(vm, self).isBaseOf(asType(args[0])));

		def(vm, vm.T_EXTOBJECT, '_constructor', 0, 1, function(vm, self, args):Dynamic {
			var type:EsType = thisType(vm, self);
			var o:EsObj = new EsObj(type);
			type.copyObjAttrsTo(o);
			if (args.length > 0 && args[0] != null)
			{
				if (!Std.isOfType(args[0], EsMap))
					throw vm.error('Map expected.');
				var m:EsMap = cast args[0];
				for (k in m.keys())
					o.setAttr(k, new EsAttr(m.get(k), 0));
			}
			return o;
		});
		def(vm, vm.T_NAMESPACE, '_constructor', 0, 0, function(vm, self, args):Dynamic {
			var type:EsType = thisType(vm, self);
			var o:EsNamespace = new EsNamespace(type);
			type.copyObjAttrsTo(o);
			return o;
		});
		def(vm, vm.T_IDENTIFIER, '_constructor', 1, 1, (vm, self, args) -> new EsIdent(vm.toStr(args[0])));
	}

	// ---------------------------------------------------------------------
	// Number

	static inline function num(vm:EsVM, self:Dynamic):Float
		return vm.toNumber(self);

	static function f32(x:Float):Float
		return haxe.io.FPHelper.i32ToFloat(haxe.io.FPHelper.floatToI32(x));

	static function initNumber(vm:EsVM):Void
	{
		var t:EsType = vm.T_NUMBER;
		def(vm, t, '_constructor', 0, 1, (vm, self, args) -> args.length > 0 ? vm.toNumber(args[0]) : 0.0);
		def(vm, t, '+_pre', 0, 0, (vm, self, args) -> self);
		def(vm, t, '_-_pre', 0, 0, (vm, self, args) -> -num(vm, self));
		def(vm, t, '+', 1, 1, (vm, self, args) -> num(vm, self) + vm.paramNum(args[0]));
		def(vm, t, '-', 1, 1, (vm, self, args) -> num(vm, self) - vm.paramNum(args[0]));
		def(vm, t, '*', 1, 1, (vm, self, args) -> num(vm, self) * vm.paramNum(args[0]));
		def(vm, t, '/', 1, 1, function(vm, self, args):Dynamic {
			var d:Float = vm.paramNum(args[0]);
			if (d == 0)
				throw vm.error('Division by zero');
			return num(vm, self) / d;
		});
		def(vm, t, '&', 1, 1, (vm, self, args) -> EsVM.toInt32(num(vm, self)) & vm.paramInt(args[0]));
		def(vm, t, '|', 1, 1, (vm, self, args) -> EsVM.toInt32(num(vm, self)) | vm.paramInt(args[0]));
		def(vm, t, '^', 1, 1, (vm, self, args) -> EsVM.toInt32(num(vm, self)) ^ vm.paramInt(args[0]));
		def(vm, t, '%', 1, 1, function(vm, self, args):Dynamic {
			var d:Float = vm.paramNum(args[0]);
			if (d == 0)
				throw vm.error('Modulo with zero');
			return EsVM.modulo(num(vm, self), d);
		});
		// (los números de Haxe no se pueden cambiar: estos devuelven el valor nuevo y
		// x++, x += 1... lo guardan donde estaba x)
		def(vm, t, '++_post', 0, 0, (vm, self, args) -> num(vm, self));
		def(vm, t, '--_post', 0, 0, (vm, self, args) -> num(vm, self));
		def(vm, t, '++_pre', 0, 0, (vm, self, args) -> num(vm, self) + 1);
		def(vm, t, '--_pre', 0, 0, (vm, self, args) -> num(vm, self) - 1);
		def(vm, t, '+=', 1, 1, (vm, self, args) -> num(vm, self) + vm.paramNum(args[0]));
		def(vm, t, '-=', 1, 1, (vm, self, args) -> num(vm, self) - vm.paramNum(args[0]));
		def(vm, t, '*=', 1, 1, (vm, self, args) -> num(vm, self) * vm.paramNum(args[0]));
		def(vm, t, '/=', 1, 1, function(vm, self, args):Dynamic {
			var d:Float = vm.paramNum(args[0]);
			if (d == 0)
				throw vm.error('Division by zero');
			return num(vm, self) / d;
		});
		def(vm, t, '%=', 1, 1, function(vm, self, args):Dynamic {
			var d:Float = vm.paramNum(args[0]);
			if (d == 0)
				throw vm.error('Modulo with zero');
			return EsVM.modulo(num(vm, self), d);
		});
		def(vm, t, '|=', 1, 1, (vm, self, args) -> EsVM.toInt32(num(vm, self)) | vm.paramInt(args[0]));
		def(vm, t, '&=', 1, 1, (vm, self, args) -> EsVM.toInt32(num(vm, self)) & vm.paramInt(args[0]));
		def(vm, t, '^=', 1, 1, (vm, self, args) -> EsVM.toInt32(num(vm, self)) ^ vm.paramInt(args[0]));
		def(vm, t, '>', 1, 1, (vm, self, args) -> num(vm, self) > vm.paramNum(args[0]));
		def(vm, t, '>=', 1, 1, (vm, self, args) -> num(vm, self) >= vm.paramNum(args[0]));
		def(vm, t, '<', 1, 1, (vm, self, args) -> num(vm, self) < vm.paramNum(args[0]));
		def(vm, t, '<=', 1, 1, (vm, self, args) -> num(vm, self) <= vm.paramNum(args[0]));
		def(vm, t, '~=', 1, 1, (vm, self, args) -> EsVM.matches(num(vm, self), vm.paramNum(args[0])));
		def(vm, t, 'abs', 0, 0, (vm, self, args) -> Math.abs(num(vm, self)));
		def(vm, t, 'acos', 0, 0, (vm, self, args) -> Math.acos(num(vm, self)));
		def(vm, t, 'asin', 0, 0, (vm, self, args) -> Math.asin(num(vm, self)));
		def(vm, t, 'atan', 0, 0, (vm, self, args) -> Math.atan(num(vm, self)));
		def(vm, t, 'ceil', 0, 0, (vm, self, args) -> Math.fceil(num(vm, self)));
		def(vm, t, 'cos', 0, 0, (vm, self, args) -> Math.cos(num(vm, self)));
		def(vm, t, 'clamp', 2, 2, function(vm, self, args):Dynamic {
			var d:Float = num(vm, self);
			var min:Float = vm.paramNum(args[0]);
			if (d <= min)
				return min;
			var max:Float = vm.paramNum(args[1]);
			return d <= max ? d : max;
		});
		def(vm, t, 'degToRad', 0, 0, (vm, self, args) -> f32(num(vm, self)) * Math.PI / 180.0);
		def(vm, t, 'floor', 0, 0, (vm, self, args) -> Math.ffloor(num(vm, self)));
		def(vm, t, 'format', 0, 4, function(vm, self, args):Dynamic {
			var prec:Int = args.length > 0 && args[0] != null ? vm.paramInt(args[0]) : 3;
			var sci:Bool = args.length > 1 ? EsVM.toBool(args[1]) : true;
			var width:Int = args.length > 2 && args[2] != null ? vm.paramInt(args[2]) : 0;
			var fill:String = args.length > 3 && args[3] != null ? vm.toStr(args[3]) : '0';
			if (fill.length == 0)
				fill = ' ';
			var s:String = sci ? EsVM.formatSci(num(vm, self), prec) : EsVM.formatFixed(num(vm, self), prec);
			while (s.length < width)
				s = fill.charAt(0) + s;
			return s;
		});
		def(vm, t, 'ln', 0, 0, (vm, self, args) -> Math.log(num(vm, self)));
		def(vm, t, 'log', 0, 1, function(vm, self, args):Dynamic {
			if (args.length > 0)
				return Math.log(num(vm, self)) / Math.log(vm.paramNum(args[0]));
			var x:Float = num(vm, self);
			var r:Float = Math.log(x) / Math.log(10);
			var rr:Float = Math.fround(r);
			// log10 exacto para las potencias de 10
			if (Math.abs(r - rr) < 1e-12 && Math.pow(10, rr) == x)
				return rr;
			return r;
		});
		def(vm, t, 'matches', 1, 1, (vm, self, args) -> EsVM.matches(num(vm, self), vm.paramNum(args[0])));
		def(vm, t, 'pow', 1, 1, (vm, self, args) -> Math.pow(num(vm, self), vm.paramNum(args[0])));
		def(vm, t, 'radToDeg', 0, 0, (vm, self, args) -> (num(vm, self) * 180.0) / Math.PI);
		def(vm, t, 'round', 0, 1, function(vm, self, args):Dynamic {
			inline function cround(x:Float):Float
				return x < 0 ? -Math.ffloor(-x + 0.5) : Math.ffloor(x + 0.5);
			if (args.length == 0)
			{
				var d:Float = cround(num(vm, self));
				return d == 0 ? 0.0 : d;
			}
			var reference:Float = vm.paramNum(args[0]);
			if (reference == 0)
				throw vm.error('round with zero');
			var d:Float = cround(num(vm, self) / reference);
			return d == 0 ? 0.0 : d * reference;
		});
		def(vm, t, 'sign', 0, 0, (vm, self, args) -> f32(num(vm, self)) < 0 ? -1.0 : 1.0);
		def(vm, t, 'sin', 0, 0, (vm, self, args) -> Math.sin(num(vm, self)));
		def(vm, t, 'sqrt', 0, 0, (vm, self, args) -> Math.sqrt(num(vm, self)));
		def(vm, t, 'tan', 0, 0, (vm, self, args) -> Math.tan(num(vm, self)));
		def(vm, t, 'toHex', 0, 0, (vm, self, args) -> '0x' + StringTools.hex(EsVM.toInt32(num(vm, self))).toLowerCase());
		def(vm, t, 'toIntStr', 0, 0, function(vm, self, args):Dynamic {
			var x:Float = num(vm, self);
			var tr:Float = x < 0 ? Math.fceil(x) : Math.ffloor(x);
			return tr < 0 ? '-' + EsVM.intDigits(-tr) : EsVM.intDigits(tr);
		});
	}

	// ---------------------------------------------------------------------
	// String

	static function codePoint(s:String, i:Int):Int
	{
		#if (target.unicode)
		return StringTools.fastCodeAt(s, i);
		#else
		return s.charCodeAt(i);
		#end
	}

	static function lTrim(s:String):String
	{
		var i:Int = 0;
		while (i < s.length && isTrimChar(StringTools.fastCodeAt(s, i)))
			i++;
		return s.substr(i);
	}

	static function rTrim(s:String):String
	{
		var e:Int = s.length;
		while (e > 0 && isTrimChar(StringTools.fastCodeAt(s, e - 1)))
			e--;
		return s.substr(0, e);
	}

	static inline function isTrimChar(c:Int):Bool
		return c == ' '.code || c == '\t'.code || c == '\n'.code || c == '\r'.code || c == 0 || c == 11;

	public static function replaceAll(subject:String, find:String, replace:String, count:Int):String
	{
		var b:StringBuf = new StringBuf();
		var cursor:Int = 0;
		var len:Int = subject.length;
		var fLen:Int = find.length;
		var nr:Int = 0;
		while (cursor < len && nr != count)
		{
			var pos:Int = subject.indexOf(find, cursor);
			if (pos < 0)
				break;
			if (pos > cursor)
			{
				b.add(subject.substring(cursor, pos));
				cursor = pos;
			}
			b.add(replace);
			cursor += fLen;
			if (fLen == 0)
			{
				if (cursor < len)
					b.add(subject.charAt(cursor));
				cursor++;
			}
			nr++;
		}
		if (cursor < len)
			b.add(subject.substr(cursor));
		return b.toString();
	}

	public static function replaceMultiple(subject:String, rules:Array<{find:String, replace:String}>, max:Int):String
	{
		var n:Int = rules.length;
		var pos:Array<Int> = [for (r in rules) r.find.length == 0 ? -1 : subject.indexOf(r.find, 0)];
		var nr:Int = 0;
		var b:StringBuf = new StringBuf();
		var cursor:Int = 0;
		var len:Int = subject.length;
		while (cursor < len && nr != max)
		{
			var nextPos:Int = -1;
			var nextIdx:Int = -1;
			for (i in 0...n)
			{
				if (pos[i] < 0)
					continue;
				if (cursor > pos[i])
					pos[i] = subject.indexOf(rules[i].find, cursor);
				if (pos[i] >= 0 && (nextPos < 0 || pos[i] < nextPos))
				{
					nextPos = pos[i];
					nextIdx = i;
				}
			}
			if (nextPos < 0)
				break;
			b.add(subject.substring(cursor, nextPos));
			b.add(rules[nextIdx].replace);
			cursor = nextPos + rules[nextIdx].find.length;
			nr++;
		}
		if (cursor < len)
			b.add(subject.substr(cursor));
		return b.toString();
	}

	public static function split(subject:String, delimiter:String, max:Int):Array<Dynamic>
	{
		var result:Array<Dynamic> = [];
		var len:Int = subject.length;
		if (len > 0)
		{
			var dLen:Int = delimiter.length;
			if (dLen > len || dLen == 0)
				result.push(subject);
			else
			{
				var cursor:Int = 0;
				var i:Int = 1;
				while (i != max && cursor <= len - dLen)
				{
					var pos:Int = subject.indexOf(delimiter, cursor);
					if (pos < 0)
						pos = len;
					result.push(subject.substring(cursor, pos));
					cursor = pos + dLen;
					if (cursor == len)
						result.push('');
					i++;
				}
				if (cursor < len)
					result.push(subject.substr(cursor));
			}
		}
		return result;
	}

	static function asciiCase(s:String, upper:Bool):String
	{
		var b:StringBuf = new StringBuf();
		for (i in 0...s.length)
		{
			var c:Int = StringTools.fastCodeAt(s, i);
			if (upper && c >= 'a'.code && c <= 'z'.code)
				c -= 32;
			else if (!upper && c >= 'A'.code && c <= 'Z'.code)
				c += 32;
			b.addChar(c);
		}
		return b.toString();
	}

	static function initString(vm:EsVM):Void
	{
		var t:EsType = vm.T_STRING;
		def(vm, t, '_constructor', 0, 1, (vm, self, args) -> args.length > 0 ? vm.toStr(args[0]) : '');
		def(vm, t, '_get', 1, 1, function(vm, self, args):Dynamic {
			var s:String = thisStr(vm, self);
			var i:Int = uintParam(vm, args[0], 0);
			return i < s.length ? s.charAt(i) : null;
		});
		def(vm, t, '_createFromByteArray', 1, 1, function(vm, self, args):Dynamic {
			var arr:Array<Dynamic> = thisArr(vm, args[0]);
			var bytes:haxe.io.Bytes = haxe.io.Bytes.alloc(arr.length);
			for (i in 0...arr.length)
				bytes.set(i, Std.int(vm.toNumber(arr[i])) & 0xff);
			return bytes.toString();
		});
		def(vm, t, 'beginsWith', 1, 2, function(vm, self, args):Dynamic {
			var s:String = thisStr(vm, self);
			var start:Int = uintParam(vm, arg(args, 1), 0);
			if (start > s.length)
				return false;
			return StringTools.startsWith(s.substr(start), vm.toStr(args[0]));
		});
		def(vm, t, 'contains', 1, 2, function(vm, self, args):Dynamic {
			var s:String = thisStr(vm, self);
			var start:Int = uintParam(vm, arg(args, 1), 0);
			return s.indexOf(vm.toStr(args[0]), start) >= 0;
		});
		def(vm, t, 'dataSize', 0, 0, (vm, self, args) -> haxe.io.Bytes.ofString(thisStr(vm, self)).length);
		def(vm, t, 'empty', 0, 0, (vm, self, args) -> thisStr(vm, self).length == 0);
		def(vm, t, 'endsWith', 1, 1, (vm, self, args) -> StringTools.endsWith(thisStr(vm, self), vm.toStr(args[0])));
		def(vm, t, 'fillUp', 1, 2, function(vm, self, args):Dynamic {
			var s:String = thisStr(vm, self);
			var target:Int = uintParam(vm, args[0], 0);
			if (target <= s.length)
				return s;
			var fill:String = args.length > 1 && args[1] != null ? vm.toStr(args[1]) : ' ';
			if (fill.length == 0)
				return s;
			var b:StringBuf = new StringBuf();
			b.add(s);
			var l:Int = s.length;
			while (l < target)
			{
				b.add(fill);
				l += fill.length;
			}
			return b.toString();
		});
		def(vm, t, 'find', 1, 2, function(vm, self, args):Dynamic {
			var s:String = thisStr(vm, self);
			var start:Int = uintParam(vm, arg(args, 1), 0);
			var p:Int = start > s.length ? -1 : s.indexOf(vm.toStr(args[0]), start);
			return p < 0 ? false : p;
		});
		def(vm, t, 'length', 0, 0, (vm, self, args) -> thisStr(vm, self).length);
		def(vm, t, 'lTrim', 0, 0, (vm, self, args) -> lTrim(thisStr(vm, self)));
		def(vm, t, 'rTrim', 0, 0, (vm, self, args) -> rTrim(thisStr(vm, self)));
		def(vm, t, 'trim', 0, 0, (vm, self, args) -> lTrim(rTrim(thisStr(vm, self))));
		def(vm, t, 'substr', 1, 2, function(vm, self, args):Dynamic {
			var s:String = thisStr(vm, self);
			var start:Int = vm.paramInt(args[0]);
			var length:Int = s.length;
			if (start >= length)
				return '';
			if (start < 0)
				start = length + start < 0 ? 0 : length + start;
			var subLength:Int = length - start;
			if (args.length > 1)
			{
				var i:Int = vm.paramInt(args[1]);
				if (i < subLength)
				{
					if (i < 0)
						subLength += i;
					else
						subLength = i;
				}
			}
			if (subLength <= 0)
				return '';
			return s.substr(start, subLength);
		});
		def(vm, t, 'replace', 2, 2,
			(vm, self, args) -> replaceAll(thisStr(vm, self), vm.toStr(args[0]), vm.toStr(args[1]), 1));
		def(vm, t, 'replaceAll', 1, 3, function(vm, self, args):Dynamic {
			var s:String = thisStr(vm, self);
			if (args[0] != null && Std.isOfType(args[0], EsMap))
			{
				var m:EsMap = cast args[0];
				var rules:Array<{find:String, replace:String}> = [for (k in m.keys()) {find: k, replace: vm.toStr(m.get(k))}];
				return replaceMultiple(s, rules, args.length > 1 && args[1] != null ? vm.paramInt(args[1]) : -1);
			}
			if (args.length < 2)
				throw vm.error('Too few parameters: Expected 2, got ' + args.length + '.');
			return replaceAll(s, vm.toStr(args[0]), vm.toStr(args[1]), args.length > 2 && args[2] != null ? vm.paramInt(args[2]) : -1);
		});
		def(vm, t, 'rFind', 1, 2, function(vm, self, args):Dynamic {
			var s:String = thisStr(vm, self);
			var search:String = vm.toStr(args[0]);
			var p:Int = args.length > 1 ? s.lastIndexOf(search, uintParam(vm, args[1], 0)) : s.lastIndexOf(search);
			return p < 0 ? false : p;
		});
		def(vm, t, 'split', 1, 2, function(vm, self, args):Dynamic {
			return split(thisStr(vm, self), vm.toStr(args[0]), args.length > 1 && args[1] != null ? vm.paramInt(args[1]) : -1);
		});
		def(vm, t, 'toLower', 0, 0, (vm, self, args) -> asciiCase(thisStr(vm, self), false));
		def(vm, t, 'toUpper', 0, 0, (vm, self, args) -> asciiCase(thisStr(vm, self), true));
		def(vm, t, '+', 1, 1, (vm, self, args) -> thisStr(vm, self) + vm.toStr(args[0]));
		def(vm, t, '*', 1, 1, (vm, self, args) -> EsVM.repeat(thisStr(vm, self), vm.paramInt(args[0])));
		def(vm, t, '+=', 1, 1, (vm, self, args) -> thisStr(vm, self) + vm.toStr(args[0]));
		def(vm, t, '*=', 1, 1, (vm, self, args) -> EsVM.repeat(thisStr(vm, self), vm.paramInt(args[0])));
		def(vm, t, '>', 1, 1, (vm, self, args) -> thisStr(vm, self) > vm.toStr(args[0]));
		def(vm, t, '>=', 1, 1, (vm, self, args) -> thisStr(vm, self) >= vm.toStr(args[0]));
		def(vm, t, '<', 1, 1, (vm, self, args) -> thisStr(vm, self) < vm.toStr(args[0]));
		def(vm, t, '<=', 1, 1, (vm, self, args) -> thisStr(vm, self) <= vm.toStr(args[0]));
	}

	// ---------------------------------------------------------------------
	// Bool

	static function initBool(vm:EsVM):Void
	{
		var t:EsType = vm.T_BOOL;
		def(vm, t, '&', 1, 1, (vm, self, args) -> EsVM.toBool(self) && EsVM.toBool(args[0]));
		def(vm, t, '|', 1, 1, (vm, self, args) -> EsVM.toBool(self) || EsVM.toBool(args[0]));
		def(vm, t, '^', 1, 1, (vm, self, args) -> EsVM.toBool(self) != EsVM.toBool(args[0]));
		def(vm, t, '|=', 1, 1, (vm, self, args) -> EsVM.toBool(self) || EsVM.toBool(args[0]));
		def(vm, t, '&=', 1, 1, (vm, self, args) -> EsVM.toBool(self) && EsVM.toBool(args[0]));
		def(vm, t, '>', 1, 1, (vm, self, args) -> EsVM.toBool(self) && !EsVM.toBool(args[0]));
		def(vm, t, '<', 1, 1, (vm, self, args) -> !EsVM.toBool(self) && EsVM.toBool(args[0]));
	}

	// ---------------------------------------------------------------------
	// Collection, Array, Map

	static function collGet(vm:EsVM, self:Dynamic, key:Dynamic):Dynamic
	{
		if (Std.isOfType(self, Array))
			return vm.arrayGet(cast self, key);
		if (Std.isOfType(self, EsMap))
			return key == null ? null : (cast self : EsMap).get(vm.toStr(key));
		return null;
	}

	static function collSet(vm:EsVM, self:Dynamic, key:Dynamic, value:Dynamic):Void
	{
		if (Std.isOfType(self, Array))
			vm.arraySet(cast self, key, value);
		else if (Std.isOfType(self, EsMap))
			vm.mapSet(cast self, key, value);
	}

	static function collCount(vm:EsVM, self:Dynamic):Int
	{
		if (Std.isOfType(self, Array))
			return (cast self : Array<Dynamic>).length;
		if (Std.isOfType(self, EsMap))
			return (cast self : EsMap).count();
		return 0;
	}

	/** Recorre una colección (clave, valor). */
	static function collEach(vm:EsVM, self:Dynamic, f:(key:Dynamic, value:Dynamic) -> Bool):Void
	{
		if (Std.isOfType(self, Array))
		{
			var a:Array<Dynamic> = cast self;
			var i:Int = 0;
			while (i < a.length)
			{
				if (!f(i, a[i]))
					return;
				i++;
			}
		}
		else if (Std.isOfType(self, EsMap))
		{
			var m:EsMap = cast self;
			for (k in m.keys().copy())
			{
				var e:EsMapEntry = m.getEntry(k);
				if (e != null && !f(e.key, e.value))
					return;
			}
		}
		else
			throw vm.error("Wrong object type: '" + vm.toDbg(self) + "' is not a Collection.");
	}

	static function initCollection(vm:EsVM):Void
	{
		var t:EsType = vm.T_COLLECTION;
		def(vm, t, '_get', 1, 1, (vm, self, args) -> collGet(vm, self, args[0]));
		def(vm, t, '_set', 2, 2, function(vm, self, args):Dynamic {
			collSet(vm, self, args[0], args[1]);
			return self;
		});
		def(vm, t, 'get', 1, 2, function(vm, self, args):Dynamic {
			var r:Dynamic = collGet(vm, self, args[0]);
			return args.length > 1 && r == null ? args[1] : r;
		});
		def(vm, t, 'set', 2, 2, function(vm, self, args):Dynamic {
			collSet(vm, self, args[0], args[1]);
			return self;
		});
		def(vm, t, 'size', 0, 0, (vm, self, args) -> collCount(vm, self));
		def(vm, t, 'count', 0, 0, (vm, self, args) -> collCount(vm, self));
		def(vm, t, 'empty', 0, 0, (vm, self, args) -> collCount(vm, self) == 0);
		def(vm, t, 'clear', 0, 0, function(vm, self, args):Dynamic {
			if (Std.isOfType(self, Array))
				{ var arr:Array<Dynamic> = cast self; arr.splice(0, arr.length); }
			else if (Std.isOfType(self, EsMap))
				(cast self : EsMap).clear();
			return self;
		});
		def(vm, t, 'getIterator', 0, 0, function(vm, self, args):Dynamic {
			if (Std.isOfType(self, Array))
				return new EsArrayIter(vm.T_ITERATOR, cast self);
			if (Std.isOfType(self, EsMap))
				return new EsMapIter(vm.T_ITERATOR, cast self);
			return null;
		});
		def(vm, t, 'map', 1, -1, function(vm, self, args):Dynamic {
			var fn:Dynamic = args[0];
			var extra:Array<Dynamic> = args.slice(1);
			var result:Dynamic = Std.isOfType(self, Array) ? cast [] : cast new EsMap();
			collEach(vm, self, function(k, v) {
				var nv:Dynamic = vm.call(fn, null, [k, v].concat(extra));
				if (nv != null)
					collSet(vm, result, k, nv);
				return true;
			});
			return result;
		});
		inline function extract(vm:EsVM, self:Dynamic, decision:Bool):Dynamic
		{
			var current:Dynamic = null;
			var first:Bool = true;
			collEach(vm, self, function(k, v) {
				if (first)
				{
					current = v;
					first = false;
				}
				else if (EsVM.toBool(vm.callMember(v, '>', [current])) == decision)
					current = v;
				return true;
			});
			return current;
		}
		def(vm, t, 'max', 0, 0, (vm, self, args) -> extract(vm, self, true));
		def(vm, t, 'min', 0, 0, (vm, self, args) -> extract(vm, self, false));
		def(vm, t, 'contains', 1, 1, function(vm, self, args):Dynamic {
			var found:Bool = false;
			collEach(vm, self, function(k, v) {
				if (vm.equals(args[0], v))
				{
					found = true;
					return false;
				}
				return true;
			});
			return found;
		});
		def(vm, t, 'findValue', 1, 1, function(vm, self, args):Dynamic {
			var found:Dynamic = null;
			collEach(vm, self, function(k, v) {
				if (vm.equals(args[0], v))
				{
					found = k;
					return false;
				}
				return true;
			});
			return found;
		});
		def(vm, t, 'reduce', 1, -1, function(vm, self, args):Dynamic {
			var fn:Dynamic = args[0];
			var running:Dynamic = arg(args, 1);
			var extra:Array<Dynamic> = args.length > 2 ? args.slice(2) : [];
			collEach(vm, self, function(k, v) {
				running = vm.call(fn, null, [running, k, v].concat(extra));
				return true;
			});
			return running;
		});
	}

	/** El quicksort de EScript (con el mismo azar que std::default_random_engine). */
	static function quickSort(vm:EsVM, data:Array<Dynamic>, fn:Dynamic, reverse:Bool):Void
	{
		if (data.length <= 1)
			return;
		var seed:Float = 1.0;
		function urng():Float
		{
			seed = (seed * 16807.0) % 2147483647.0;
			return seed;
		}
		function uniform(a:Int, b:Int):Int
		{
			var urngrange:Float = 2147483645.0;
			var urange:Float = (b - a) * 1.0;
			var uerange:Float = urange + 1.0;
			var scaling:Float = Math.ffloor(urngrange / uerange);
			var past:Float = uerange * scaling;
			var ret:Float;
			do
				ret = urng() - 1.0
			while (ret >= past);
			return a + Std.int(Math.ffloor(ret / scaling));
		}
		function less(a:Dynamic, b:Dynamic):Bool
		{
			if (fn != null)
				return EsVM.toBool(vm.call(fn, null, [a, b]));
			if (!vm.T_NUMBER.customOps && Std.isOfType(a, Float) && !Std.isOfType(a, Bool) && Std.isOfType(b, Float) && !Std.isOfType(b, Bool))
				return (a : Float) < (b : Float);
			return EsVM.toBool(vm.callMember(a, '<', [b]));
		}
		inline function swap(i:Int, j:Int):Void
		{
			var t:Dynamic = data[i];
			data[i] = data[j];
			data[j] = t;
		}
		var pos:Array<Int> = [0, data.length - 1];
		while (pos.length > 0)
		{
			var right:Int = pos.pop();
			var left:Int = pos.pop();
			swap(left, uniform(left, right));
			if (left + 100 < right)
			{
				var center:Int = Std.int((right + left) / 2);
				swap(right, uniform(left, right));
				swap(center, uniform(left, right));
				var s1:Dynamic = data[left];
				var s2:Dynamic = data[center];
				var s3:Dynamic = data[right];
				var s1lt2:Bool = less(s1, s2);
				var s2lt3:Bool = less(s2, s3);
				if ((s1lt2 && s2lt3) || (!s1lt2 && !s2lt3))
					swap(left, center);
				else
				{
					var s1lt3:Bool = less(s1, s3);
					if ((s1lt3 && !s2lt3) || (!s1lt3 && s2lt3))
						swap(left, right);
				}
			}
			var split:Int = left;
			for (i in left...right)
			{
				var change:Bool = less(data[i], data[right]);
				if (change != reverse)
				{
					swap(i, split);
					split++;
				}
			}
			swap(split, right);
			if (split > left + 1)
			{
				pos.push(left);
				pos.push(split - 1);
			}
			if (right > split + 1)
			{
				pos.push(split + 1);
				pos.push(right);
			}
		}
	}

	static function initArray(vm:EsVM):Void
	{
		var t:EsType = vm.T_ARRAY;
		def(vm, t, '_constructor', 0, -1, (vm, self, args) -> args.copy());
		def(vm, t, '+=', 1, 1, function(vm, self, args):Dynamic {
			thisArr(vm, self).push(args[0]);
			return self;
		});
		def(vm, t, 'append', 1, 1, function(vm, self, args):Dynamic {
			var a:Array<Dynamic> = thisArr(vm, self);
			var other:Dynamic = args[0];
			if (other == null || EsVM.same(other, self))
				return self;
			var values:Array<Dynamic> = [];
			collEach(vm, other, function(k, v) {
				if (v != null)
					values.push(v);
				return true;
			});
			for (v in values)
				a.push(v);
			return self;
		});
		def(vm, t, 'back', 0, 0, function(vm, self, args):Dynamic {
			var a:Array<Dynamic> = thisArr(vm, self);
			return a.length > 0 ? a[a.length - 1] : null;
		});
		def(vm, t, 'front', 0, 0, function(vm, self, args):Dynamic {
			var a:Array<Dynamic> = thisArr(vm, self);
			return a.length > 0 ? a[0] : null;
		});
		def(vm, t, 'filter', 1, 1, function(vm, self, args):Dynamic {
			var a:Array<Dynamic> = thisArr(vm, self);
			var keep:Array<Dynamic> = [];
			for (v in a.copy())
				if (EsVM.toBool(vm.call(args[0], null, [v])))
					keep.push(v);
			a.splice(0, a.length);
			for (v in keep)
				a.push(v);
			return self;
		});
		def(vm, t, 'implode', 0, 1, function(vm, self, args):Dynamic {
			var a:Array<Dynamic> = thisArr(vm, self);
			var delim:String = args.length > 0 && args[0] != null ? vm.toStr(args[0]) : '';
			var b:StringBuf = new StringBuf();
			var j:Int = 0;
			for (v in a)
			{
				if (v == null)
					continue;
				if (j++ > 0)
					b.add(delim);
				b.add(vm.toStr(v));
			}
			return b.toString();
		});
		def(vm, t, 'indexOf', 1, 2, function(vm, self, args):Dynamic {
			var a:Array<Dynamic> = thisArr(vm, self);
			var start:Int = uintParam(vm, arg(args, 1), 0);
			if (args[0] == null)
				return false;
			for (i in start...a.length)
				if (vm.equals(args[0], a[i]))
					return i;
			return false;
		});
		def(vm, t, 'popBack', 0, 0, (vm, self, args) -> thisArr(vm, self).pop());
		def(vm, t, 'popFront', 0, 0, (vm, self, args) -> thisArr(vm, self).shift());
		def(vm, t, 'pushBack', 1, -1, function(vm, self, args):Dynamic {
			var a:Array<Dynamic> = thisArr(vm, self);
			for (v in args)
				a.push(v);
			return self;
		});
		def(vm, t, 'pushFront', 1, -1, function(vm, self, args):Dynamic {
			var a:Array<Dynamic> = thisArr(vm, self);
			for (v in args)
				a.unshift(v);
			return self;
		});
		def(vm, t, 'removeIndex', 1, 1, function(vm, self, args):Dynamic {
			var a:Array<Dynamic> = thisArr(vm, self);
			var i:Int = uintParam(vm, args[0], 0);
			if (i < a.length)
				a.splice(i, 1);
			return self;
		});
		def(vm, t, 'removeValue', 1, 3, function(vm, self, args):Dynamic {
			var a:Array<Dynamic> = thisArr(vm, self);
			var value:Dynamic = args[0];
			var limit:Int = args.length > 1 && args[1] != null ? vm.paramInt(args[1]) : -1;
			var start:Int = uintParam(vm, arg(args, 2), 0);
			if (start > a.length || value == null || limit == 0)
				return self;
			var deleted:Int = 0;
			var keep:Array<Dynamic> = [];
			for (i in 0...a.length)
			{
				if (i >= start && (limit < 0 || deleted < limit) && vm.equals(value, a[i]))
					deleted++;
				else
					keep.push(a[i]);
			}
			a.splice(0, a.length);
			for (v in keep)
				a.push(v);
			return self;
		});
		def(vm, t, 'resize', 1, 2, function(vm, self, args):Dynamic {
			var a:Array<Dynamic> = thisArr(vm, self);
			var newSize:Int = uintParam(vm, args[0], 0);
			if (newSize < a.length)
				a.splice(newSize, a.length - newSize);
			else
			{
				var fill:Dynamic = args.length > 1 ? args[1] : null;
				while (a.length < newSize)
					a.push(fill);
			}
			return self;
		});
		def(vm, t, 'reverse', 0, 0, function(vm, self, args):Dynamic {
			thisArr(vm, self).reverse();
			return self;
		});
		def(vm, t, 'sort', 0, 1, function(vm, self, args):Dynamic {
			quickSort(vm, thisArr(vm, self), arg(args, 0), false);
			return self;
		});
		def(vm, t, 'rSort', 0, 1, function(vm, self, args):Dynamic {
			quickSort(vm, thisArr(vm, self), arg(args, 0), true);
			return self;
		});
		def(vm, t, 'splice', 2, 3, function(vm, self, args):Dynamic {
			var a:Array<Dynamic> = thisArr(vm, self);
			var start:Int = vm.paramInt(args[0]);
			var length:Int = vm.paramInt(args[1]);
			var replacement:Array<Dynamic> = args.length > 2 ? thisArr(vm, args[2]) : null;
			if (start < 0)
				start = a.length + start < 0 ? 0 : a.length + start;
			if (length < 0)
				length = (a.length + length) - start < 0 ? 0 : (a.length + length) - start;
			if (start >= a.length)
			{
				if (replacement != null)
					for (v in replacement.copy())
						a.push(v);
				return self;
			}
			var tmp:Array<Dynamic> = a.slice(0, start);
			if (replacement != null)
				for (v in replacement)
					tmp.push(v);
			var i:Int = start + length;
			while (i < a.length)
			{
				tmp.push(a[i]);
				i++;
			}
			a.splice(0, a.length);
			for (v in tmp)
				a.push(v);
			return self;
		});
		def(vm, t, 'slice', 1, 2, function(vm, self, args):Dynamic {
			var a:Array<Dynamic> = thisArr(vm, self);
			var result:Array<Dynamic> = [];
			if (a.length > 0)
			{
				var start:Int = vm.paramInt(args[0]);
				var length:Int = args.length > 1 && args[1] != null ? vm.paramInt(args[1]) : 0;
				if (start < 0)
					start = a.length + start < 0 ? 0 : a.length + start;
				var end:Int = length > 0 ? start + length : a.length + length;
				if (end > a.length)
					end = a.length;
				var i:Int = start;
				while (i < end)
				{
					result.push(a[i]);
					i++;
				}
			}
			return result;
		});
		def(vm, t, 'swap', 1, 1, function(vm, self, args):Dynamic {
			var a:Array<Dynamic> = thisArr(vm, self);
			var b:Array<Dynamic> = thisArr(vm, args[0]);
			var ca:Array<Dynamic> = a.copy();
			a.splice(0, a.length);
			for (v in b)
				a.push(v);
			b.splice(0, b.length);
			for (v in ca)
				b.push(v);
			return self;
		});
		def(vm, t, '=>', 1, 1, (vm, self, args) -> new EsBinder(vm.T_FNBINDER, null, false, args[0], thisArr(vm, self).copy()));
	}

	static function initMap(vm:EsVM):Void
	{
		var t:EsType = vm.T_MAP;
		def(vm, t, '_constructor', 0, -1, function(vm, self, args):Dynamic {
			if (args.length % 2 == 1)
				vm.warn('Map: Last parameter ignored!');
			var m:EsMap = new EsMap();
			var i:Int = 0;
			while (i + 1 < args.length)
			{
				vm.mapSet(m, args[i], args[i + 1]);
				i += 2;
			}
			return m;
		});
		def(vm, t, 'filter', 1, -1, function(vm, self, args):Dynamic {
			var m:EsMap = thisMap(vm, self);
			var extra:Array<Dynamic> = args.slice(1);
			var remove:Array<String> = [];
			for (k in m.keys().copy())
			{
				var e:EsMapEntry = m.getEntry(k);
				if (e != null && !EsVM.toBool(vm.call(args[0], null, [e.key, e.value].concat(extra))))
					remove.push(k);
			}
			for (k in remove)
				m.remove(k);
			return self;
		});
		def(vm, t, 'unset', 1, 1, function(vm, self, args):Dynamic {
			if (args[0] != null)
				thisMap(vm, self).remove(vm.toStr(args[0]));
			return self;
		});
		def(vm, t, 'containsKey', 1, 1, (vm, self, args) -> thisMap(vm, self).get(vm.toStr(args[0])) != null);
		def(vm, t, 'merge', 1, 2, function(vm, self, args):Dynamic {
			var m:EsMap = thisMap(vm, self);
			var overwrite:Bool = args.length > 1 ? EsVM.toBool(args[1]) : true;
			collEach(vm, args[0], function(k, v) {
				if (overwrite || m.get(vm.toStr(k)) == null)
					vm.mapSet(m, k, v);
				return true;
			});
			return self;
		});
		def(vm, t, 'swap', 1, 1, function(vm, self, args):Dynamic {
			thisMap(vm, self).swap(thisMap(vm, args[0]));
			return self;
		});
	}

	// ---------------------------------------------------------------------
	// iteradores

	static function thisIter(vm:EsVM, self:Dynamic):EsIter
	{
		if (self != null && Std.isOfType(self, EsIter))
			return cast self;
		throw vm.error("Wrong object type: '" + vm.toDbg(self) + "' is not an Iterator.");
	}

	static function thisYield(vm:EsVM, self:Dynamic):EsYieldIter
	{
		if (self != null && Std.isOfType(self, EsYieldIter))
			return cast self;
		throw vm.error("Wrong object type: '" + vm.toDbg(self) + "' is not a YieldIterator.");
	}

	static function initIterators(vm:EsVM):Void
	{
		var t:EsType = vm.T_ITERATOR;
		def(vm, t, 'end', 0, 0, (vm, self, args) -> thisIter(vm, self).end());
		def(vm, t, 'key', 0, 0, (vm, self, args) -> thisIter(vm, self).key());
		def(vm, t, 'value', 0, 0, (vm, self, args) -> thisIter(vm, self).value());
		def(vm, t, 'next', 0, 0, function(vm, self, args):Dynamic {
			thisIter(vm, self).next();
			return self;
		});
		def(vm, t, 'reset', 0, 0, function(vm, self, args):Dynamic {
			thisIter(vm, self).reset();
			return self;
		});

		var y:EsType = vm.T_YIELDITERATOR;
		def(vm, y, 'key', 0, 0, (vm, self, args) -> thisYield(vm, self).counter);
		def(vm, y, 'value', 0, 0, (vm, self, args) -> thisYield(vm, self).current);
		def(vm, y, 'end', 0, 0, (vm, self, args) -> thisYield(vm, self).frame == null);
		def(vm, y, 'next', 0, 0, function(vm, self, args):Dynamic {
			var it:EsYieldIter = thisYield(vm, self);
			it.counter++;
			var frame:EsFrame = it.frame;
			if (frame == null)
				throw vm.error('Invalid YieldIterator');
			var result:Dynamic = vm.execute(frame);
			if (vm.state != 0)
			{
				it.frame = null;
				vm.checkState();
			}
			if (result != null && Std.isOfType(result, EsYieldIter))
			{
				var nit:EsYieldIter = cast result;
				it.frame = nit.frame;
				it.current = nit.current;
			}
			else
			{
				it.frame = null;
				it.current = result;
			}
			return self;
		});
	}

	// ---------------------------------------------------------------------
	// funciones

	static function initFunctions(vm:EsVM):Void
	{
		var uf:EsType = vm.T_USERFUNCTION;
		inline function thisUf(vm:EsVM, self:Dynamic):EsUserFn
		{
			if (self == null || !Std.isOfType(self, EsUserFn))
				throw vm.error("Wrong object type: '" + vm.toDbg(self) + "' is not a UserFunction.");
			return cast self;
		}
		def(vm, uf, 'getFilename', 0, 0, (vm, self, args) -> thisUf(vm, self).file);
		def(vm, uf, 'getCode', 0, 0, (vm, self, args) -> thisUf(vm, self).getCode());
		def(vm, uf, 'getMaxParamCount', 0, 0, function(vm, self, args):Dynamic {
			var f:EsUserFn = thisUf(vm, self);
			return f.maxParams < 0 ? false : f.maxParams;
		});
		def(vm, uf, 'getMultiParam', 0, 0, function(vm, self, args):Dynamic {
			var f:EsUserFn = thisUf(vm, self);
			return f.multiParam < 0 ? false : f.multiParam;
		});
		def(vm, uf, 'getMinParamCount', 0, 0, (vm, self, args) -> thisUf(vm, self).minParams);
		def(vm, uf, 'getParamCount', 0, 0, (vm, self, args) -> thisUf(vm, self).paramCount);
		def(vm, uf, 'usesStaticData', 0, 0, (vm, self, args) -> thisUf(vm, self).statics != null);
		def(vm, uf, '_asm', 0, 0, function(vm, self, args):Dynamic {
			var f:EsUserFn = thisUf(vm, self);
			var b:StringBuf = new StringBuf();
			for (i in 0...f.code.ops.length)
				b.add(i + ': ' + f.code.ops[i] + ' ' + f.code.args[i] + '\n');
			return b.toString();
		});

		var fnT:EsType = vm.T_FUNCTION;
		inline function thisNat(vm:EsVM, self:Dynamic):EsNative
		{
			if (self == null || !Std.isOfType(self, EsNative))
				throw vm.error("Wrong object type: '" + vm.toDbg(self) + "' is not a Function.");
			return cast self;
		}
		def(vm, fnT, 'getMaxParamCount', 0, 0, function(vm, self, args):Dynamic {
			var f:EsNative = thisNat(vm, self);
			return f.maxParams < 0 ? false : f.maxParams;
		});
		def(vm, fnT, 'getMinParamCount', 0, 0, (vm, self, args) -> thisNat(vm, self).minParams);
		def(vm, fnT, 'getOriginalName', 0, 0, (vm, self, args) -> new EsIdent(thisNat(vm, self).name));
		def(vm, fnT, '_getCallCounter', 0, 0, (vm, self, args) -> thisNat(vm, self).calls);

		var b:EsType = vm.T_FNBINDER;
		inline function thisBinder(vm:EsVM, self:Dynamic):EsBinder
		{
			if (self == null || !Std.isOfType(self, EsBinder))
				throw vm.error("Wrong object type: '" + vm.toDbg(self) + "' is not a FnBinder.");
			return cast self;
		}
		def(vm, b, '_constructor', 2, -1, (vm, self, args) -> new EsBinder(vm.T_FNBINDER, args[0], true, args[1], args.slice(2)));
		def(vm, b, 'bindParameters', 1, -1, (vm, self, args) -> new EsBinder(vm.T_FNBINDER, null, false, args[0], args.slice(1)));
		def(vm, b, 'getObject', 0, 0, (vm, self, args) -> thisBinder(vm, self).obj);
		def(vm, b, 'getFunction', 0, 0, (vm, self, args) -> thisBinder(vm, self).fn);
		def(vm, b, 'getBoundParameters', 0, 0, (vm, self, args) -> thisBinder(vm, self).params.copy());
		def(vm, b, 'isObjectBound', 0, 0, (vm, self, args) -> thisBinder(vm, self).objBound);
	}

	// ---------------------------------------------------------------------
	// Exception

	static function initException(vm:EsVM):Void
	{
		var t:EsType = vm.T_EXCEPTION;
		inline function thisEx(vm:EsVM, self:Dynamic):EsException
		{
			if (self == null || !Std.isOfType(self, EsException))
				throw vm.error("Wrong object type: '" + vm.toDbg(self) + "' is not an Exception.");
			return cast self;
		}
		def(vm, t, '_constructor', 0, 1, function(vm, self, args):Dynamic {
			var ex:EsException = new EsException(thisType(vm, self), args.length > 0 ? vm.toStr(args[0]) : '');
			ex.line = vm.currentLine();
			ex.file = vm.currentFile();
			return ex;
		});
		def(vm, t, 'getFilename', 0, 0, (vm, self, args) -> thisEx(vm, self).file);
		def(vm, t, 'getLine', 0, 0, (vm, self, args) -> thisEx(vm, self).line);
		def(vm, t, 'getMessage', 0, 0, (vm, self, args) -> thisEx(vm, self).message);
		def(vm, t, 'getStackInfo', 0, 0, (vm, self, args) -> thisEx(vm, self).stackInfo);
		def(vm, t, 'setFilename', 1, 1, function(vm, self, args):Dynamic {
			thisEx(vm, self).file = vm.toStr(args[0]);
			return self;
		});
		def(vm, t, 'setLine', 1, 1, function(vm, self, args):Dynamic {
			thisEx(vm, self).line = vm.paramInt(args[0]);
			return self;
		});
		def(vm, t, 'setMessage', 1, 1, function(vm, self, args):Dynamic {
			thisEx(vm, self).message = vm.toStr(args[0]);
			return self;
		});
		def(vm, t, 'setStackInfo', 1, 1, function(vm, self, args):Dynamic {
			thisEx(vm, self).stackInfo = vm.toStr(args[0]);
			return self;
		});
	}

	// ---------------------------------------------------------------------
	// Runtime

	static function initRuntime(vm:EsVM):Void
	{
		var t:EsType = vm.T_RUNTIME;
		vm.runtimeObj = new EsObj(t);
		inline function c(name:String, v:Dynamic):Void
			t.setAttr(name, new EsAttr(v, TYPE | CONST));
		c('LOG_DEBUG', 0);
		c('LOG_INFO', 1);
		c('LOG_PEDANTIC_WARNING', 2);
		c('LOG_WARNING', 3);
		c('LOG_ERROR', 4);
		c('LOG_FATAL', 5);
		def(vm, t, '_getStackSize', 0, 0, (vm, self, args) -> vm.frameCount);
		def(vm, t, '_getStackSizeLimit', 0, 0, (vm, self, args) -> vm.maxFrames);
		def(vm, t, '_setStackSizeLimit', 1, 1, function(vm, self, args):Dynamic {
			var n:Int = vm.paramInt(args[0]);
			vm.maxFrames = n < 1 ? 1 : (n > 200000 ? 200000 : n);
			return null;
		});
		def(vm, t, 'exception', 0, 1, function(vm, self, args):Dynamic {
			throw vm.error(args.length > 0 ? vm.toStr(args[0]) : '');
		});
		def(vm, t, 'warn', 0, 1, function(vm, self, args):Dynamic {
			vm.warn(args.length > 0 ? vm.toStr(args[0]) : '');
			return null;
		});
		def(vm, t, 'log', 2, 2, function(vm, self, args):Dynamic {
			var level:Int = vm.paramInt(args[0]);
			var msg:String = vm.toStr(args[1]);
			if (level >= 3)
				vm.warn(msg);
			else
				vm.output(msg + '\n');
			return null;
		});
		def(vm, t, 'getStackInfo', 0, 0, (vm, self, args) -> vm.stackInfo());
		def(vm, t, 'getLocalStackInfo', 0, 0, (vm, self, args) -> vm.top != null ? '[' + [for (v in vm.top.stack) vm.toDbg(v)].join(', ') + ']' : '');
		def(vm, t, 'setTreatWarningsAsError', 1, 1, function(vm, self, args):Dynamic {
			vm.treatWarningsAsError = EsVM.toBool(args[0]);
			return null;
		});
		def(vm, t, '_setAddStackInfoToExceptions', 1, 1, function(vm, self, args):Dynamic {
			vm.addStackInfo = EsVM.toBool(args[0]);
			return null;
		});
		def(vm, t, 'setLoggingLevel', 1, 1, (vm, self, args) -> null);
		def(vm, t, 'getLoggingLevel', 0, 0, (vm, self, args) -> 2);
		def(vm, t, '_callFunction', 1, 3, function(vm, self, args):Dynamic {
			var params:Array<Dynamic> = args.length > 2 && args[2] != null ? thisArr(vm, args[2]).copy() : [];
			return vm.call(args[0], arg(args, 1), params);
		});
		def(vm, t, '_getCurrentCaller', 0, 0, (vm, self, args) -> vm.top != null ? vm.top.caller : null);
	}

	// ---------------------------------------------------------------------
	// StdLib

	static var clockStart:Float = haxe.Timer.stamp();

	static function utf8Char(cp:Int):String
	{
		var b:haxe.io.BytesBuffer = new haxe.io.BytesBuffer();
		if (cp < 0x80)
			b.addByte(cp);
		else if (cp < 0x800)
		{
			b.addByte(0xC0 | (cp >> 6));
			b.addByte(0x80 | (cp & 0x3F));
		}
		else if (cp < 0x10000)
		{
			b.addByte(0xE0 | (cp >> 12));
			b.addByte(0x80 | ((cp >> 6) & 0x3F));
			b.addByte(0x80 | (cp & 0x3F));
		}
		else
		{
			b.addByte(0xF0 | (cp >> 18));
			b.addByte(0x80 | ((cp >> 12) & 0x3F));
			b.addByte(0x80 | ((cp >> 6) & 0x3F));
			b.addByte(0x80 | (cp & 0x3F));
		}
		return b.getBytes().toString();
	}

	static function printR(vm:EsVM, b:StringBuf, v:Dynamic, maxLevel:Int, level:Int):Void
	{
		if (level > maxLevel)
		{
			b.add(' ... \n');
			return;
		}
		if (v != null && (Std.isOfType(v, Array) || Std.isOfType(v, EsMap)))
		{
			var isArr:Bool = Std.isOfType(v, Array);
			b.add(isArr ? '[\n' : '{\n');
			var nr:Int = 0;
			collEach(vm, v, function(k, value) {
				if (nr++ > 0)
					b.add(',\n');
				if (value != null)
				{
					for (_ in 0...level)
						b.add('\t');
					b.add('[' + vm.toStr(k) + '] : ');
					printR(vm, b, value, maxLevel, level + 1);
				}
				return true;
			});
			b.add('\n');
			for (_ in 0...level - 1)
				b.add('\t');
			b.add(isArr ? ']' : '}');
		}
		else if (v != null && Std.isOfType(v, String))
			b.add('"' + v + '"');
		else
			b.add(vm.toStr(v));
	}

	static function initStdLib(vm:EsVM):Void
	{
		var g:EsNamespace = vm.globals;
		gdef(vm, g, 'addSearchPath', 1, 1, function(vm, self, args):Dynamic {
			var paths:Array<String> = vm.data.get('searchPaths');
			if (paths == null)
			{
				paths = [];
				vm.data.set('searchPaths', paths);
			}
			paths.push(vm.toStr(args[0]));
			return null;
		});
		gdef(vm, g, 'assert', 1, 2, function(vm, self, args):Dynamic {
			if (!EsVM.toBool(args[0]))
				throw vm.error(args.length > 1 ? vm.toStr(args[1]) : 'Assert failed.');
			return null;
		});
		gdef(vm, g, 'chr', 1, 1, (vm, self, args) -> utf8Char(uintParam(vm, args[0], 0)));
		gdef(vm, g, 'clock', 0, 0, (vm, self, args) -> haxe.Timer.stamp() - clockStart);
		gdef(vm, g, 'eval', 1, 2, function(vm, self, args):Dynamic {
			return evalCode(vm, vm.toStr(args[0]), '[inline]', arg(args, 1));
		});
		gdef(vm, g, 'parse', 1, 1, function(vm, self, args):Dynamic {
			var fn:EsUserFn = vm.compile(vm.toStr(args[0]), '[inline]');
			vm.checkState();
			return fn;
		});
		gdef(vm, g, 'getDate', 0, 1, function(vm, self, args):Dynamic {
			var time:Float = args.length > 0 && args[0] != null ? vm.paramNum(args[0]) * 1.0 : Date.now().getTime() / 1000.0;
			var d:Date = Date.fromTime(time * 1000.0);
			var m:EsMap = new EsMap();
			inline function put(k:String, v:Dynamic)
				m.set(k, k, v);
			put('seconds', d.getSeconds());
			put('minutes', d.getMinutes());
			put('hours', d.getHours());
			put('mday', d.getDate());
			put('mon', d.getMonth() + 1);
			put('year', d.getFullYear());
			put('wday', d.getDay());
			var start:Date = new Date(d.getFullYear(), 0, 1, 0, 0, 0);
			put('yday', Std.int((new Date(d.getFullYear(), d.getMonth(), d.getDate(), 0, 0, 0).getTime() - start.getTime()) / 86400000 + 0.5));
			put('isdst', 0);
			return m;
		});
		gdef(vm, g, 'getEnv', 1, 1, function(vm, self, args):Dynamic {
			#if sys
			return Sys.getEnv(vm.toStr(args[0]));
			#else
			return null;
			#end
		});
		gdef(vm, g, 'getOS', 0, 0, function(vm, self, args):Dynamic {
			#if sys
			return switch (Sys.systemName())
			{
				case 'Windows': 'WINDOWS';
				case 'Mac': 'MAC OS';
				case 'Linux': 'LINUX';
				case 'BSD': 'UNIX';
				default: 'UNKNOWN';
			}
			#else
			return 'UNKNOWN';
			#end
		});
		gdef(vm, g, 'getRuntime', 0, 0, (vm, self, args) -> vm.runtimeObj);
		gdef(vm, g, 'load', 1, 2, function(vm, self, args):Dynamic {
			var found = findFile(vm, vm.toStr(args[0]));
			if (found == null)
				throw vm.error("Could not open file '" + vm.toStr(args[0]) + "'");
			return runFile(vm, found.file, found.code, arg(args, 1));
		});
		gdef(vm, g, 'loadOnce', 1, 1, function(vm, self, args):Dynamic {
			var found = findFile(vm, vm.toStr(args[0]));
			if (found == null)
				throw vm.error("Could not open file '" + vm.toStr(args[0]) + "'");
			var loaded:Map<String, Bool> = vm.data.get('loadOnce');
			if (loaded == null)
			{
				loaded = new Map();
				vm.data.set('loadOnce', loaded);
			}
			if (loaded.exists(found.file))
				return null;
			loaded.set(found.file, true);
			return runFile(vm, found.file, found.code, null);
		});
		gdef(vm, g, 'ord', 1, 2, function(vm, self, args):Dynamic {
			var s:String = vm.toStr(args[0]);
			var i:Int = args.length > 1 && args[1] != null ? vm.paramInt(args[1]) : 0;
			if (i < 0 || i >= s.length)
				return false;
			return codePoint(s, i);
		});
		gdef(vm, g, 'out', 0, -1, function(vm, self, args):Dynamic {
			var b:StringBuf = new StringBuf();
			for (a in args)
				b.add(vm.toStr(a));
			vm.output(b.toString());
			return null;
		});
		gdef(vm, g, 'outln', 0, -1, function(vm, self, args):Dynamic {
			var b:StringBuf = new StringBuf();
			for (a in args)
				b.add(vm.toStr(a));
			b.add('\n');
			vm.output(b.toString());
			return null;
		});
		gdef(vm, g, 'print_r', 0, -1, function(vm, self, args):Dynamic {
			var b:StringBuf = new StringBuf();
			b.add('\n');
			for (a in args)
				if (a != null)
					printR(vm, b, a, 7, 1);
			vm.output(b.toString());
			return null;
		});
		gdef(vm, g, 'system', 1, 1, function(vm, self, args):Dynamic {
			vm.warn('system(...) is not available in Flux Engine.');
			return -1;
		});
		gdef(vm, g, 'exec', 2, 2, function(vm, self, args):Dynamic {
			vm.warn('exec(...) is not available in Flux Engine.');
			return -1;
		});
		gdef(vm, g, 'time', 0, 0, (vm, self, args) -> Math.ffloor(Date.now().getTime() / 1000));
		gdef(vm, g, 'toJSON', 1, 2, (vm, self, args) -> EsJson.toJSON(vm, args[0], args.length > 1 ? EsVM.toBool(args[1]) : true));
		gdef(vm, g, 'parseJSON', 1, 1, (vm, self, args) -> EsJson.parse(vm, vm.toStr(args[0])));
	}

	/** IO.condensePath */
	public static function condensePath(input:String):String
	{
		var parts:Array<Dynamic> = split(input, '/', -1);
		var parts2:Array<String> = [];
		for (p in parts)
		{
			var part:String = p;
			if (part == '..' && parts2.length > 0 && parts2[parts2.length - 1] != '..')
				parts2.pop();
			else if (part.length > 0 && part != '.')
				parts2.push(part);
		}
		var output:String = parts2.join('/');
		if (parts.length > 0)
		{
			if ((parts[0] : String).length == 0 && (output.length == 0 || output.charAt(0) != '/'))
				output = '/' + output;
			if ((parts[parts.length - 1] : String).length == 0 && (output.length == 0 || output.charAt(output.length - 1) != '/'))
				output += '/';
		}
		return output;
	}

	/** Un IO de sólo lectura (lo que usa la librería Std de EScript), con los archivos del loadHandler. */
	static function initIO(vm:EsVM):Void
	{
		var io:EsNamespace = new EsNamespace(vm.T_NAMESPACE);
		vm.globals.setAttr('IO', new EsAttr(io, CONST));
		gdef(vm, io, 'condensePath', 1, 1, (vm, self, args) -> condensePath(vm.toStr(args[0])));
		gdef(vm, io, 'dirname', 1, 1, (vm, self, args) -> haxe.io.Path.directory(vm.toStr(args[0])));
		gdef(vm, io, 'isFile', 1, 1, function(vm, self, args):Dynamic {
			if (vm.loadHandler == null)
				return false;
			return vm.loadHandler(vm.toStr(args[0]), vm.currentFile()) != null;
		});
		gdef(vm, io, 'loadTextFile', 1, 1, function(vm, self, args):Dynamic {
			var r = vm.loadHandler != null ? vm.loadHandler(vm.toStr(args[0]), vm.currentFile()) : null;
			if (r == null)
				throw vm.error("Could not open file '" + vm.toStr(args[0]) + "'");
			return r.code;
		});
		gdef(vm, io, 'saveTextFile', 2, 2, function(vm, self, args):Dynamic {
			if (vm.saveHandler == null)
			{
				vm.warn('IO.saveTextFile(...) is not available here.');
				return false;
			}
			return vm.saveHandler(vm.toStr(args[0]), vm.toStr(args[1]));
		});
	}

	static function findFile(vm:EsVM, name:String):{file:String, code:String}
	{
		if (vm.loadHandler == null)
			return null;
		var paths:Array<String> = vm.data.get('searchPaths');
		var from:String = vm.currentFile();
		var r = vm.loadHandler(name, from);
		if (r == null && paths != null)
			for (p in paths)
			{
				r = vm.loadHandler(haxe.io.Path.join([p, name]), from);
				if (r != null)
					break;
			}
		if (r != null)
			r = {file: condensePath(r.file), code: r.code};
		return r;
	}

	/** Compila y ejecuta código con variables estáticas (Map nombre -> valor). */
	public static function evalCode(vm:EsVM, code:String, file:String, statics:Dynamic):Dynamic
	{
		var names:Array<String> = [];
		var values:Array<Dynamic> = [];
		if (statics != null)
		{
			var m:EsMap = thisMap(vm, statics);
			for (k in m.keys())
			{
				var v:Dynamic = m.get(k);
				if (v != null)
				{
					names.push(k);
					values.push(v);
				}
			}
		}
		var fn:EsUserFn = vm.compile(code, file, names);
		vm.checkState();
		for (i in 0...names.length)
			fn.statics.values[i] = values[i];
		return vm.call(fn, null, []);
	}

	static function runFile(vm:EsVM, file:String, code:String, statics:Dynamic):Dynamic
		return evalCode(vm, code, file, statics);

	// ---------------------------------------------------------------------
	// Math

	static function initMath(vm:EsVM):Void
	{
		var math:EsNamespace = new EsNamespace(vm.T_NAMESPACE);
		vm.globals.setAttr('Math', new EsAttr(math, CONST));
		math.setAttr('PI', new EsAttr(Math.PI, CONST));
		math.setAttr('PI_2', new EsAttr(Math.PI / 2, CONST));
		gdef(vm, math, 'atan2', 2, 2, (vm, self, args) -> Math.atan2(vm.paramNum(args[0]), vm.paramNum(args[1])));

		var t:EsType = new EsType(vm.T_OBJECT, vm.T_TYPE);
		t.setAttr('_printableName', new EsAttr('RandomNumberGenerator', TYPE | CONST));
		math.setAttr('RandomNumberGenerator', new EsAttr(t, CONST));
		inline function thisRng(vm:EsVM, self:Dynamic):EsRandom
		{
			if (self == null || !Std.isOfType(self, EsRandom))
				throw vm.error("Wrong object type: '" + vm.toDbg(self) + "' is not a RandomNumberGenerator.");
			return cast self;
		}
		def(vm, t, '_constructor', 0, 1,
			(vm, self, args) -> new EsRandom(thisType(vm, self), args.length > 0 && args[0] != null ? vm.paramInt(args[0]) : 0));
		def(vm, t, 'setSeed', 1, 1, function(vm, self, args):Dynamic {
			thisRng(vm, self).seed(vm.paramInt(args[0]));
			return null;
		});
		def(vm, t, 'uniform', 2, 2, function(vm, self, args):Dynamic {
			var a:Float = vm.paramNum(args[0]);
			var b:Float = vm.paramNum(args[1]);
			return a + thisRng(vm, self).nextFloat() * (b - a);
		});
		def(vm, t, 'equilikely', 2, 2, function(vm, self, args):Dynamic {
			var a:Int = vm.paramInt(args[0]);
			var b:Int = vm.paramInt(args[1]);
			if (b < a)
				return a;
			return a + Std.int(thisRng(vm, self).nextFloat() * (b - a + 1));
		});
		def(vm, t, 'bernoulli', 1, 1, (vm, self, args) -> thisRng(vm, self).nextFloat() < vm.paramNum(args[0]) ? 1 : 0);
		def(vm, t, 'normal', 2, 2, function(vm, self, args):Dynamic {
			var r:EsRandom = thisRng(vm, self);
			var u1:Float = r.nextFloat();
			var u2:Float = r.nextFloat();
			if (u1 < 1e-300)
				u1 = 1e-300;
			return vm.paramNum(args[0]) + vm.paramNum(args[1]) * Math.sqrt(-2 * Math.log(u1)) * Math.cos(2 * Math.PI * u2);
		});
		def(vm, t, 'exponential', 1, 1, function(vm, self, args):Dynamic {
			var u:Float = thisRng(vm, self).nextFloat();
			return -Math.log(1 - u) / vm.paramNum(args[0]);
		});
		def(vm, t, 'categorical', 1, 1, function(vm, self, args):Dynamic {
			var w:Array<Dynamic> = thisArr(vm, args[0]);
			var total:Float = 0.0;
			for (x in w)
				total += vm.toNumber(x);
			var u:Float = thisRng(vm, self).nextFloat() * total;
			for (i in 0...w.length)
			{
				u -= vm.toNumber(w[i]);
				if (u < 0)
					return i;
			}
			return w.length - 1;
		});
		vm.globals.setAttr('Rand', new EsAttr(new EsRandom(t, Std.int(Date.now().getTime() / 1000)), CONST));
	}
}

/** Un generador de números al azar (xorshift32) que se puede clonar. */
class EsRandom extends EsObj
{
	var state:Int = 1;

	public function new(type:EsType, seedValue:Int)
	{
		super(type);
		seed(seedValue);
	}

	public function seed(v:Int):Void
	{
		state = v ^ 0x2545F491;
		if (state == 0)
			state = 0x6d2b79f5;
		for (_ in 0...4)
			next32();
	}

	function next32():Int
	{
		var x:Int = state;
		x ^= x << 13;
		x ^= x >>> 17;
		x ^= x << 5;
		state = x;
		return x;
	}

	public function nextFloat():Float
	{
		var x:Int = next32();
		var u:Float = x < 0 ? x + 4294967296.0 : x;
		return u / 4294967296.0;
	}

	override public function canHoldAttrs():Bool
		return false;

	override public function typeName():String
		return 'RandomNumberGenerator';

	override public function clone():EsObj
	{
		var c:EsRandom = new EsRandom(type, 0);
		c.state = state;
		return c;
	}
}
