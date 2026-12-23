package flux.langs.escript;

import flux.langs.escript.EsCompiler.EsOp;
import flux.langs.escript.EsParser.EsFlag;
import flux.langs.escript.EsValues;

/**
 * La máquina de EScript (RuntimeInternals.cpp de EScript 0.7.2): ejecuta las
 * instrucciones con su propia pila de llamadas, así que las funciones de EScript que
 * llaman a otras no usan la pila de Haxe (y yield puede pausar una función).
 */
class EsVM
{
	static inline var NORMAL:Int = 0;
	static inline var EXCEPTION:Int = 1;
	static inline var EXITING:Int = 2;

	static inline var THIS:Int = 0;
	static inline var RESULT:Int = 2;

	/** Cuántas funciones de EScript activas como máximo. */
	public var maxFrames:Int = 20000;

	/** Cuántas veces Haxe puede volver a entrar a la máquina (funciones de Haxe que llaman a EScript). */
	public static inline var MAX_NESTING:Int = 120;

	#if cpp
	/** Cuánta pila de C++ puede usar la máquina entre llamadas desde Haxe. */
	public static inline var MAX_STACK:Float = 384 * 1024;

	var stackBase:Float = 0.0;
	#end

	// los tipos
	public var T_OBJECT:EsType;
	public var T_TYPE:EsType;
	public var T_EXTOBJECT:EsType;
	public var T_NUMBER:EsType;
	public var T_STRING:EsType;
	public var T_BOOL:EsType;
	public var T_VOID:EsType;
	public var T_IDENTIFIER:EsType;
	public var T_COLLECTION:EsType;
	public var T_ARRAY:EsType;
	public var T_MAP:EsType;
	public var T_ITERATOR:EsType;
	public var T_YIELDITERATOR:EsType;
	public var T_FUNCTION:EsType;
	public var T_USERFUNCTION:EsType;
	public var T_FNBINDER:EsType;
	public var T_EXCEPTION:EsType;
	public var T_NAMESPACE:EsType;
	public var T_RUNTIME:EsType;

	/** Los objetos de Haxe (del juego). */
	public var T_HOST:EsType;

	public var globals:EsNamespace;
	public var runtimeObj:EsObj;

	/** El objeto del juego cuyos campos se usan como variables (después de GLOBALS). */
	public var parent:Dynamic;

	/** Lo que escribe out(...). */
	public var outputHandler:String->Void;

	/** Los avisos. */
	public var warningHandler:String->Void;

	/** Lee un archivo para load(...): (nombre, archivo que lo pide) -> {file, code} o null. */
	public var loadHandler:(name:String, from:String) -> {file:String, code:String};

	/** Guarda un archivo de texto para IO.saveTextFile (null = no se puede). */
	public var saveHandler:(file:String, text:String) -> Bool;

	public var treatWarningsAsError:Bool = false;
	public var addStackInfo:Bool = true;

	public var state:Int = NORMAL;
	public var stateValue:Dynamic;

	public var top:EsFrame;
	public var frameCount:Int = 0;

	var nesting:Int = 0;
	var pendingFrame:EsFrame;
	var lastHostValue:Dynamic;

	static final HOST_ATTR:EsAttr = new EsAttr(null, 0);

	/** Datos que guardan las librerías (searchPaths, loadOnce...). */
	public var data:Map<String, Dynamic> = new Map();

	public function new()
	{
		EsLib.init(this);
	}

	// ---------------------------------------------------------------------
	// ejecutar

	/** Compila código (de un archivo o de eval). Los avisos del parser van a warn(). */
	public function compile(code:String, file:String, ?injectedStatics:Array<String>, exportLocals:Bool = false):EsUserFn
	{
		var root:EsAst.EsBlock = EsParser.parse(LangText.stripBom(code), file, function(msg:String, line:Int) {
			warnAt(msg, file, line);
		});
		return EsCompiler.compileScript(this, root, code, file, injectedStatics, exportLocals);
	}

	/** Llama a algo de EScript desde Haxe (tira EsError si hubo una excepción). */
	public function call(fn:Dynamic, thisObj:Dynamic, args:Array<Dynamic>):Dynamic
	{
		var r:Dynamic = startCall(fn, thisObj, args);
		var f:EsFrame = pendingFrame;
		if (f != null)
		{
			pendingFrame = null;
			r = execute(f);
		}
		checkState();
		return r;
	}

	/** `obj.name(args)` desde Haxe. */
	public function callMember(obj:Dynamic, name:String, args:Array<Dynamic>):Dynamic
	{
		var a:EsAttr = lookupAttr(obj, name);
		if (a == null)
		{
			warn("Attribute not found: '" + name + "'");
			checkState();
			return null;
		}
		return call(attrValue(a), obj, args);
	}

	/** `new type(args)` desde Haxe. */
	public function createInstance(type:EsType, args:Array<Dynamic>):Dynamic
	{
		var r:Dynamic = startInstanceCreation(top != null ? top.caller : null, type, args);
		var f:EsFrame = pendingFrame;
		if (f != null)
		{
			pendingFrame = null;
			r = execute(f);
		}
		checkState();
		return r;
	}

	/** Si quedó una excepción (o un exit) de una llamada, la tira en Haxe. */
	public function checkState():Void
	{
		if (state == NORMAL)
			return;
		var s:Int = state;
		var v:Dynamic = stateValue;
		state = NORMAL;
		stateValue = null;
		if (s == EXITING)
			throw new EsExit(v);
		throw new EsError(v);
	}

	/** Ejecuta una función desde su estado (nueva o pausada por yield) hasta que termina o hace yield. */
	public function execute(frame:EsFrame):Dynamic
	{
		if (nesting >= MAX_NESTING)
			throw error('Stack overflow: too many nested calls from Haxe.');
		#if cpp
		var pos:Float = stackPos();
		if (nesting == 0)
			stackBase = pos;
		else if (stackBase - pos > MAX_STACK)
			throw error('Stack overflow: too many nested calls from Haxe.');
		#end
		frame.stopAfterEnding = true;
		pushFrame(frame);
		nesting++;
		var result:Dynamic = null;
		while (true)
		{
			try
			{
				result = runLoop();
				break;
			}
			catch (e:Dynamic)
			{
				catchError(e);
				if (!unwind())
				{
					result = null;
					break;
				}
			}
		}
		nesting--;
		return result;
	}

	#if cpp
	static inline function stackPos():Float
	{
		var marker:Int = 0;
		return untyped __cpp__('(double)(size_t)&{0}', marker);
	}
	#end

	function catchError(e:Dynamic):Void
	{
		if (Std.isOfType(e, EsExit))
		{
			state = EXITING;
			stateValue = (cast e : EsExit).value;
			return;
		}
		var v:Dynamic;
		if (Std.isOfType(e, EsError))
		{
			var er:EsError = cast e;
			v = er.message != null ? makeException(er.message) : er.value;
		}
		else if (Std.isOfType(e, LangError))
		{
			var le:LangError = cast e;
			var ex:EsException = makeException(le.message);
			if (le.line > 0)
				ex.line = le.line;
			if (le.file != null)
				ex.file = le.file;
			v = ex;
		}
		else if (Std.isOfType(e, haxe.Exception))
			v = makeException('Haxe exception: ' + (cast e : haxe.Exception).message);
		else
			v = makeException('Haxe exception: ' + Std.string(e));
		if (state == NORMAL || state == EXCEPTION)
		{
			state = EXCEPTION;
			stateValue = v;
		}
	}

	/** Busca un catch (o vuelve) después de una excepción o un exit. false = hay que volver. */
	function unwind():Bool
	{
		while (true)
		{
			var f:EsFrame = top;
			if (f.stack.length > 0)
				f.stack.splice(0, f.stack.length);
			if (state == EXCEPTION && f.handler >= 0)
			{
				f.locals[RESULT] = stateValue;
				state = NORMAL;
				stateValue = null;
				f.pc = f.handler;
				return true;
			}
			popFrame();
			if (f.stopAfterEnding)
				return false;
		}
	}

	function pushFrame(f:EsFrame):Void
	{
		if (frameCount >= maxFrames)
			throw error('The number of active functions (' + frameCount + ') reached its limit.');
		f.parent = top;
		top = f;
		frameCount++;
	}

	inline function popFrame():Void
	{
		var f:EsFrame = top;
		top = f.parent;
		f.parent = null;
		frameCount--;
	}

