package flux.vm;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;

using Lambda;
using StringTools;
using haxe.macro.TypeTools;
#end

/**
 * Hace las clases con las que un script hereda de una del juego (`class Jefe extends FlxSprite` en JavaScript o Python):
 *
 *   @:build(flux.vm.FluxVMBridgeMacro.build())
 *   class VMFlxSprite extends FlxSprite implements IFluxVMObject {}
 *
 * Cada método de FlxSprite pregunta primero si el script tiene el suyo. `__fluxSuper` llama al del juego (`super.update()`).
 */
class FluxVMBridgeMacro
{
	#if macro
	public static function build():Array<Field>
	{
		var fields:Array<Field> = Context.getBuildFields();
		var pos:Position = Context.currentPos();
		var cases:Array<Case> = [];
		var seen:Map<String, Bool> = [for (field in fields) field.name => true];

		fields.push({name: '__fluxLink', pos: pos, access: [APublic], kind: FVar(macro :flux.vm.FluxVMLink, macro null)});

		var parent = Context.getLocalClass().get().superClass;
		var type:ClassType = parent.t.get();
		var params:Array<Type> = parent.params;
		while (type != null)
		{
			for (field in type.fields.get())
			{
				if (seen.exists(field.name))
					continue;
				seen.set(field.name, true);
				switch (field.kind)
				{
					case FMethod(MethNormal):
					default: continue;
				}
				if (field.isFinal || field.params.length > 0 || ~/^([gs]et)?_/.match(field.name) || field.name.startsWith('__'))
					continue;
				// las copias que Haxe hace de las funciones @:generic de FlxSpriteGroup (multiTransformChildren_Float...)
				if (~/^(multiT|t)ransformChildren/.match(field.name))
					continue;
				var made = override_(field, type, params, pos);
				if (made == null)
					continue;
				fields.push(made.field);
				cases.push(made.native);
			}
			var next = type.superClass;
			if (next == null)
				break;
			var owner:ClassType = type;
			params = [for (p in next.params) p.applyTypeParameters(owner.params, params)];
			type = next.t.get();
		}

		fields.push({
			name: '__fluxSuper',
			pos: pos,
			access: [APublic],
			kind: FFun({
				args: [{name: 'name', type: macro :String}, {name: 'args', type: macro :Array<Dynamic>}],
				ret: macro :Dynamic,
				expr: {expr: ESwitch(macro name, cases, macro throw 'el método "' + name + '" no es de la clase del juego'), pos: pos}
			})
		});
		return fields;
	}

	static function override_(field:ClassField, type:ClassType, params:Array<Type>, pos:Position):{field:Field, native:Case}
	{
		var signature:Type = field.type.applyTypeParameters(type.params, params);
		switch (signature.follow())
		{
			case TFun(types, ret):
				if (!usable(ret))
					return null;
				var defaults:Array<Null<TypedExpr>> = [];
				var body:TypedExpr = field.expr();
				if (body != null)
					switch (body.expr)
					{
						case TFunction(fn): defaults = [for (arg in fn.args) arg.value];
						default:
					}
				var name:String = field.name;
				var isVoid:Bool = switch (ret.follow())
				{
					case TAbstract(_.get() => {name: 'Void'}, _): true;
					default: false;
				}
				var args:Array<FunctionArg> = [];
				var names:Array<Expr> = [];
				var locals:Array<Expr> = [];
				for (i => arg in types)
				{
					if (!usable(arg.t))
						return null;
					var id:String = 'arg$i';
					var value:Expr = constant(defaults[i]);
					if (defaults[i] != null && value == null)
						return null;
					var ct:ComplexType = complex(arg.t);
					args.push({name: id, type: ct, opt: arg.opt && value == null, value: value});
					names.push(macro $i{id});
					var given:Expr = macro args[$v{i}];
					if (value != null)
						given = macro($given == null ? ($value : Dynamic) : $given);
					locals.push({expr: EVars([{name: id, type: ct, expr: given}]), pos: pos});
				}
				var native:Expr = {expr: ECall({expr: EField(macro super, name), pos: pos}, names), pos: pos};
				var mine:Expr = macro __fluxLink.call($v{name}, [$a{names}]);
				var expr:Expr = if (name == 'destroy' && names.length == 0) macro
				{
					var link = __fluxLink;
					if (link != null && link.has('destroy'))
						link.call('destroy', []);
					else
						super.destroy();
					if (link != null)
						link.release();
				}
				else if (isVoid) macro
				{
					if (__fluxLink != null && __fluxLink.has($v{name}))
						$mine;
					else
						$native;
				}
				else macro
				{
					if (__fluxLink != null && __fluxLink.has($v{name}))
						return ($mine : Dynamic);
					return $native;
				};
				return {
					field: {
						name: name,
						pos: pos,
						access: field.isPublic ? [APublic, AOverride] : [APrivate, AOverride],
						kind: FFun({args: args, ret: complex(ret), expr: expr})
					},
					native: {
						values: [macro $v{name}],
						expr: {expr: EBlock(locals.concat(isVoid ? [native, macro return null] : [macro return ($native : Dynamic)])), pos: pos}
					}
				};
			default:
				return null;
		}
	}