	function runLoop():Dynamic
	{
		var f:EsFrame = top;
		var code:EsCode = f.code;
		var ops:Array<Int> = code.ops;
		var args:Array<Int> = code.args;
		var stack:Array<Dynamic> = f.stack;
		var locals:Array<Dynamic> = f.locals;
		while (true)
		{
			var pc:Int = f.pc;
			if (pc >= ops.length)
			{
				// fin de la función
				var result:Dynamic = locals[RESULT];
				if (f.ctorCall)
				{
					if (result != null)
						warn('Constructors should not return a value.');
					result = locals[THIS];
				}
				popFrame();
				if (f.stopAfterEnding)
					return result;
				var asCaller:Bool = f.callerAsResult;
				f = top;
				code = f.code;
				ops = code.ops;
				args = code.args;
				stack = f.stack;
				locals = f.locals;
				if (asCaller)
					f.initCaller(result);
				else
					stack.push(result);
				if (state != NORMAL)
				{
					if (!unwind())
						return null;
					f = top;
					code = f.code;
					ops = code.ops;
					args = code.args;
					stack = f.stack;
					locals = f.locals;
				}
				continue;
			}
			var op:Int = ops[pc];
			var arg:Int = args[pc];
			f.pc = pc + 1;
			switch (op)
			{
				case EsOp.GET_LOCAL:
					stack.push(locals[arg]);
					continue;
				case EsOp.ASSIGN_LOCAL:
					locals[arg] = stack.pop();
					continue;
				case EsOp.PUSH_NUMBER:
					stack.push(code.nums[arg]);
					continue;
				case EsOp.PUSH_STRING:
					stack.push(code.strs[arg]);
					continue;
				case EsOp.PUSH_BOOL:
					stack.push(arg != 0);
					continue;
				case EsOp.PUSH_VOID:
					stack.push(null);
					continue;
				case EsOp.PUSH_UINT:
					stack.push(arg);
					continue;
				case EsOp.PUSH_UNDEFINED:
					stack.push(EsUndef.U);
					continue;
				case EsOp.PUSH_ID:
					stack.push(new EsIdent(code.strs[arg]));
					continue;
				case EsOp.PUSH_FUNCTION:
					stack.push(code.fns[arg]);
					continue;
				case EsOp.DUP:
					stack.push(stack[stack.length - 1]);
					continue;
				case EsOp.POP:
					stack.pop();
					continue;
				case EsOp.JMP:
					f.pc = arg;
					continue;
				case EsOp.JMP_ON_TRUE:
					if (toBool(stack.pop()))
						f.pc = arg;
					continue;
				case EsOp.JMP_ON_FALSE:
					if (!toBool(stack.pop()))
						f.pc = arg;
					continue;
				case EsOp.JMP_IF_SET:
					var idx:Int = stack.pop();
					if (f.unset == null || !f.unset[idx])
						f.pc = arg;
					continue;
				case EsOp.NOT:
					stack.push(!toBool(stack.pop()));
					continue;
				case EsOp.RESET_LOCAL:
					locals[arg] = null;
					continue;
				case EsOp.GET_STATIC:
					stack.push(f.fn.statics.values[arg]);
					continue;
				case EsOp.SET_STATIC:
					f.fn.statics.values[arg] = stack.pop();
					continue;
				case EsOp.SET_EXCEPTION_HANDLER:
					f.handler = arg;
					continue;
				case EsOp.GET_VARIABLE:
					getVariable(f, code.strs[arg], stack, false);
				case EsOp.FIND_VARIABLE:
					getVariable(f, code.strs[arg], stack, true);
				case EsOp.ASSIGN_VARIABLE:
					assignVariable(f, code.strs[arg], stack.pop());
				case EsOp.GET_ATTRIBUTE:
					var obj:Dynamic = stack.pop();
					var name:String = code.strs[arg];
					var a:EsAttr = lookupAttr(obj, name);
					if (a == null)
					{
						warn("Attribute not found: '" + name + "'");
						stack.push(null);
					}
					else if (a == HOST_ATTR)
						stack.push(lastHostValue);
					else
					{
						if (a.flags & EsFlag.PRIVATE != 0 && !same(f.caller, obj))
							throw error("Cannot access private attribute '" + name + "' from outside of its owning object.");
						stack.push(a.value);
					}
				case EsOp.ASSIGN_ATTRIBUTE:
					var obj:Dynamic = stack.pop();
					var value:Dynamic = stack.pop();
					assignAttribute(f, obj, code.strs[arg], value);
				case EsOp.SET_ATTRIBUTE:
					var flags:Int = stack.pop();
					var obj:Dynamic = stack.pop();
					var value:Dynamic = stack.pop();
					setAttribute(obj, code.strs[arg], value, flags);
				case EsOp.CALL | EsOp.CREATE_INSTANCE:
					var n:Int = arg;
					var hasUndef:Bool = false;
					if (n >= 0x80000)
					{
						n -= 0x100000;
						hasUndef = true;
					}
					if (n < 0)
						n = stack.pop();
					var callArgs:Array<Dynamic> = n == 0 ? [] : stack.splice(stack.length - n, n);
					var r:Dynamic;
					if (op == EsOp.CALL)
					{
						var fn:Dynamic = stack.pop();
						var caller:Dynamic = stack.pop();
						r = startCall(fn, caller, callArgs, hasUndef);
					}
					else
					{
						var t:Dynamic = stack.pop();
						if (hasUndef)
							clearUndef(callArgs);
						if (Std.isOfType(t, EsType))
							r = startInstanceCreation(f.caller, cast t, callArgs);
						else if (t != null && Std.isOfType(t, Class))
							r = flux.scripting.FluxFields.create(t, toHostArgs(callArgs));
						else
							throw error("Can't instantiate object not of type 'Type'");
					}
					var nf:EsFrame = pendingFrame;
					if (nf != null)
					{
						pendingFrame = null;
						pushFrame(nf);
						f = nf;
						code = f.code;
						ops = code.ops;
						args = code.args;
						stack = f.stack;
						locals = f.locals;
					}
					else
						stack.push(r);
				case EsOp.INIT_CALLER:
					if (f.ctorCall)
					{
						var superArgs:Array<Dynamic> = arg == 0 ? [] : stack.splice(stack.length - arg, arg);
						var next:Dynamic = stack.pop();
						var rest:Array<Dynamic> = [];
						while (stack.length > 0)
							rest.push(stack.pop());
						var r:Dynamic = startCall(next, f.caller, superArgs);
						var nf:EsFrame = pendingFrame;
						if (nf != null)
						{
							pendingFrame = null;
							var i:Int = rest.length - 1;
							while (i >= 0)
							{
								nf.stack.push(rest[i]);
								i--;
							}
							nf.ctorCall = true;
							nf.callerAsResult = true;
							pushFrame(nf);
							f = nf;
							code = f.code;
							ops = code.ops;
							args = code.args;
							stack = f.stack;
							locals = f.locals;
						}
						else
						{
							if (r == null)
							{
								if (state == NORMAL)
									throw error('Constructor did not create an Object.');
							}
							else
							{
								initAttributes(r);
								f.initCaller(r);
							}
						}
					}
					else if (arg > 0)
					{
						stack.splice(stack.length - arg, arg);
						warn('Calling constructor function with @(super) attribute as normal function.');
					}
				case EsOp.SYS_CALL:
					sysCall(f, arg & 15, (arg >> 4) - 1, stack);
				case EsOp.BINOP:
					var b:Dynamic = stack.pop();
					var a:Dynamic = stack.pop();
					var r:Dynamic = binop(f, arg, a, b);
					var nf:EsFrame = pendingFrame;
					if (nf != null)
					{
						pendingFrame = null;
						pushFrame(nf);
						f = nf;
						code = f.code;
						ops = code.ops;
						args = code.args;
						stack = f.stack;
						locals = f.locals;
					}
					else
						stack.push(r);
				case EsOp.UNOP:
					var a:Dynamic = stack.pop();
					if (Std.isOfType(a, Float) && !T_NUMBER.customOps)
					{
						var x:Float = a;
						stack.push(-x);
					}
					else
					{
						var r:Dynamic = callMethodStart(a, '_-_pre', []);
						var nf:EsFrame = pendingFrame;
						if (nf != null)
						{
							pendingFrame = null;
							pushFrame(nf);
							f = nf;
							code = f.code;
							ops = code.ops;
							args = code.args;
							stack = f.stack;
							locals = f.locals;
						}
						else
							stack.push(r);
					}
				case EsOp.GET_INDEX:
					var idx:Dynamic = stack.pop();
					var obj:Dynamic = stack.pop();
					if (Std.isOfType(obj, Array) && !T_ARRAY.customOps)
						stack.push(arrayGet(obj, idx));
					else
					{
						var r:Dynamic = callMethodStart(obj, '_get', [idx]);
						var nf:EsFrame = pendingFrame;
						if (nf != null)
						{
							pendingFrame = null;
							pushFrame(nf);
							f = nf;
							code = f.code;
							ops = code.ops;
							args = code.args;
							stack = f.stack;
							locals = f.locals;
						}
						else
							stack.push(r);
					}
				case EsOp.SET_INDEX:
					var value:Dynamic = stack.pop();
					var idx:Dynamic = stack.pop();
					var obj:Dynamic = stack.pop();
					if (Std.isOfType(obj, Array) && !T_ARRAY.customOps)
					{
						arraySet(obj, idx, value);
						stack.push(obj);
					}
					else
					{
						var r:Dynamic = callMethodStart(obj, '_set', [idx, value]);
						var nf:EsFrame = pendingFrame;
						if (nf != null)
						{
							pendingFrame = null;
							pushFrame(nf);
							f = nf;
							code = f.code;
							ops = code.ops;
							args = code.args;
							stack = f.stack;
							locals = f.locals;
						}
						else
							stack.push(r);
					}
				case EsOp.UPDATE:
					update(f, arg, stack);
				case EsOp.ONCE:
					var key:String = code.strs[arg];
					var fnObj:EsUserFn = f.fn;
					if (fnObj.attrs != null && fnObj.attrs.exists(key))
						stack.push(true);
					else
					{
						fnObj.setAttr(key, new EsAttr(null, 0));
						stack.push(false);
					}
				case EsOp.YIELD:
					var value:Dynamic = stack.pop();
					var it:EsYieldIter = new EsYieldIter(T_YIELDITERATOR, f, value);
					popFrame();
					if (f.stopAfterEnding)
						return it;
					f = top;
					code = f.code;
					ops = code.ops;
					args = code.args;
					stack = f.stack;
					locals = f.locals;
					stack.push(it);
				default:
					warn('Unknown Instruction');
			}
			if (state != NORMAL)
			{
				if (!unwind())
					return null;
				f = top;
				code = f.code;
				ops = code.ops;
				args = code.args;
				stack = f.stack;
				locals = f.locals;
			}
		}
	}

	// ---------------------------------------------------------------------
	// llamadas

	/** Empieza una llamada: el resultado, o null y `pendingFrame` si es una función de EScript. */
	function startCall(fn:Dynamic, caller:Dynamic, args:Array<Dynamic>, hasUndef:Bool = false):Dynamic
	{
		pendingFrame = null;
		if (fn == null)
		{
			warn("Cannot use 'void' as a function.");
			return null;
		}
		if (Std.isOfType(fn, EsUserFn))
		{
			pendingFrame = makeFrame(cast fn, caller, args);
			return null;
		}
		if (hasUndef)
			clearUndef(args);
		if (Std.isOfType(fn, EsNative))
			return callNative(cast fn, caller, args);
		if (Std.isOfType(fn, EsBinder))
		{
			var b:EsBinder = cast fn;
			var c:Dynamic = b.objBound ? b.obj : caller;
			return startCall(b.fn, c, b.params.length == 0 ? args : b.params.concat(args));
		}
		if (Std.isOfType(fn, EsObj))
		{
			var a:EsAttr = (cast fn : EsObj).accessAttr('_call', false);
			if (a != null && a.value != null)
				return startCall(a.value, fn, [caller].concat(args));
		}
		else if (isHost(fn))
		{
			if (Reflect.isFunction(fn))
				return fromHost(Reflect.callMethod(caller, fn, toHostArgs(args)));
			if (Std.isOfType(fn, Class))
				return flux.scripting.FluxFields.create(fn, toHostArgs(args));
		}
		else
		{
			var a:EsAttr = typeOf(fn).findTypeAttr('_call');
			if (a != null && a.value != null)
				return startCall(a.value, fn, [caller].concat(args));
		}
		warn("Cannot use '" + toDbg(fn) + "' as a function.");
		return null;
	}

	static function clearUndef(args:Array<Dynamic>):Void
	{
		for (i in 0...args.length)
			if (args[i] != null && Std.isOfType(args[i], EsUndef))
				args[i] = null;
	}

	/** `obj.name(args)`: busca el método y empieza la llamada. */
	function callMethodStart(obj:Dynamic, name:String, args:Array<Dynamic>):Dynamic
	{
		var a:EsAttr = lookupAttr(obj, name);
		if (a == null)
		{
			pendingFrame = null;
			warn("Attribute not found: '" + name + "'");
			return null;
		}
		return startCall(attrValue(a), obj, args);
	}

	function callNative(nat:EsNative, caller:Dynamic, args:Array<Dynamic>):Dynamic
	{
		var n:Int = args.length;
		if (nat.minParams > 0 && n < nat.minParams)
			throw error('Too few parameters: Expected ' + nat.minParams + ', got ' + n + '.');
		if (nat.maxParams >= 0 && n > nat.maxParams)
			warn('Too many parameters: Expected ' + nat.maxParams + ', got ' + n + '.');
		nat.calls++;
		return nat.fn(this, caller, args);
	}

	/** Prepara la llamada a una función de EScript (con los parámetros en sus variables). */
	function makeFrame(fn:EsUserFn, caller:Dynamic, args:Array<Dynamic>):EsFrame
	{
		var nargs:Int = args.length;
		if (nargs < fn.minParams)
			throw error('Too few parameters: Expected ' + fn.minParams + ', got ' + nargs + '.');
		var f:EsFrame = new EsFrame(fn, caller);
		var locals:Array<Dynamic> = f.locals;
		var unset:Array<Bool> = null;
		if (fn.code.hasDefaults)
		{
			unset = [];
			for (i in 0...locals.length)
				unset.push(i >= 3 && i < 3 + fn.paramCount);
			f.unset = unset;
		}
		inline function bind(idx:Int, v:Dynamic):Void
		{
			if (v != null && Std.isOfType(v, EsUndef))
				locals[idx] = null;
			else
			{
				locals[idx] = v;
				if (unset != null)
					unset[idx] = false;
			}
		}
		if (fn.maxParams < 0)
		{
			var mi:Int = fn.multiParam;
			var vi:Int = 0;
			var varIdx:Int = 3;
			var firstMulti:Int = nargs < mi ? nargs : mi;
			while (vi < firstMulti)
			{
				bind(varIdx, args[vi]);
				varIdx++;
				vi++;
			}
			if (fn.code.locals[varIdx] == '')
			{
				// fn(a, ..., b): los valores del medio se ignoran
				varIdx++;
				var skip:Int = nargs + 1 + mi - fn.paramCount;
				if (skip > vi)
					vi = skip;
				while (vi < nargs)
				{
					bind(varIdx, args[vi]);
					vi++;
					varIdx++;
				}
			}
			else if (vi >= nargs)
			{
				locals[3 + mi] = [];
				if (unset != null)
					unset[3 + mi] = false;
			}
			else
			{
				var end:Int = nargs + 1 + mi - fn.paramCount;
				var arr:Array<Dynamic> = [];
				while (vi < end)
				{
					var v:Dynamic = args[vi];
					arr.push(v != null && Std.isOfType(v, EsUndef) ? null : v);
					vi++;
				}
				locals[varIdx] = arr;
				if (unset != null)
					unset[varIdx] = false;
				varIdx++;
				while (vi < nargs)
				{
					bind(varIdx, args[vi]);
					vi++;
					varIdx++;
				}
			}
		}
		else if (nargs > fn.maxParams)
		{
			warn('Too many parameters given: Expected ' + fn.maxParams + ', got ' + nargs + '.');
			for (i in 0...fn.maxParams)
				bind(3 + i, args[i]);
		}
		else
		{
			for (i in 0...nargs)
				bind(3 + i, args[i]);
		}
		return f;
	}

	/** Empieza `new type(args)` (startInstanceCreation). */
	function startInstanceCreation(callingObj:Dynamic, type:EsType, args:Array<Dynamic>):Dynamic
	{
		pendingFrame = null;
		var ctors:Array<Dynamic> = [];
		var t:EsType = type;
		while (t != null)
		{
			var a:EsAttr = t.attrs.get('_constructor');
			if (a != null)
			{
				if (ctors.length == 0 && a.isPrivate())
				{
					var ct:EsType = Std.isOfType(callingObj, EsType) ? cast callingObj : null;
					if (!t.isBaseOf(ct))
						throw error("Can't instantiate Type with private _contructor.");
				}
				ctors.push(a.value);
				if (Std.isOfType(a.value, EsNative))
					break;
			}
			t = t.base;
		}
		if (ctors.length > 0)
		{
			var r:Dynamic = startCall(ctors[0], type, args);
			var nf:EsFrame = pendingFrame;
			if (nf != null)
			{
				var i:Int = ctors.length - 1;
				while (i >= 1)
				{
					nf.stack.push(ctors[i]);
					i--;
				}
				nf.ctorCall = true;
				return null;
			}
			if (r != null)
			{
				initAttributes(r);
				return r;
			}
		}
		if (state == NORMAL)
			throw error('Constructor failed to create an object.');
		return null;
	}

	/** Los atributos @(init) de un objeto nuevo. */
	public function initAttributes(obj:Dynamic):Void
	{
		if (!Std.isOfType(obj, EsObj) || Std.isOfType(obj, EsType))
			return;
		var o:EsObj = cast obj;
		if (o.attrs == null)
			return;
		var keys:Array<String> = null;
		for (k in o.attrs.keys())
			if (o.attrs.get(k).isInit())
			{
				if (keys == null)
					keys = [];
				keys.push(k);
			}
		if (keys == null)
			return;
		for (k in keys)
		{
			var a:EsAttr = o.attrs.get(k);
			if (Std.isOfType(a.value, EsType))
				a.value = createInstance(cast a.value, []);
			else
				a.value = call(a.value, null, []);
		}
	}