	/** El valor de un argumento, si es una constante. */
	static function constant(value:Null<TypedExpr>):Expr
	{
		if (value == null)
			return null;
		return switch (value.expr)
		{
			case TConst(TInt(n)): var t = value.t; isBasic(t) ? macro $v{n} : macro cast $v{n};
			case TConst(TFloat(n)): {expr: EConst(CFloat(n)), pos: value.pos};
			case TConst(TString(s)): isBasic(value.t) ? macro $v{s} : macro cast $v{s};
			case TConst(TBool(b)): macro $v{b};
			case TConst(TNull): macro null;
			case TCast(e, _): var inner:Expr = constant(e); inner == null ? null : macro cast $inner;
			case TParenthesis(e) | TMeta(_, e): constant(e);
			default: null;
		}
	}

	static function isBasic(t:Type):Bool
	{
		return switch (t)
		{
			case TAbstract(_.get() => {name: 'Int' | 'Float' | 'Bool', pack: []}, _): true;
			case TInst(_.get() => {name: 'String', pack: []}, _): true;
			default: false;
		}
	}

	/** Se puede escribir en el código que se genera: sin tipos privados ni argumentos de más (Rest). */
	static function usable(t:Type):Bool
	{
		return switch (t)
		{
			case null: true;
			case TInst(r, p): !r.get().isPrivate && p.foreach(usable);
			case TEnum(r, p): !r.get().isPrivate && p.foreach(usable);
			case TAbstract(r, p): !r.get().isPrivate && r.get().name != 'Rest' && p.foreach(usable);
			case TType(r, p): (!r.get().isPrivate || usable(t.follow())) && p.foreach(usable);
			case TFun(args, ret): usable(ret) && args.foreach(arg -> usable(arg.t));
			case TLazy(f): usable(f());
			case TMono(_): false;
			default: true;
		}
	}

	/** `toComplexType` pierde el módulo de los tipos que están en el archivo de otro. */
	static function complex(t:Type):ComplexType
	{
		function path(module:String, name:String, params:Array<Type>):ComplexType
		{
			var parts:Array<String> = module.split('.');
			var file:String = parts.pop();
			return TPath({pack: parts, name: file, sub: file == name ? null : name, params: [for (p in params) TPType(complex(p))]});
		}
		return switch (t)
		{
			case TInst(r, p): r.get().kind.match(KTypeParameter(_)) ? macro :Dynamic : path(r.get().module, r.get().name, p);
			case TEnum(r, p): path(r.get().module, r.get().name, p);
			case TAbstract(r, p): path(r.get().module, r.get().name, p);
			case TType(r, p): r.get().isPrivate ? complex(t.follow()) : path(r.get().module, r.get().name, p);
			case TFun(args, ret): TFunction([for (arg in args) arg.opt ? TOptional(complex(arg.t)) : complex(arg.t)], complex(ret));
			case TLazy(f): complex(f());
			case TDynamic(null): macro :Dynamic;
			default:
				var made:ComplexType = t.toComplexType();
				made != null ? made : macro :Dynamic;
		}
	}
	#end
}