	// ---------------------------------------------------------------------
	// variables y atributos

	function getVariable(f:EsFrame, name:String, stack:Array<Dynamic>, withCaller:Bool):Void
	{
		var c:Dynamic = f.caller;
		if (c != null)
		{
			var a:EsAttr = lookupAttr(c, name);
			if (a != null)
			{
				if (withCaller)
					stack.push(c);
				stack.push(attrValue(a));
				return;
			}
		}
		var g:EsAttr = globals.attrs.get(name);
		if (g != null)
		{
			if (withCaller)
				stack.push(globals);
			stack.push(g.value);
			return;
		}
		if (parent != null)
		{
			var v:Dynamic = hostGet(parent, name);
			if (v != null)
			{
				if (withCaller)
					stack.push(parent);
				stack.push(fromHost(v));
				return;
			}
		}
		if (withCaller)
		{
			warn("Variable '" + name + "' not found: ");
			stack.push(null);
		}
		else
			warn("Variable not found: '" + name + "'");
		stack.push(null);
	}

	function assignVariable(f:EsFrame, name:String, value:Dynamic):Void
	{
		var c:Dynamic = f.caller;
		if (c != null)
		{
			if (Std.isOfType(c, EsObj))
			{
				var a:EsAttr = (cast c : EsObj).accessAttr(name, false);
				if (a != null)
				{
					if (a.isConst())
						throw error("Cannot assign to const attribute '" + name + "'.");
					a.value = value;
					return;
				}
			}
			else if (isHost(c))
			{
				if (hostHas(c, name))
				{
					hostSet(c, name, value);
					return;
				}
			}
			else
			{
				var a:EsAttr = typeOf(c).findTypeAttr(name);
				if (a != null)
				{
					if (a.isConst())
						throw error("Cannot assign to const attribute '" + name + "'.");
					a.value = value;
					return;
				}
			}
		}
		var g:EsAttr = globals.attrs.get(name);
		if (g != null)
		{
			if (g.isConst())
				throw error("Cannot assign to const attribute '" + name + "'.");
			g.value = value;
			return;
		}
		if (parent != null && hostHas(parent, name))
		{
			hostSet(parent, name, value);
			return;
		}
		warn("Attribute not found: '" + name + "'");
	}

	function assignAttribute(f:EsFrame, obj:Dynamic, name:String, value:Dynamic):Void
	{
		var a:EsAttr;
		if (Std.isOfType(obj, EsObj))
			a = (cast obj : EsObj).accessAttr(name, false);
		else if (isHost(obj))
		{
			hostSet(obj, name, value);
			return;
		}
		else
			a = typeOf(obj).findTypeAttr(name);
		if (a == null)
		{
			warn("Attribute not found: '" + name + "'");
			return;
		}
		if (a.flags & (EsFlag.CONST | EsFlag.PRIVATE) != 0)
		{
			if (a.isConst())
				throw error("Cannot assign to const attribute '" + name + "'.");
			if (a.isPrivate() && !same(f.caller, obj))
				throw error("Cannot access private attribute '" + name + "' from outside of its owning object.");
		}
		a.value = value;
	}

	/** `obj.name @(flags) := value` */
	public function setAttribute(obj:Dynamic, name:String, value:Dynamic, flags:Int):Bool
	{
		if (flags & EsFlag.OVERRIDE != 0)
		{
			var existing:EsAttr = null;
			try
				existing = lookupAttr(obj, name)
			catch (e:Dynamic) {}
			if (existing == null)
				warn('Attribute marked with @(override) does not override.');
		}
		if (flags & EsFlag.TYPE != 0 && !Std.isOfType(obj, EsType))
			warn("Setting type attribute '" + name + "' to an object which is no Type.");
		if (Std.isOfType(obj, EsObj))
		{
			if ((cast obj : EsObj).setAttr(name, new EsAttr(value, flags)))
				return true;
		}
		else if (isHost(obj))
		{
			hostSet(obj, name, value);
			return true;
		}
		warn("Could not set attribute '" + name + "'.");
		return false;
	}

	/** El atributo `name` de un valor (o null). Para los objetos de Haxe devuelve HOST_ATTR. */
	public function lookupAttr(obj:Dynamic, name:String):EsAttr
	{
		if (obj == null)
			return T_VOID.findTypeAttr(name);
		if (Std.isOfType(obj, EsObj))
			return (cast obj : EsObj).accessAttr(name, false);
		if (Std.isOfType(obj, String))
			return T_STRING.findTypeAttr(name);
		if (Std.isOfType(obj, Bool))
			return T_BOOL.findTypeAttr(name);
		if (Std.isOfType(obj, Float))
			return T_NUMBER.findTypeAttr(name);
		if (Std.isOfType(obj, Array))
		{
			var a:EsAttr = T_ARRAY.findTypeAttr(name);
			if (a == null)
			{
				// arr.length y los métodos de Haxe
				var v:Dynamic = hostGet(obj, name);
				if (v != null)
				{
					lastHostValue = v;
					return HOST_ATTR;
				}
			}
			return a;
		}
		if (Std.isOfType(obj, EsMap))
			return T_MAP.findTypeAttr(name);
		if (Std.isOfType(obj, EsIdent))
			return T_IDENTIFIER.findTypeAttr(name);
		var v:Dynamic = hostGet(obj, name);
		if (v != null)
		{
			lastHostValue = fromHost(v);
			return HOST_ATTR;
		}
		return T_HOST.findTypeAttr(name);
	}

	public inline function attrValue(a:EsAttr):Dynamic
		return a == HOST_ATTR ? lastHostValue : a.value;

	/** El valor de `obj.name` (o null), para las librerías. */
	public function getAttrValue(obj:Dynamic, name:String):Dynamic
	{
		var a:EsAttr = lookupAttr(obj, name);
		return a == null ? null : attrValue(a);
	}

	// ---------------------------------------------------------------------
	// objetos de Haxe

	public static function isEsValue(v:Dynamic):Bool
	{
		return v == null || Std.isOfType(v, EsObj) || Std.isOfType(v, String) || Std.isOfType(v, Bool) || Std.isOfType(v, Float)
			|| Std.isOfType(v, Array) || Std.isOfType(v, EsMap) || Std.isOfType(v, EsIdent) || Std.isOfType(v, EsUndef);
	}

	public static inline function isHost(v:Dynamic):Bool
		return !isEsValue(v);

	public function hostGet(obj:Dynamic, name:String):Dynamic
	{
		try
		{
			return flux.scripting.FluxFields.get(obj, name);
		}
		catch (e:Dynamic)
		{
			return null;
		}
	}

	function hostHas(obj:Dynamic, name:String):Bool
	{
		if (Reflect.hasField(obj, name))
			return true;
		return hostGet(obj, name) != null;
	}

	function hostSet(obj:Dynamic, name:String, value:Dynamic):Void
		flux.scripting.FluxFields.set(obj, name, toHost(value));

	/** Un valor de Haxe para EScript (casi siempre el mismo). */
	public inline function fromHost(v:Dynamic):Dynamic
		return v;

	/** Avisa un error de una función del script que llamó el juego (la pone EsInterp). */
	public var onCallbackError:Dynamic->Void = null;

	/** Una función del script que llama el juego (un tween, un timer...): los errores se avisan y no cierran el juego. */
	function callFromHost(fn:Dynamic, args:Array<Dynamic>):Dynamic
	{
		try
		{
			return toHost(call(fn, null, args));
		}
		catch (e:Dynamic)
		{
			if (onCallbackError == null)
				throw e;
			onCallbackError(e);
			return null;
		}
	}

	/** Un valor de EScript para Haxe: los Map pasan a objetos y las funciones a funciones de Haxe. */
	public function toHost(v:Dynamic):Dynamic
	{
		if (v == null)
			return null;
		if (Std.isOfType(v, EsMap))
		{
			var m:EsMap = cast v;
			var o:Dynamic = {};
			for (k in m.keys())
				Reflect.setField(o, k, toHost(m.get(k)));
			return o;
		}
		if (Std.isOfType(v, EsUserFn) || Std.isOfType(v, EsNative) || Std.isOfType(v, EsBinder))
		{
			var fn:Dynamic = v;
			return Reflect.makeVarArgs(function(args:Array<Dynamic>):Dynamic return callFromHost(fn, args));
		}
		if (Std.isOfType(v, EsUndef))
			return null;
		return v;
	}

	public function toHostArgs(args:Array<Dynamic>):Array<Dynamic>
		return [for (a in args) toHost(a)];

	// ---------------------------------------------------------------------
	// operadores

	function binop(f:EsFrame, code:Int, a:Dynamic, b:Dynamic):Dynamic
	{
		pendingFrame = null;
		if (Std.isOfType(a, Float) && !T_NUMBER.customOps)
		{
			var x:Float = a;
			switch (code)
			{
				case 0:
					return x + paramNum(b);
				case 1:
					return x - paramNum(b);
				case 2:
					return x * paramNum(b);
				case 3:
					var d:Float = paramNum(b);
					if (d == 0)
						throw error('Division by zero');
					return x / d;
				case 4:
					var d:Float = paramNum(b);
					if (d == 0)
						throw error('Modulo with zero');
					return modulo(x, d);
				case 5:
					return x < paramNum(b);
				case 6:
					return x > paramNum(b);
				case 7:
					return x <= paramNum(b);
				case 8:
					return x >= paramNum(b);
				case 9:
					return x == toNumber(b);
				case 10:
					return x != toNumber(b);
				case 11:
					return b != null && Std.isOfType(b, Float) && !Std.isOfType(b, Bool) && x == (b : Float);
				case 12:
					return !(b != null && Std.isOfType(b, Float) && !Std.isOfType(b, Bool) && x == (b : Float));
				case 13:
					return toInt32(x) & paramInt(b);
				case 14:
					return toInt32(x) | paramInt(b);
				case 15:
					return toInt32(x) ^ paramInt(b);
				case 16:
					return matches(x, paramNum(b));
				default:
			}
		}
		else if (Std.isOfType(a, String) && !T_STRING.customOps)
		{
			var s:String = a;
			switch (code)
			{
				case 0:
					return s + toStr(b);
				case 2:
					return repeat(s, paramInt(b));
				case 5:
					return s < toStr(b);
				case 6:
					return s > toStr(b);
				case 7:
					return s <= toStr(b);
				case 8:
					return s >= toStr(b);
				case 9:
					return b != null && s == stringData(b);
				case 10:
					return !(b != null && s == stringData(b));
				case 11:
					return b != null && Std.isOfType(b, String) && s == (b : String);
				case 12:
					return !(b != null && Std.isOfType(b, String) && s == (b : String));
				default:
			}
		}
		else if (Std.isOfType(a, Bool) && !T_BOOL.customOps)
		{
			var x:Bool = a;
			switch (code)
			{
				case 9:
					return x == toBool(b);
				case 10:
					return x != toBool(b);
				case 11:
					return b != null && Std.isOfType(b, Bool) && x == (b : Bool);
				case 12:
					return !(b != null && Std.isOfType(b, Bool) && x == (b : Bool));
				case 13:
					return x && toBool(b);
				case 14:
					return x || toBool(b);
				case 15:
					return x != toBool(b);
				default:
			}
		}
		// a."op"(b)
		var name:String = EsOp.BINOPS[code];
		var attr:EsAttr = lookupAttr(a, name);
		if (attr == null)
		{
			warn("Attribute not found: '" + name + "'");
			return null;
		}
		return startCall(attrValue(attr), a, [b]);
	}

	/** `x op= y`, `++x`, `x--`... con el valor nuevo guardado donde estaba (los números y textos de Haxe no se pueden cambiar). */
	function update(f:EsFrame, arg:Int, stack:Array<Dynamic>):Void
	{
		var kind:Int = arg & 7;
		var opIdx:Int = (arg >> 3) & 15;
		var post:Bool = (arg >> 7) & 1 == 1;
		var idx:Int = arg >> 8;
		var hasRhs:Bool = opIdx < 8;
		var rhs:Dynamic = hasRhs ? stack.pop() : null;
		var code:EsCode = f.code;
		var obj:Dynamic = null;
		var key:Dynamic = null;
		var current:Dynamic = null;
		switch (kind)
		{
			case EsOp.U_NONE:
				current = stack.pop();
			case EsOp.U_LOCAL:
				current = f.locals[idx];
			case EsOp.U_STATIC:
				current = f.fn.statics.values[idx];
			case EsOp.U_VAR:
				var tmp:Array<Dynamic> = [];
				getVariable(f, code.strs[idx], tmp, false);
				current = tmp[0];
			case EsOp.U_ATTR:
				obj = stack.pop();
				var name:String = code.strs[idx];
				var a:EsAttr = lookupAttr(obj, name);
				if (a == null)
					warn("Attribute not found: '" + name + "'");
				else if (a == HOST_ATTR)
					current = lastHostValue;
				else
				{
					if (a.isPrivate() && !same(f.caller, obj))
						throw error("Cannot access private attribute '" + name + "' from outside of its owning object.");
					current = a.value;
				}
			case EsOp.U_INDEX:
				key = stack.pop();
				obj = stack.pop();
				if (Std.isOfType(obj, Array) && !T_ARRAY.customOps)
					current = arrayGet(obj, key);
				else
					current = callMember(obj, '_get', [key]);
		}
		var isValue:Bool = current != null && (Std.isOfType(current, Float) || Std.isOfType(current, String) || Std.isOfType(current, Bool));
		var result:Dynamic;
		var stored:Dynamic;
		if (isValue)
		{
			var nv:Dynamic = valueUpdate(current, opIdx, rhs);
			stored = nv;
			result = post ? current : nv;
		}
		else
		{
			// un objeto: su método cambia el objeto
			var opName:String = EsOp.UPDATE_OPS[opIdx];
			if (opIdx >= 8)
				opName += post ? '_post' : '_pre';
			stack.push(callMember(current, opName, hasRhs ? [rhs] : []));
			return;
		}
		switch (kind)
		{
			case EsOp.U_LOCAL:
				f.locals[idx] = stored;
			case EsOp.U_STATIC:
				f.fn.statics.values[idx] = stored;
			case EsOp.U_VAR:
				storeVariableValue(f, code.strs[idx], stored);
			case EsOp.U_ATTR:
				storeAttributeValue(obj, code.strs[idx], stored);
			case EsOp.U_INDEX:
				if (Std.isOfType(obj, Array) && !T_ARRAY.customOps)
					arraySet(obj, key, stored);
				else
					callMember(obj, '_set', [key, stored]);
			default:
		}
		stack.push(result);
	}

	/** El valor nuevo de un número, texto o bool con el operador de UPDATE_OPS. */
	function valueUpdate(current:Dynamic, opIdx:Int, rhs:Dynamic):Dynamic
	{
		var opName:String = EsOp.UPDATE_OPS[opIdx];
		var t:EsType = typeOf(current);
		if (t.customOps)
		{
			// el operador lo cambió el script: se llama y se guarda lo que devuelve
			var name:String = opIdx >= 8 ? opName + '_pre' : opName;
			return callMember(current, name, opIdx < 8 ? [rhs] : []);
		}
		if (Std.isOfType(current, Float) && !Std.isOfType(current, Bool))
		{
			var x:Float = current;
			switch (opIdx)
			{
				case 0:
					return x + paramNum(rhs);
				case 1:
					return x - paramNum(rhs);
				case 2:
					return x * paramNum(rhs);
				case 3:
					var d:Float = paramNum(rhs);
					if (d == 0)
						throw error('Division by zero');
					return x / d;
				case 4:
					var d:Float = paramNum(rhs);
					if (d == 0)
						throw error('Modulo with zero');
					return modulo(x, d);
				case 5:
					return toInt32(x) & paramInt(rhs);
				case 6:
					return toInt32(x) ^ paramInt(rhs);
				case 7:
					return toInt32(x) | paramInt(rhs);
				case 8:
					return x + 1;
				case 9:
					return x - 1;
				default:
			}
		}
		else if (Std.isOfType(current, String))
		{
			var s:String = current;
			switch (opIdx)
			{
				case 0:
					return s + toStr(rhs);
				case 2:
					return repeat(s, paramInt(rhs));
				default:
			}
		}
		else if (Std.isOfType(current, Bool))
		{
			var b:Bool = current;
			switch (opIdx)
			{
				case 5:
					return b && toBool(rhs);
				case 7:
					return b || toBool(rhs);
				default:
			}
		}
		var name:String = opIdx >= 8 ? opName + '_pre' : opName;
		warn("Attribute not found: '" + name + "'");
		return null;
	}

	/** Guarda el valor nuevo de `x += ...` (como lo cambiaría EScript: sin mirar const). */
	function storeVariableValue(f:EsFrame, name:String, value:Dynamic):Void
	{
		var c:Dynamic = f.caller;
		if (c != null)
		{
			if (Std.isOfType(c, EsObj))
			{
				var a:EsAttr = (cast c : EsObj).accessAttr(name, false);
				if (a != null)
				{
					a.value = value;
					return;
				}
			}
			else if (isHost(c) && hostHas(c, name))
			{
				hostSet(c, name, value);
				return;
			}
		}
		var g:EsAttr = globals.attrs.get(name);
		if (g != null)
		{
			g.value = value;
			return;
		}
		if (parent != null && hostHas(parent, name))
			hostSet(parent, name, value);
	}

	function storeAttributeValue(obj:Dynamic, name:String, value:Dynamic):Void
	{
		if (Std.isOfType(obj, EsObj))
		{
			var a:EsAttr = (cast obj : EsObj).accessAttr(name, false);
			if (a != null)
				a.value = value;
		}
		else if (isHost(obj))
			hostSet(obj, name, value);
		else
		{
			var a:EsAttr = typeOf(obj).findTypeAttr(name);
			if (a != null)
				a.value = value;
		}
	}

	// ---------------------------------------------------------------------
	// llamadas del sistema (SYS_CALL)

	function sysCall(f:EsFrame, id:Int, n:Int, stack:Array<Dynamic>):Void
	{
		if (n < 0)
			n = stack.pop();
		var p:Array<Dynamic> = n == 0 ? [] : stack.splice(stack.length - n, n);
		switch (id)
		{
			case EsOp.SYS_CREATE_ARRAY:
				clearUndef(p);
				stack.push(p);
			case EsOp.SYS_CREATE_MAP:
				if (n % 2 == 1)
					warn('Map: Last parameter ignored!');
				var m:EsMap = new EsMap();
				var i:Int = 0;
				while (i + 1 < n)
				{
					mapSet(m, p[i], p[i + 1]);
					i += 2;
				}
				stack.push(m);
			case EsOp.SYS_THROW_TYPE_EXCEPTION:
				var s:StringBuf = new StringBuf();
				s.add('Parameter check failed! \nValue: ' + toDbg(p[n - 1]) + '\nConstraints: ');
				for (i in 0...n - 1)
				{
					if (i > 0)
						s.add(' || ');
					s.add(toDbg(p[i]));
				}
				throw error(s.toString());
			case EsOp.SYS_THROW:
				throw new EsError(n > 0 ? p[0] : null);
			case EsOp.SYS_EXIT:
				throw new EsExit(n > 0 ? p[0] : null);
			case EsOp.SYS_GET_ITERATOR:
				stack.push(getIterator(p[0]));
			case EsOp.SYS_TEST_ARRAY_PARAMETER_CONSTRAINTS:
				var values:Dynamic = p[n - 1];
				if (!Std.isOfType(values, Array))
					throw error('Expected Array.');
				for (v in (values : Array<Dynamic>))
				{
					var ok:Bool = false;
					for (i in 0...n - 1)
						if (toBool(callMember(p[i], '_checkConstraint', [v])))
						{
							ok = true;
							break;
						}
					if (!ok)
					{
						var s:StringBuf = new StringBuf();
						s.add('Parameter check failed! \nValue: ' + toDbg(v) + '\nConstraints: ');
						for (i in 0...n - 1)
						{
							if (i > 0)
								s.add(' || ');
							s.add(toDbg(p[i]));
						}
						throw error(s.toString());
					}
				}
				stack.push(null);
			case EsOp.SYS_EXPAND_PARAMS_ON_STACK:
				var numParams:Int = p[0];
				var tmp:Array<Dynamic> = [];
				var i:Int = n - 1;
				while (i > 0)
				{
					var steps:Int = p[i];
					for (_ in 0...steps)
						tmp.push(stack.pop());
					var exp:Dynamic = stack.pop();
					if (!Std.isOfType(exp, Array))
						throw error('Can only expand Arrays (got ' + toDbg(exp) + ').');
					var arr:Array<Dynamic> = cast exp;
					numParams += arr.length - 1;
					var k:Int = arr.length - 1;
					while (k >= 0)
					{
						tmp.push(arr[k]);
						k--;
					}
					i--;
				}
				while (tmp.length > 0)
					stack.push(tmp.pop());
				stack.push(numParams);
			case EsOp.SYS_CASE_TEST:
				var decision:Dynamic = stack.pop();
				if (equals(p[0], decision))
					stack.push(true);
				else
				{
					stack.push(decision);
					stack.push(false);
				}
			default:
				throw error('(internal) Unknown systemCall #' + id + '.');
		}
	}

	/** El iterador de un foreach. */
	public function getIterator(v:Dynamic):Dynamic
	{
		var it:Dynamic = null;
		if (Std.isOfType(v, Array))
			it = new EsArrayIter(T_ITERATOR, cast v);
		else if (Std.isOfType(v, EsMap))
			it = new EsMapIter(T_ITERATOR, cast v);
		else if (Std.isOfType(v, EsYieldIter))
			it = v;
		else if (v != null && isHost(v) && hostGet(v, 'iterator') != null)
		{
			var items:Array<Dynamic> = [];
			var hit:Iterator<Dynamic> = (cast v).iterator();
			for (x in hit)
				items.push(x);
			it = new EsArrayIter(T_ITERATOR, items);
		}
		else
			it = callMember(v, 'getIterator', []);
		if (it == null)
			throw error("Could not get iterator from '" + toDbg(v) + "'");
		return it;
	}

	// ---------------------------------------------------------------------
	// conversiones y comparaciones

	public function typeOf(v:Dynamic):EsType
	{
		if (v == null)
			return T_VOID;
		if (Std.isOfType(v, EsObj))
			return (cast v : EsObj).type;
		if (Std.isOfType(v, String))
			return T_STRING;
		if (Std.isOfType(v, Bool))
			return T_BOOL;
		if (Std.isOfType(v, Float))
			return T_NUMBER;
		if (Std.isOfType(v, Array))
			return T_ARRAY;
		if (Std.isOfType(v, EsMap))
			return T_MAP;
		if (Std.isOfType(v, EsIdent))
			return T_IDENTIFIER;
		return T_HOST;
	}

	/** getTypeName() */
	public function typeNameOf(v:Dynamic):String
	{
		if (v == null)
			return 'Void';
		if (Std.isOfType(v, EsObj))
			return (cast v : EsObj).typeName();
		if (Std.isOfType(v, String))
			return 'String';
		if (Std.isOfType(v, Bool))
			return 'Bool';
		if (Std.isOfType(v, Float))
			return 'Number';
		if (Std.isOfType(v, Array))
			return 'Array';
		if (Std.isOfType(v, EsMap))
			return 'Map';
		if (Std.isOfType(v, EsIdent))
			return 'Identifier';
		return LangHost.typeName(v);
	}

	public static inline function toBool(v:Dynamic):Bool
	{
		if (v == null)
			return false;
		if (Std.isOfType(v, Bool))
			return (v : Bool);
		return true;
	}

	/** toDouble() */
	public function toNumber(v:Dynamic):Float
	{
		if (v == null)
			return 0;
		if (Std.isOfType(v, Bool))
			return (v : Bool) ? 1 : 0;
		if (Std.isOfType(v, Float))
			return (v : Float);
		if (Std.isOfType(v, String))
			return parseNumber(v, true);
		return 0;
	}

	/** Un parámetro que tiene que ser número (avisa si no lo es, como to<double>). */
	public inline function paramNum(v:Dynamic):Float
	{
		if (v != null && Std.isOfType(v, Float) && !Std.isOfType(v, Bool))
			return (v : Float);
		return paramNumSlow(v);
	}

	function paramNumSlow(v:Dynamic):Float
	{
		if (v != null && Std.isOfType(v, String))
			return parseNumber(v, true);
		warn('Converting ' + toDbg(v) + ' to Number.');
		return toNumber(v);
	}

	public inline function paramInt(v:Dynamic):Int
		return toInt32(paramNum(v));

	/** static_cast<int>: corta hacia 0. */
	public static function toInt32(x:Float):Int
	{
		if (Math.isNaN(x))
			return 0;
		if (x >= 2147483647.0)
			return 2147483647;
		if (x <= -2147483648.0)
			return -2147483647 - 1;
		return Std.int(x);
	}

	public static function modulo(a:Float, m:Float):Float
	{
		var am:Float = a / m;
		return a - (am < 0 ? Math.fceil(am) : Math.ffloor(am)) * m;
	}

	static function f32(x:Float):Float
		return haxe.io.FPHelper.i32ToFloat(haxe.io.FPHelper.floatToI32(x));

	/** Number::matches: igual con la precisión de un float. */
	public static function matches(a:Float, b:Float):Bool
	{
		var u:Float = f32(a);
		var v:Float = f32(b);
		var d:Float = f32(Math.abs(f32(v - u)));
		var m:Float = Math.min(Math.abs(u), Math.abs(v));
		return d <= f32(1.1920928955078125e-7 * m);
	}

	public static function repeat(s:String, n:Int):String
	{
		if (n <= 0 || s.length == 0)
			return '';
		var b:StringBuf = new StringBuf();
		for (_ in 0...n)
			b.add(s);
		return b.toString();
	}

	/** StringUtils::readNumber */
	public static function parseNumber(s:String, checkSign:Bool):Float
	{
		var i:Int = 0;
		var len:Int = s.length;
		inline function at(p:Int):Int
			return p < len ? StringTools.fastCodeAt(s, p) : 0;
		inline function digit(c:Int):Bool
			return c >= '0'.code && c <= '9'.code;
		var neg:Bool = false;
		if (checkSign && at(0) == '-'.code && digit(at(1)))
		{
			neg = true;
			i = 1;
		}
		var c:Int = at(i);
		var value:Float = 0.0;
		if (c == '0'.code && (at(i + 1) == 'x'.code || at(i + 1) == 'X'.code))
		{
			i += 2;
			while (true)
			{
				var d:Int = at(i);
				var v:Int = if (digit(d)) d - '0'.code else if (d >= 'a'.code && d <= 'f'.code) d - 'a'.code + 10 else if (d >= 'A'.code
					&& d <= 'F'.code) d - 'A'.code + 10 else -1;
				if (v < 0)
					break;
				value = value * 16 + v;
				i++;
			}
		}
		else if (c == '0'.code && (at(i + 1) == 'b'.code || at(i + 1) == 'B'.code))
		{
			i += 2;
			while (at(i) == '0'.code || at(i) == '1'.code)
			{
				value = value * 2 + (at(i) - '0'.code);
				i++;
			}
		}
		else if (digit(c))
		{
			var start:Int = i;
			var dot:Bool = false;
			i++;
			while (true)
			{
				var d:Int = at(i);
				if (digit(d))
					i++;
				else if (d == '.'.code && !dot && digit(at(i + 1)))
				{
					dot = true;
					i++;
				}
				else if ((d == 'e'.code || d == 'E'.code) && (at(i + 1) == '+'.code || at(i + 1) == '-'.code))
					i += 2;
				else
					break;
			}
			value = Std.parseFloat(s.substring(start, i));
			if (Math.isNaN(value))
				value = 0;
		}
		return neg ? -value : value;
	}

	/** Cómo se escribe un número (std::ostream << double: %g con 6 cifras). */
	public static function numToStr(x:Float):String
	{
		if (Math.isNaN(x))
			return 'nan';
		if (!Math.isFinite(x))
			return x > 0 ? 'inf' : '-inf';
		if (x == 0)
			return 1 / x < 0 ? '-0' : '0';
		if (x == Math.ffloor(x) && Math.abs(x) < 1e6)
			return Std.string(Std.int(x));
		return formatG(x, 6);
	}

	static function pow10(k:Int):Float
	{
		var r:Float = 1.0;
		var b:Float = 10.0;
		var n:Int = k < 0 ? -k : k;
		while (n > 0)
		{
			if (n & 1 == 1)
				r *= b;
			b *= b;
			n >>= 1;
		}
		return k < 0 ? 1 / r : r;
	}

	/** Escala |x| a `prec` cifras: [cifras, exponente]. */
	static function sigDigits(ax:Float, prec:Int):{digits:Float, exp:Int}
	{
		var e:Int = Math.floor(Math.log(ax) / Math.log(10));
		for (_ in 0...3)
		{
			var k:Int = prec - 1 - e;
			var scaled:Float = k >= 0 ? ax * pow10(k) : ax / pow10(-k);
			var d:Float = Math.fround(scaled);
			if (d >= pow10(prec))
			{
				e++;
				continue;
			}
			if (d < pow10(prec - 1))
			{
				e--;
				continue;
			}
			return {digits: d, exp: e};
		}
		var k:Int = prec - 1 - e;
		return {digits: Math.fround(k >= 0 ? ax * pow10(k) : ax / pow10(-k)), exp: e};
	}

	/** Las cifras de un entero (exacto hasta 2^53). */
	public static function intDigits(v:Float):String
	{
		if (v < 2147483647.0)
			return Std.string(Std.int(v));
		var s:String = '';
		var x:Float = Math.ffloor(v);
		while (x >= 1)
		{
			var d:Int = Std.int(x - Math.ffloor(x / 10) * 10);
			s = String.fromCharCode('0'.code + d) + s;
			x = Math.ffloor(x / 10);
		}
		return s == '' ? '0' : s;
	}

	static function trimZeros(s:String):String
	{
		var e:Int = s.length;
		while (e > 0 && s.charAt(e - 1) == '0')
			e--;
		return s.substr(0, e);
	}

	public static function formatG(x:Float, prec:Int):String
	{
		var neg:Bool = x < 0;
		var ax:Float = neg ? -x : x;
		var sd = sigDigits(ax, prec);
		var ds:String = intDigits(sd.digits);
		var e:Int = sd.exp;
		var out:String;
		if (e < -4 || e >= prec)
		{
			var rest:String = trimZeros(ds.substr(1));
			var mant:String = ds.charAt(0) + (rest.length > 0 ? '.' + rest : '');
			var es:String = Std.string(e < 0 ? -e : e);
			if (es.length < 2)
				es = '0' + es;
			out = mant + 'e' + (e < 0 ? '-' : '+') + es;
		}
		else if (e >= 0)
		{
			var intPart:String = ds.substr(0, e + 1);
			var frac:String = trimZeros(ds.substr(e + 1));
			out = frac.length > 0 ? intPart + '.' + frac : intPart;
		}
		else
		{
			out = '0.' + StringTools.lpad('', '0', -e - 1) + trimZeros(ds);
		}
		return neg ? '-' + out : out;
	}

	/** %.{prec}f */
	public static function formatFixed(x:Float, prec:Int):String
	{
		if (Math.isNaN(x))
			return 'nan';
		if (!Math.isFinite(x))
			return x > 0 ? 'inf' : '-inf';
		var neg:Bool = x < 0 || (x == 0 && 1 / x < 0);
		var ax:Float = Math.abs(x);
		var scaled:Float = Math.fround(ax * pow10(prec));
		var digits:String = intDigits(scaled);
		while (digits.length <= prec)
			digits = '0' + digits;
		var intPart:String = digits.substr(0, digits.length - prec);
		var frac:String = digits.substr(digits.length - prec);
		return (neg ? '-' : '') + intPart + (prec > 0 ? '.' + frac : '');
	}

	/** %.{prec}e */
	public static function formatSci(x:Float, prec:Int):String
	{
		if (Math.isNaN(x))
			return 'nan';
		if (!Math.isFinite(x))
			return x > 0 ? 'inf' : '-inf';
		var neg:Bool = x < 0;
		var ax:Float = Math.abs(x);
		var mant:String;
		var e:Int = 0;
		if (ax == 0)
			mant = prec > 0 ? '0.' + StringTools.lpad('', '0', prec) : '0';
		else
		{
			var sd = sigDigits(ax, prec + 1);
			var ds:String = intDigits(sd.digits);
			e = sd.exp;
			mant = ds.charAt(0) + (prec > 0 ? '.' + ds.substr(1) : '');
		}
		var es:String = Std.string(e < 0 ? -e : e);
		if (es.length < 2)
			es = '0' + es;
		return (neg ? '-' : '') + mant + 'e' + (e < 0 ? '-' : '+') + es;
	}

	public function hexId(o:EsObj):String
		return '0x' + StringTools.hex(o.uid).toLowerCase();

	static var arrayIds:haxe.ds.ObjectMap<Dynamic, Int>;
	static var nextArrayId:Int = 0x10000;

	static function objectId(v:Dynamic):String
	{
		if (arrayIds == null)
			arrayIds = new haxe.ds.ObjectMap();
		var id:Null<Int> = arrayIds.get(v);
		if (id == null)
		{
			id = nextArrayId++;
			arrayIds.set(v, id);
		}
		return '0x' + StringTools.hex(id).toLowerCase();
	}

	/** toString() */
	public function toStr(v:Dynamic):String
	{
		if (v == null)
			return 'void';
		if (Std.isOfType(v, String))
			return v;
		if (Std.isOfType(v, Bool))
			return (v : Bool) ? 'true' : 'false';
		if (Std.isOfType(v, Float))
			return numToStr(v);
		if (Std.isOfType(v, EsIdent))
			return (cast v : EsIdent).name;
		if (Std.isOfType(v, EsException))
			return (cast v : EsException).describe();
		if (Std.isOfType(v, EsObj))
		{
			var o:EsObj = cast v;
			var s:String = '#';
			var pn:Dynamic = null;
			try
				pn = getAttrValue(o, '_printableName')
			catch (e:Dynamic) {}
			if (pn != null && (Std.isOfType(pn, String) || Std.isOfType(pn, EsIdent)))
				s += toStr(pn) + ':';
			return s + o.typeName() + ':' + hexId(o);
		}
		if (Std.isOfType(v, Array))
			return '#Array:' + objectId(v);
		if (Std.isOfType(v, EsMap))
			return '#Map:' + objectId(v);
		if (Std.isOfType(v, EsUndef))
			return 'undefined';
		return Std.string(v);
	}

	/** toDbgString() */
	public function toDbg(v:Dynamic):String
	{
		if (v != null && Std.isOfType(v, String))
			return '"' + v + '"';
		if (Std.isOfType(v, EsUserFn))
		{
			var fn:EsUserFn = cast v;
			if (fn.line < 0)
				return toStr(v) + '_(' + fn.file + ')';
			var code:String = fn.getCode();
			var brace:Int = code.indexOf('{');
			return (brace >= 0 ? code.substr(0, brace) : code) + '{...}_(' + fn.file + ':' + fn.line + ')';
		}
		if (Std.isOfType(v, EsBinder))
		{
			var b:EsBinder = cast v;
			return '(' + (b.objBound ? toStr(b.obj) : '?') + '->' + (b.fn != null ? toDbg(b.fn) : '?') + ')';
		}
		return toStr(v);
	}

	/** El texto de un parámetro para comparar textos (objToStringData). */
	inline function stringData(v:Dynamic):String
		return toStr(v);

	/** La comparación propia de cada tipo (rt_isEqual de `a`), sin llamar a "==". */
	public function rtEqual(a:Dynamic, b:Dynamic):Bool
	{
		if (a == null)
			return b == null;
		if (Std.isOfType(a, Bool))
			return (a : Bool) == toBool(b);
		if (Std.isOfType(a, Float))
			return (a : Float) == toNumber(b);
		if (Std.isOfType(a, String))
			return b != null && (a : String) == stringData(b);
		if (Std.isOfType(a, EsIdent))
			return b != null && Std.isOfType(b, EsIdent) && (cast a : EsIdent).name == (cast b : EsIdent).name;
		if (Std.isOfType(a, Array))
		{
			var x:Array<Dynamic> = cast a;
			if (b != null && Std.isOfType(b, Array))
			{
				var y:Array<Dynamic> = cast b;
				if (x.length != y.length)
					return false;
				for (i in 0...x.length)
					if (!equals(x[i], y[i]))
						return false;
				return true;
			}
			if (b != null && Std.isOfType(b, EsMap))
			{
				var m:EsMap = cast b;
				if (m.count() != x.length)
					return false;
				for (i in 0...x.length)
					if (!equals(x[i], m.get(toStr(i))))
						return false;
				return true;
			}
			return false;
		}
		if (Std.isOfType(a, EsMap))
		{
			var m:EsMap = cast a;
			if (b != null && Std.isOfType(b, EsMap))
			{
				var m2:EsMap = cast b;
				if (m.count() != m2.count())
					return false;
				for (k in m.keys())
					if (!equals(m.get(k), m2.get(k)))
						return false;
				return true;
			}
			if (b != null && Std.isOfType(b, Array))
			{
				var y:Array<Dynamic> = cast b;
				if (m.count() != y.length)
					return false;
				for (k in m.keys())
				{
					var i:Int = Std.int(toNumber(m.getEntry(k).key));
					if (i < 0 || i >= y.length || !equals(m.get(k), y[i]))
						return false;
				}
				return true;
			}
			return false;
		}
		return same(a, b);
	}

	/** Object::isEqual: llama al "==" de `a` (que puede ser del script). */
	public function equals(a:Dynamic, b:Dynamic):Bool
	{
		if (a == null || Std.isOfType(a, Float) || Std.isOfType(a, String) || Std.isOfType(a, Bool))
		{
			if (!typeOf(a).customOps)
				return rtEqual(a, b);
		}
		var attr:EsAttr = lookupAttr(a, '==');
		if (attr == null)
			return rtEqual(a, b);
		var fn:Dynamic = attrValue(attr);
		if (fn == equalsNative)
			return rtEqual(a, b);
		return toBool(call(fn, a, [b]));
	}

	/** El "==" de Object (para saber si el script lo cambió). */
	public var equalsNative:EsNative;

	/** === */
	public function identical(a:Dynamic, b:Dynamic):Bool
	{
		var t:EsType = typeOf(a);
		if (t.callByValue)
			return b != null && typeOf(b) == t && equals(a, b);
		return same(a, b);
	}

	/** El mismo objeto. */
	public static function same(a:Dynamic, b:Dynamic):Bool
	{
		if (a == null)
			return b == null;
		if (b == null)
			return false;
		if (Std.isOfType(a, EsObj))
			return Std.isOfType(b, EsObj) && (cast a : EsObj) == (cast b : EsObj);
		if (Std.isOfType(a, Array))
			return Std.isOfType(b, Array) && (cast a : Array<Dynamic>) == (cast b : Array<Dynamic>);
		if (Std.isOfType(a, EsMap))
			return Std.isOfType(b, EsMap) && (cast a : EsMap) == (cast b : EsMap);
		if (Std.isOfType(a, Bool))
			return Std.isOfType(b, Bool) && (a : Bool) == (b : Bool);
		if (Std.isOfType(a, Float))
			return Std.isOfType(b, Float) && !Std.isOfType(b, Bool) && (a : Float) == (b : Float);
		if (Std.isOfType(a, String))
			return Std.isOfType(b, String) && (a : String) == (b : String);
		if (Std.isOfType(a, EsIdent))
			return Std.isOfType(b, EsIdent) && (cast a : EsIdent) == (cast b : EsIdent);
		if (isEsValue(b))
			return false;
		return a == b;
	}

	// ---------------------------------------------------------------------
	// colecciones

	public function arrayGet(arr:Array<Dynamic>, idx:Dynamic):Dynamic
	{
		var i:Float = Std.isOfType(idx, Float) && !Std.isOfType(idx, Bool) ? (idx : Float) : toNumber(idx);
		if (i < 0 || i >= arr.length || Math.isNaN(i))
			return null;
		return arr[Std.int(i)];
	}

	public function arraySet(arr:Array<Dynamic>, idx:Dynamic, value:Dynamic):Void
	{
		var f:Float = Std.isOfType(idx, Float) && !Std.isOfType(idx, Bool) ? (idx : Float) : toNumber(idx);
		if (f < 0 || Math.isNaN(f) || f > 100000000)
			return;
		var i:Int = Std.int(f);
		while (arr.length < i)
			arr.push(null);
		arr[i] = value;
	}

	public function mapSet(m:EsMap, key:Dynamic, value:Dynamic):Void
	{
		if (key == null)
			return;
		m.set(toStr(key), key, value);
	}

	// ---------------------------------------------------------------------
	// errores y avisos

	public function currentLine():Int
		return top != null ? top.currentLine() : -1;

	public function currentFile():String
		return top != null ? top.fn.file : '';

	public function makeException(msg:String):EsException
	{
		var ex:EsException = new EsException(T_EXCEPTION, msg);
		ex.line = currentLine();
		ex.file = currentFile();
		if (addStackInfo)
			ex.stackInfo = stackInfo();
		return ex;
	}

	/** Un error de EScript para tirar desde Haxe: `throw vm.error("...")`. */
	public function error(msg:String):EsError
		return new EsError(makeException(msg));

	public function stackInfo():String
	{
		var s:StringBuf = new StringBuf();
		s.add('\n\n----------------------\nCall stack:');
		var f:EsFrame = top;
		var nr:Int = 0;
		while (f != null && nr < 30)
		{
			nr++;
			var line:Int = f.currentLine();
			s.add('\n\n' + nr + '.\t(' + f.fn.file + ':' + line + ')');
			if (line > 0 && f.fn.source != null)
			{
				var lines:Array<String> = f.fn.source.split('\n');
				if (line - 1 < lines.length)
					s.add("\nCode:\t'" + StringTools.trim(lines[line - 1]) + "'");
			}
			s.add('\nFun:\t' + (f.caller != null ? toStr(f.caller) : 'undefined') + ' -> ' + toDbg(f.fn));
			if (f.handler >= 0)
				s.add('\n\\_____Catches_exceptions_____/');
			if (f.stopAfterEnding)
				s.add('\n\n---');
			f = f.parent;
		}
		if (f != null)
			s.add('\n\n ... ');
		s.add('\n\n----------------------\n');
		return s.toString();
	}

	/** Un aviso (si setTreatWarningsAsError está activo, es una excepción). */
	public function warn(msg:String):Void
	{
		var where:String = top != null ? " ('" + top.fn.file + "':~" + currentLine() + ')' : '';
		if (treatWarningsAsError)
		{
			if (state == NORMAL)
			{
				state = EXCEPTION;
				stateValue = makeException(msg + where);
			}
			return;
		}
		if (warningHandler != null)
			warningHandler(msg + where);
	}

	/** Un aviso del parser (con su archivo y línea). */
	public function warnAt(msg:String, file:String, line:Int):Void
	{
		var where:String = " ('" + file + "':~" + line + ')';
		if (treatWarningsAsError)
		{
			if (state == NORMAL)
			{
				state = EXCEPTION;
				var ex:EsException = makeException(msg + where);
				ex.file = file;
				ex.line = line;
				stateValue = ex;
			}
			return;
		}
		if (warningHandler != null)
			warningHandler(msg + where);
	}

	/** Lo que escribe out(...). */
	public function output(text:String):Void
	{
		if (outputHandler != null)
			outputHandler(text);
	}

	public static inline function copyValue(v:Dynamic):Dynamic
		return v;
}
