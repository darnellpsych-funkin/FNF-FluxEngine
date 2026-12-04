package flux.langs.escript;

import flux.langs.escript.EsAst;
import flux.langs.escript.EsValues;

/** Las instrucciones de la máquina de EScript (Instruction.h, más algunas propias). */
class EsOp
{
	public static inline var ASSIGN_ATTRIBUTE:Int = 0;
	public static inline var ASSIGN_LOCAL:Int = 1;
	public static inline var ASSIGN_VARIABLE:Int = 2;
	public static inline var CALL:Int = 3;
	public static inline var CREATE_INSTANCE:Int = 4;
	public static inline var DUP:Int = 5;
	public static inline var FIND_VARIABLE:Int = 6;
	public static inline var GET_ATTRIBUTE:Int = 7;
	public static inline var GET_VARIABLE:Int = 8;
	public static inline var GET_LOCAL:Int = 9;
	public static inline var INIT_CALLER:Int = 10;
	public static inline var JMP:Int = 11;
	public static inline var JMP_IF_SET:Int = 12;
	public static inline var JMP_ON_TRUE:Int = 13;
	public static inline var JMP_ON_FALSE:Int = 14;
	public static inline var NOT:Int = 15;
	public static inline var POP:Int = 16;
	public static inline var PUSH_BOOL:Int = 17;
	public static inline var PUSH_ID:Int = 18;
	public static inline var PUSH_FUNCTION:Int = 19;
	public static inline var PUSH_NUMBER:Int = 20;
	public static inline var PUSH_STRING:Int = 21;
	public static inline var PUSH_UINT:Int = 22;
	public static inline var PUSH_UNDEFINED:Int = 23;
	public static inline var PUSH_VOID:Int = 24;
	public static inline var RESET_LOCAL:Int = 25;
	public static inline var SET_ATTRIBUTE:Int = 26;
	public static inline var SET_EXCEPTION_HANDLER:Int = 27;
	public static inline var SYS_CALL:Int = 28;
	public static inline var YIELD:Int = 29;
	// propias
	public static inline var GET_STATIC:Int = 30;
	public static inline var SET_STATIC:Int = 31;
	public static inline var BINOP:Int = 32;
	public static inline var UNOP:Int = 33;
	public static inline var UPDATE:Int = 34;
	public static inline var GET_INDEX:Int = 35;
	public static inline var SET_INDEX:Int = 36;
	public static inline var ONCE:Int = 37;

	// SYS_CALL
	public static inline var SYS_CREATE_ARRAY:Int = 0;
	public static inline var SYS_CREATE_MAP:Int = 1;
	public static inline var SYS_THROW_TYPE_EXCEPTION:Int = 2;
	public static inline var SYS_THROW:Int = 3;
	public static inline var SYS_EXIT:Int = 4;
	public static inline var SYS_GET_ITERATOR:Int = 5;
	public static inline var SYS_TEST_ARRAY_PARAMETER_CONSTRAINTS:Int = 6;
	public static inline var SYS_EXPAND_PARAMS_ON_STACK:Int = 7;
	public static inline var SYS_CASE_TEST:Int = 8;

	/** El número de parámetros está en la pila. */
	public static inline var DYNAMIC:Int = -1;

	/** Los operadores binarios con camino rápido (BINOP). */
	public static final BINOPS:Array<String> = [
		'+', '-', '*', '/', '%', '<', '>', '<=', '>=', '==', '!=', '===', '!==', '&', '|', '^', '~=', '---|>', '->'
	];

	/** UPDATE: +=, -=, ... ++, -- */
	public static final UPDATE_OPS:Array<String> = ['+=', '-=', '*=', '/=', '%=', '&=', '^=', '|=', '++', '--'];

	public static inline var U_NONE:Int = 0;
	public static inline var U_LOCAL:Int = 1;
	public static inline var U_STATIC:Int = 2;
	public static inline var U_VAR:Int = 3;
	public static inline var U_ATTR:Int = 4;
	public static inline var U_INDEX:Int = 5;

	public static inline function sysArg(id:Int, n:Int):Int
		return id | ((n + 1) << 4);

	public static inline function updateArg(kind:Int, op:Int, post:Bool, idx:Int):Int
		return kind | (op << 3) | ((post ? 1 : 0) << 7) | (idx << 8);
}

private class Setting
{
	public static inline var VARS:Int = 0;
	public static inline var BREAK:Int = 1;
	public static inline var CONTINUE:Int = 2;
	public static inline var EXCEPTION:Int = 3;

	public var kind:Int;
	public var marker:Int;

	/** nombre -> lugar (>= 0 local, <= -2 estática) */
	public var vars:Map<String, Int>;

	public function new(kind:Int, marker:Int)
	{
		this.kind = kind;
		this.marker = marker;
	}
}

private class FnCtx
{
	public var code:EsCode;
	public var parent:FnCtx;
	public var statics:EsStaticData;
	public var settings:Array<Setting> = [];
	public var line:Int = -1;
	public var markers:Array<Int> = [];
	public var usesStatics:Bool = false;
	public var onceCounter:Int = 0;
	public var collectors:Array<Array<Int>> = [];

	public function new(code:EsCode, parent:FnCtx, statics:EsStaticData)
	{
		this.code = code;
		this.parent = parent;
		this.statics = statics;
	}
}

/**
 * Compila el árbol a instrucciones (Compiler.cpp de EScript 0.7.2).
 */
class EsCompiler
{
	/** Marcas de salto (se cambian por posiciones al final). */
	static inline var MARKER_BASE:Int = 0x40000000;

	/** "Salir de la función" (return). */
	static inline var END_TARGET:Int = 0x3FFFFFFF;

	static inline var NO_HANDLER:Int = -1;

	var vm:EsVM;
	var file:String;
	var source:String;
	var multiCounter:Int = 0;

	function new(vm:EsVM, file:String, source:String)
	{
		this.vm = vm;
		this.file = file;
		this.source = source;
	}

	/**
	 * Compila el código de un archivo (o de eval) a una función sin parámetros que
	 * devuelve el valor de la última sentencia. `exportLocals`: no borra las variables
	 * de arriba al final (para leerlas después).
	 */
	public static function compileScript(vm:EsVM, root:EsBlock, source:String, file:String, ?injectedStatics:Array<String>,
			exportLocals:Bool = false):EsUserFn
	{
		var c:EsCompiler = new EsCompiler(vm, file, source);
		var fn:EsUserFn = new EsUserFn(vm.T_USERFUNCTION);
		fn.code = new EsCode();
		fn.file = file;
		fn.source = source;
		fn.line = -1;
		var ctx:FnCtx = new FnCtx(fn.code, null, new EsStaticData());
		if (injectedStatics != null && injectedStatics.length > 0)
		{
			var s:Setting = new Setting(Setting.VARS, -1);
			s.vars = new Map();
			for (name in injectedStatics)
				s.vars.set(name, -(ctx.statics.declare(name) + 2));
			ctx.settings.push(s);
		}
		c.compileBlock(ctx, root, true, exportLocals);
		c.emit(ctx, EsOp.ASSIGN_LOCAL, 2);
		c.finalize(ctx);
		fn.statics = ctx.statics;
		return fn;
	}

	// ---------------------------------------------------------------------

	inline function emit(ctx:FnCtx, op:Int, arg:Int = 0):Void
	{
		ctx.code.ops.push(op);
		ctx.code.args.push(arg);
		ctx.code.lines.push(ctx.line);
	}

	inline function createMarker(ctx:FnCtx):Int
	{
		ctx.markers.push(-1);
		return MARKER_BASE + ctx.markers.length - 1;
	}

	inline function setMarker(ctx:FnCtx, marker:Int):Void
		ctx.markers[marker - MARKER_BASE] = ctx.code.ops.length;

	function finalize(ctx:FnCtx):Void
	{
		var code:EsCode = ctx.code;
		for (i in 0...code.ops.length)
		{
			switch (code.ops[i])
			{
				case EsOp.JMP | EsOp.JMP_IF_SET | EsOp.JMP_ON_TRUE | EsOp.JMP_ON_FALSE | EsOp.SET_EXCEPTION_HANDLER:
					var a:Int = code.args[i];
					if (a == END_TARGET)
						code.args[i] = code.ops.length;
					else if (a >= MARKER_BASE)
						code.args[i] = ctx.markers[a - MARKER_BASE];
				default:
			}
		}
	}

	function error(ctx:FnCtx, msg:String):Dynamic
		throw new LangError('Compiler: ' + msg, ctx.line, file);

	function currentMarker(ctx:FnCtx, kind:Int):Int
	{
		var i:Int = ctx.settings.length - 1;
		while (i >= 0)
		{
			var s:Setting = ctx.settings[i];
			if (s.kind == kind)
				return s.marker;
			i--;
		}
		return -1;
	}

	/** El lugar de una variable: >= 0 local, <= -2 estática, -1 no declarada. */
	function varLocation(ctx:FnCtx, name:String):Int
	{
		var i:Int = ctx.settings.length - 1;
		while (i >= 0)
		{
			var s:Setting = ctx.settings[i];
			if (s.kind == Setting.VARS)
			{
				var l:Null<Int> = s.vars.get(name);
				if (l != null)
					return l;
			}
			i--;
		}
		// las estáticas de las funciones de afuera también se ven
		var c:FnCtx = ctx.parent;
		while (c != null)
		{
			var j:Int = c.settings.length - 1;
			while (j >= 0)
			{
				var s:Setting = c.settings[j];
				if (s.kind == Setting.VARS)
				{
					var l:Null<Int> = s.vars.get(name);
					if (l != null && l <= -2)
						return l;
				}
				j--;
			}
			c = c.parent;
		}
		return -1;
	}

	function pushVars(ctx:FnCtx, block:EsBlock):Void
	{
		var s:Setting = new Setting(Setting.VARS, -1);
		s.vars = new Map();
		for (name in block.vars)
		{
			var idx:Int = ctx.code.declareLocal(name);
			s.vars.set(name, idx);
			if (ctx.collectors.length > 0)
				ctx.collectors[ctx.collectors.length - 1].push(idx);
		}
		for (name in block.statics)
			s.vars.set(name, -(ctx.statics.declare(name) + 2));
		ctx.settings.push(s);
	}

	function resetVars(ctx:FnCtx, block:EsBlock):Void
	{
		for (name in block.vars)
		{
			var l:Int = varLocation(ctx, name);
			if (l >= 0)
				emit(ctx, EsOp.RESET_LOCAL, l);
		}
	}

	/** Las variables locales que hay que borrar al saltar hasta la marca `kind` (break/continue). */
	function collectLocals(ctx:FnCtx, kind:Int):Array<Int>
	{
		var result:Array<Int> = [];
		var i:Int = ctx.settings.length - 1;
		while (i >= 0)
		{
			var s:Setting = ctx.settings[i];
			if (s.kind == Setting.VARS)
				for (l in s.vars)
					if (l >= 0)
						result.push(l);
			if (s.kind == kind)
				break;
			i--;
		}
		return result;
	}

	inline function setLine(ctx:FnCtx, line:Int):Void
		if (line >= 0) ctx.line = line;

	// ---------------------------------------------------------------------
	// bloques y sentencias

	function compileBlock(ctx:FnCtx, block:EsBlock, asExpr:Bool, keepVars:Bool = false):Void
	{
		var hasVars:Bool = block.hasVars();
		if (hasVars)
			pushVars(ctx, block);
		var n:Int = block.stmts.length;
		if (asExpr && n == 0)
			emit(ctx, EsOp.PUSH_VOID);
		for (i in 0...n)
		{
			var s:EsStmt = block.stmts[i];
			if (asExpr && i == n - 1)
				addStmtAsExpr(ctx, s);
			else
				addStmt(ctx, s);
		}
		if (hasVars)
		{
			if (!keepVars)
				resetVars(ctx, block);
			ctx.settings.pop();
		}
	}

	function addStmtAsExpr(ctx:FnCtx, s:EsStmt):Void
	{
		if (s == null)
		{
			emit(ctx, EsOp.PUSH_VOID);
			return;
		}
		switch (s.s)
		{
			case SExpr(e):
				setLine(ctx, s.line);
				addExpr(ctx, e);
			default:
				addStmt(ctx, s);
				emit(ctx, EsOp.PUSH_VOID);
		}
	}

	function addStmt(ctx:FnCtx, s:EsStmt):Void
	{
		if (s == null)
			return;
		setLine(ctx, s.line);
		switch (s.s)
		{
			case SExpr(e):
				addExprStmt(ctx, e);
			case SBlock(b):
				compileBlock(ctx, b, false);
			case SIf(cond, then, els):
				var elseMarker:Int = createMarker(ctx);
				addExpr(ctx, cond);
				emit(ctx, EsOp.JMP_ON_FALSE, elseMarker);
				addStmt(ctx, then);
				if (els != null)
				{
					var endMarker:Int = createMarker(ctx);
					emit(ctx, EsOp.JMP, endMarker);
					setMarker(ctx, elseMarker);
					addStmt(ctx, els);
					setMarker(ctx, endMarker);
				}
				else
					setMarker(ctx, elseMarker);
			case SLoop(init, pre, post, incr, body, els):
				var loopBegin:Int = createMarker(ctx);
				var loopEnd:Int = createMarker(ctx);
				var loopContinue:Int = createMarker(ctx);
				var loopElse:Int = createMarker(ctx);
				if (init != null)
					addStmt(ctx, init);
				setMarker(ctx, loopBegin);
				if (pre != null)
				{
					addExpr(ctx, pre);
					emit(ctx, EsOp.JMP_ON_FALSE, loopElse);
				}
				ctx.settings.push(new Setting(Setting.BREAK, loopEnd));
				ctx.settings.push(new Setting(Setting.CONTINUE, loopContinue));
				addStmt(ctx, body);
				ctx.settings.pop();
				ctx.settings.pop();
				setMarker(ctx, loopContinue);
				if (post != null)
				{
					addExpr(ctx, post);
					emit(ctx, EsOp.JMP_ON_TRUE, loopBegin);
				}
				else
				{
					if (incr != null)
						addStmt(ctx, incr);
					emit(ctx, EsOp.JMP, loopBegin);
				}
				setMarker(ctx, loopElse);
				if (els != null)
					addStmt(ctx, els);
				setMarker(ctx, loopEnd);
			case SSwitch(decision, block, cases):
				var endMarker:Int = createMarker(ctx);
				addExpr(ctx, decision);
				var hasVars:Bool = block.hasVars();
				if (hasVars)
					pushVars(ctx, block);
				var defaultMarker:Int = endMarker;
				var caseMarkers:Array<{index:Int, marker:Int}> = [];
				for (c in cases)
				{
					var m:Int = createMarker(ctx);
					caseMarkers.push({index: c.index, marker: m});
					if (c.expr != null)
					{
						addExpr(ctx, c.expr);
						emit(ctx, EsOp.SYS_CALL, EsOp.sysArg(EsOp.SYS_CASE_TEST, 1));
						emit(ctx, EsOp.JMP_ON_TRUE, m);
					}
					else
						defaultMarker = m;
				}
				emit(ctx, EsOp.POP);
				emit(ctx, EsOp.JMP, defaultMarker);
				ctx.settings.push(new Setting(Setting.BREAK, endMarker));
				var ci:Int = 0;
				for (i in 0...block.stmts.length)
				{
					while (ci < caseMarkers.length && caseMarkers[ci].index == i)
						setMarker(ctx, caseMarkers[ci++].marker);
					addStmt(ctx, block.stmts[i]);
				}
				while (ci < caseMarkers.length)
					setMarker(ctx, caseMarkers[ci++].marker);
				setMarker(ctx, endMarker);
				if (hasVars)
				{
					resetVars(ctx, block);
					ctx.settings.pop();
				}
				ctx.settings.pop();
			case STry(body, catchBlock, varName):
				var catchMarker:Int = createMarker(ctx);
				var endMarker:Int = createMarker(ctx);
				ctx.settings.push(new Setting(Setting.EXCEPTION, catchMarker));
				emit(ctx, EsOp.SET_EXCEPTION_HANDLER, catchMarker);
				var collected:Array<Int> = [];
				ctx.collectors.push(collected);
				compileBlock(ctx, body, false);
				ctx.collectors.pop();
				ctx.settings.pop();
				emit(ctx, EsOp.SET_EXCEPTION_HANDLER, handlerArg(ctx));
				emit(ctx, EsOp.JMP, endMarker);
				setMarker(ctx, catchMarker);
				emit(ctx, EsOp.SET_EXCEPTION_HANDLER, handlerArg(ctx));
				for (l in collected)
					emit(ctx, EsOp.RESET_LOCAL, l);
				var varIdx:Int = -1;
				if (varName != null)
				{
					var s:Setting = new Setting(Setting.VARS, -1);
					s.vars = new Map();
					varIdx = ctx.code.declareLocal(varName);
					s.vars.set(varName, varIdx);
					ctx.settings.push(s);
					emit(ctx, EsOp.GET_LOCAL, 2);
					emit(ctx, EsOp.ASSIGN_LOCAL, varIdx);
				}
				emit(ctx, EsOp.RESET_LOCAL, 2);
				compileBlock(ctx, catchBlock, false);
				if (varName != null)
				{
					emit(ctx, EsOp.RESET_LOCAL, varIdx);
					ctx.settings.pop();
				}
				setMarker(ctx, endMarker);
			case SBreak:
				var target:Int = currentMarker(ctx, Setting.BREAK);
				if (target < 0)
					error(ctx, "'break' outside a loop.");
				for (l in collectLocals(ctx, Setting.BREAK))
					emit(ctx, EsOp.RESET_LOCAL, l);
				emit(ctx, EsOp.JMP, target);
			case SContinue:
				var target:Int = currentMarker(ctx, Setting.CONTINUE);
				if (target < 0)
					error(ctx, "'continue' outside a loop.");
				for (l in collectLocals(ctx, Setting.CONTINUE))
					emit(ctx, EsOp.RESET_LOCAL, l);
				emit(ctx, EsOp.JMP, target);
			case SReturn(e):
				if (e != null)
				{
					addExpr(ctx, e);
					emit(ctx, EsOp.ASSIGN_LOCAL, 2);
				}
				emit(ctx, EsOp.JMP, END_TARGET);
			case SExit(e):
				if (e != null)
					addExpr(ctx, e);
				emit(ctx, EsOp.SYS_CALL, EsOp.sysArg(EsOp.SYS_EXIT, e != null ? 1 : 0));
			case SThrow(e):
				if (e != null)
					addExpr(ctx, e);
				emit(ctx, EsOp.SYS_CALL, EsOp.sysArg(EsOp.SYS_THROW, e != null ? 1 : 0));
			case SYield(e):
				if (e != null)
					addExpr(ctx, e);
				else
					emit(ctx, EsOp.PUSH_VOID);
				emit(ctx, EsOp.YIELD);
			case SOnce(stmt):
				var skip:Int = createMarker(ctx);
				emit(ctx, EsOp.ONCE, ctx.code.str('___once_' + (ctx.onceCounter++)));
				emit(ctx, EsOp.JMP_ON_TRUE, skip);
				addStmt(ctx, stmt);
				setMarker(ctx, skip);
		}
	}

	inline function handlerArg(ctx:FnCtx):Int
	{
		var m:Int = currentMarker(ctx, Setting.EXCEPTION);
		return m < 0 ? NO_HANDLER : m;
	}

	/** Una expresión como sentencia (sin dejar nada en la pila). */
	function addExprStmt(ctx:FnCtx, e:EsExpr):Void
	{
		switch (e.e)
		{
			case EAssign(LVar(name), value):
				// x = valor; (sin DUP + POP)
				setLine(ctx, e.line);
				var l:Int = varLocation(ctx, name);
				if (l >= 0)
				{
					addExpr(ctx, value);
					setLine(ctx, e.line);
					emit(ctx, EsOp.ASSIGN_LOCAL, l);
					return;
				}
			default:
		}
		addExpr(ctx, e);
		emit(ctx, EsOp.POP);
	}

	// ---------------------------------------------------------------------
	// expresiones (cada una deja un valor en la pila)

	function addExpr(ctx:FnCtx, e:EsExpr):Void
	{
		setLine(ctx, e.line);
		switch (e.e)
		{
			case EBool(b):
				emit(ctx, EsOp.PUSH_BOOL, b ? 1 : 0);
			case ENum(n):
				emit(ctx, EsOp.PUSH_NUMBER, ctx.code.num(n));
			case EStr(s):
				emit(ctx, EsOp.PUSH_STRING, ctx.code.str(s));
			case EVoid:
				emit(ctx, EsOp.PUSH_VOID);
			case EIdValue(name):
				emit(ctx, EsOp.PUSH_ID, ctx.code.str(name));
			case EVar(name):
				var l:Int = varLocation(ctx, name);
				if (l >= 0)
					emit(ctx, EsOp.GET_LOCAL, l);
				else if (l <= -2)
				{
					ctx.usesStatics = true;
					emit(ctx, EsOp.GET_STATIC, -l - 2);
				}
				else
					emit(ctx, EsOp.GET_VARIABLE, ctx.code.str(name));
			case EAttr(obj, name):
				addExpr(ctx, obj);
				setLine(ctx, e.line);
				emit(ctx, EsOp.GET_ATTRIBUTE, ctx.code.str(name));
			case EIndex(obj, index):
				addExpr(ctx, obj);
				addExpr(ctx, index);
				setLine(ctx, e.line);
				emit(ctx, EsOp.GET_INDEX);
			case ECall(fn, args, expand):
				compileCall(ctx, e, fn, args, expand, false);
			case ENew(type, args, expand):
				compileCall(ctx, e, type, args, expand, true);
			case EArray(items, expand):
				for (item in items)
					addExpr(ctx, item);
				setLine(ctx, e.line);
				var n:Int = addExpansion(ctx, items.length, expand);
				emit(ctx, EsOp.SYS_CALL, EsOp.sysArg(EsOp.SYS_CREATE_ARRAY, n));
			case EMap(entries):
				for (item in entries)
					addExpr(ctx, item);
				setLine(ctx, e.line);
				emit(ctx, EsOp.SYS_CALL, EsOp.sysArg(EsOp.SYS_CREATE_MAP, entries.length));
			case ENot(a):
				addExpr(ctx, a);
				emit(ctx, EsOp.NOT);
			case EOr(a, b):
				var marker:Int = createMarker(ctx);
				var endMarker:Int = createMarker(ctx);
				addExpr(ctx, a);
				emit(ctx, EsOp.JMP_ON_TRUE, marker);
				addExpr(ctx, b);
				emit(ctx, EsOp.JMP_ON_TRUE, marker);
				emit(ctx, EsOp.PUSH_BOOL, 0);
				emit(ctx, EsOp.JMP, endMarker);
				setMarker(ctx, marker);
				emit(ctx, EsOp.PUSH_BOOL, 1);
				setMarker(ctx, endMarker);
			case EAnd(a, b):
				var marker:Int = createMarker(ctx);
				var endMarker:Int = createMarker(ctx);
				addExpr(ctx, a);
				emit(ctx, EsOp.JMP_ON_FALSE, marker);
				addExpr(ctx, b);
				emit(ctx, EsOp.JMP_ON_FALSE, marker);
				emit(ctx, EsOp.PUSH_BOOL, 1);
				emit(ctx, EsOp.JMP, endMarker);
				setMarker(ctx, marker);
				emit(ctx, EsOp.PUSH_BOOL, 0);
				setMarker(ctx, endMarker);
			case ECond(cond, a, b):
				var elseMarker:Int = createMarker(ctx);
				var endMarker:Int = createMarker(ctx);
				addExpr(ctx, cond);
				emit(ctx, EsOp.JMP_ON_FALSE, elseMarker);
				addExpr(ctx, a);
				emit(ctx, EsOp.JMP, endMarker);
				setMarker(ctx, elseMarker);
				addExpr(ctx, b);
				setMarker(ctx, endMarker);
			case EBin(op, a, b):
				var code:Int = EsOp.BINOPS.indexOf(op);
				addExpr(ctx, a);
				if (code >= 0)
				{
					addExpr(ctx, b);
					setLine(ctx, e.line);
					emit(ctx, EsOp.BINOP, code);
				}
				else
				{
					// a."op"(b)
					emit(ctx, EsOp.DUP);
					setLine(ctx, e.line);
					emit(ctx, EsOp.GET_ATTRIBUTE, ctx.code.str(op));
					addExpr(ctx, b);
					setLine(ctx, e.line);
					emit(ctx, EsOp.CALL, 1);
				}
			case EPre(op, a):
				addExpr(ctx, a);
				setLine(ctx, e.line);
				if (op == '_-')
					emit(ctx, EsOp.UNOP, 0);
				else
				{
					emit(ctx, EsOp.DUP);
					emit(ctx, EsOp.GET_ATTRIBUTE, ctx.code.str(op + '_pre'));
					emit(ctx, EsOp.CALL, 0);
				}
			case EPost(op, a):
				addExpr(ctx, a);
				setLine(ctx, e.line);
				emit(ctx, EsOp.DUP);
				emit(ctx, EsOp.GET_ATTRIBUTE, ctx.code.str(op + '_post'));
				emit(ctx, EsOp.CALL, 0);
			case EUpdate(lv, target, op, rhs, post):
				compileUpdate(ctx, e, lv, target, op, rhs, post);
			case EAssign(lv, value):
				compileAssign(ctx, e, lv, value);
			case ESet(obj, name, value, flags):
				addExpr(ctx, value);
				setLine(ctx, e.line);
				emit(ctx, EsOp.DUP);
				addExpr(ctx, obj);
				setLine(ctx, e.line);
				emit(ctx, EsOp.PUSH_UINT, flags);
				emit(ctx, EsOp.SET_ATTRIBUTE, ctx.code.str(name));
			case EFn(def):
				var fn:EsUserFn = compileFunction(ctx, def);
				ctx.code.fns.push(fn);
				setLine(ctx, e.line);
				emit(ctx, EsOp.PUSH_FUNCTION, ctx.code.fns.length - 1);
			case EBlockExpr(block):
				compileBlock(ctx, block, true);
			case EParen(inner):
				addExpr(ctx, inner);
			case EGetIterator(value):
				addExpr(ctx, value);
				setLine(ctx, e.line);
				emit(ctx, EsOp.SYS_CALL, EsOp.sysArg(EsOp.SYS_GET_ITERATOR, 1));
		}
	}

	/** Los parámetros `x...`: devuelve el número de parámetros (o DYNAMIC). */
	function addExpansion(ctx:FnCtx, count:Int, expand:Array<Int>):Int
	{
		if (expand.length == 0)
			return count;
		emit(ctx, EsOp.PUSH_UINT, count);
		for (k in 0...expand.length)
		{
			var next:Int = k + 1 < expand.length ? expand[k + 1] : count;
			emit(ctx, EsOp.PUSH_UINT, next - expand[k] - 1);
		}
		emit(ctx, EsOp.SYS_CALL, EsOp.sysArg(EsOp.SYS_EXPAND_PARAMS_ON_STACK, expand.length + 1));
		return EsOp.DYNAMIC;
	}

	function compileCall(ctx:FnCtx, e:EsExpr, fn:EsExpr, args:Array<EsExpr>, expand:Array<Int>, isCtor:Bool):Void
	{
		var f:EsExpr = fn;
		while (true)
		{
			switch (f.e)
			{
				case EParen(inner) if (!isCtor):
					f = inner;
					continue;
				default:
			}
			break;
		}
		switch (f.e)
		{
			case EVar(name):
				var l:Int = varLocation(ctx, name);
				if (l >= 0 || l <= -2)
				{
					if (!isCtor)
						emit(ctx, EsOp.PUSH_VOID);
					if (l >= 0)
						emit(ctx, EsOp.GET_LOCAL, l);
					else
					{
						ctx.usesStatics = true;
						emit(ctx, EsOp.GET_STATIC, -l - 2);
					}
				}
				else
					emit(ctx, isCtor ? EsOp.GET_VARIABLE : EsOp.FIND_VARIABLE, ctx.code.str(name));
			case EAttr(obj, name):
				addExpr(ctx, obj);
				setLine(ctx, e.line);
				if (!isCtor)
					emit(ctx, EsOp.DUP);
				emit(ctx, EsOp.GET_ATTRIBUTE, ctx.code.str(name));
			default:
				if (!isCtor)
					emit(ctx, EsOp.PUSH_VOID);
				addExpr(ctx, f);
		}
		for (arg in args)
		{
			if (arg == null)
				emit(ctx, EsOp.PUSH_UNDEFINED);
			else
				addExpr(ctx, arg);
		}
		setLine(ctx, e.line);
		var n:Int = addExpansion(ctx, args.length, expand);
		emit(ctx, isCtor ? EsOp.CREATE_INSTANCE : EsOp.CALL, n);
	}

	function compileAssign(ctx:FnCtx, e:EsExpr, lv:EsLValue, value:EsExpr):Void
	{
		switch (lv)
		{
			case LVar(name):
				addExpr(ctx, value);
				setLine(ctx, e.line);
				emit(ctx, EsOp.DUP);
				var l:Int = varLocation(ctx, name);
				if (l >= 0)
					emit(ctx, EsOp.ASSIGN_LOCAL, l);
				else if (l <= -2)
				{
					ctx.usesStatics = true;
					emit(ctx, EsOp.SET_STATIC, -l - 2);
				}
				else
					emit(ctx, EsOp.ASSIGN_VARIABLE, ctx.code.str(name));
			case LAttr(obj, name):
				addExpr(ctx, value);
				setLine(ctx, e.line);
				emit(ctx, EsOp.DUP);
				addExpr(ctx, obj);
				setLine(ctx, e.line);
				emit(ctx, EsOp.ASSIGN_ATTRIBUTE, ctx.code.str(name));
			case LIndex(obj, index):
				addExpr(ctx, obj);
				addExpr(ctx, index);
				addExpr(ctx, value);
				setLine(ctx, e.line);
				emit(ctx, EsOp.SET_INDEX);
			case LMulti(items):
				// { var tmp = valor; a = tmp[0]; b = tmp[1]; ...; tmp; }
				var tmp:String = ' tmpMultiAssign' + (multiCounter++);
				var line:Int = e.line;
				var block:EsBlock = new EsBlock(line);
				block.declareLocal(tmp);
				inline function mk(d:EsExprDef):EsExpr
					return new EsExpr(d, line);
				block.stmts.push(new EsStmt(SExpr(mk(EAssign(LVar(tmp), value))), line));
				for (i in 0...items.length)
					block.stmts.push(new EsStmt(SExpr(mk(EAssign(items[i], mk(EIndex(mk(EVar(tmp)), mk(ENum(i))))))), line));
				block.stmts.push(new EsStmt(SExpr(mk(EVar(tmp))), line));
				compileBlock(ctx, block, true);
		}
	}

	function compileUpdate(ctx:FnCtx, e:EsExpr, lv:EsLValue, target:EsExpr, op:String, rhs:EsExpr, post:Bool):Void
	{
		var opIdx:Int = EsOp.UPDATE_OPS.indexOf(op);
		var kind:Int = EsOp.U_NONE;
		var idx:Int = 0;
		if (lv == null)
			addExpr(ctx, target);
		else
		{
			switch (lv)
			{
				case LVar(name):
					var l:Int = varLocation(ctx, name);
					if (l >= 0)
					{
						kind = EsOp.U_LOCAL;
						idx = l;
					}
					else if (l <= -2)
					{
						ctx.usesStatics = true;
						kind = EsOp.U_STATIC;
						idx = -l - 2;
					}
					else
					{
						kind = EsOp.U_VAR;
						idx = ctx.code.str(name);
					}
				case LAttr(obj, name):
					addExpr(ctx, obj);
					kind = EsOp.U_ATTR;
					idx = ctx.code.str(name);
				case LIndex(obj, index):
					addExpr(ctx, obj);
					addExpr(ctx, index);
					kind = EsOp.U_INDEX;
				case LMulti(_):
					addExpr(ctx, target);
			}
		}
		if (rhs != null)
			addExpr(ctx, rhs);
		setLine(ctx, e.line);
		emit(ctx, EsOp.UPDATE, EsOp.updateArg(kind, opIdx, post, idx));
	}

	function compileFunction(parentCtx:FnCtx, def:EsFnDef):EsUserFn
	{
		var fn:EsUserFn = new EsUserFn(vm.T_USERFUNCTION);
		fn.code = new EsCode();
		fn.file = file;
		fn.source = source;
		fn.line = def.line;
		fn.codeStart = def.codeStart;
		fn.codeEnd = def.codeEnd;
		var ctx:FnCtx = new FnCtx(fn.code, parentCtx, parentCtx.statics);
		ctx.line = def.line;

		// cuántos parámetros
		var params:Array<EsParam> = def.params;
		var minCount:Int = 0;
		for (p in params)
		{
			if (p.multi || p.defaultValue != null)
				break;
			minCount++;
		}
		var maxCount:Int = 0;
		for (i in 0...params.length)
		{
			if (params[i].multi)
			{
				fn.multiParam = i;
				maxCount = -1;
				break;
			}
			maxCount++;
		}
		fn.paramCount = params.length;
		fn.minParams = minCount;
		fn.maxParams = maxCount;

		// los parámetros son las variables locales 3, 4, ...
		for (p in params)
			fn.code.declareLocal(p.name);
		var s:Setting = new Setting(Setting.VARS, -1);
		s.vars = new Map();
		for (i in 0...fn.code.locals.length)
			if (fn.code.locals[i] != '')
				s.vars.set(fn.code.locals[i], i);
		ctx.settings.push(s);

		// valores por defecto
		for (i in 0...params.length)
		{
			var p:EsParam = params[i];
			if (p.defaultValue == null)
				continue;
			fn.code.hasDefaults = true;
			var idx:Int = 3 + i;
			var available:Int = createMarker(ctx);
			emit(ctx, EsOp.PUSH_UINT, idx);
			emit(ctx, EsOp.JMP_IF_SET, available);
			addExpr(ctx, p.defaultValue);
			emit(ctx, EsOp.ASSIGN_LOCAL, idx);
			setMarker(ctx, available);
		}

		// los tipos de los parámetros
		for (i in 0...params.length)
		{
			var p:EsParam = params[i];
			if (p.types.length == 0)
				continue;
			var idx:Int = 3 + i;
			ctx.line = def.line;
			if (p.multi)
			{
				for (t in p.types)
					addExpr(ctx, t);
				emit(ctx, EsOp.GET_LOCAL, idx);
				emit(ctx, EsOp.SYS_CALL, EsOp.sysArg(EsOp.SYS_TEST_ARRAY_PARAMETER_CONSTRAINTS, p.types.length + 1));
				emit(ctx, EsOp.POP);
			}
			else
			{
				var okMarkers:Array<Int> = [];
				for (t in p.types)
				{
					var ok:Int = createMarker(ctx);
					okMarkers.push(ok);
					addExpr(ctx, t);
					emit(ctx, EsOp.DUP);
					emit(ctx, EsOp.DUP);
					emit(ctx, EsOp.GET_ATTRIBUTE, ctx.code.str('_checkConstraint'));
					emit(ctx, EsOp.GET_LOCAL, idx);
					emit(ctx, EsOp.CALL, 1);
					emit(ctx, EsOp.JMP_ON_TRUE, ok);
				}
				emit(ctx, EsOp.GET_LOCAL, idx);
				emit(ctx, EsOp.SYS_CALL, EsOp.sysArg(EsOp.SYS_THROW_TYPE_EXCEPTION, okMarkers.length + 1));
				emit(ctx, EsOp.JMP, END_TARGET);
				var k:Int = okMarkers.length - 1;
				while (k >= 0)
				{
					setMarker(ctx, okMarkers[k]);
					emit(ctx, EsOp.POP);
					k--;
				}
			}
		}

		// @(super(...))
		var superArgs:Array<EsExpr> = def.superArgs != null ? def.superArgs : [];
		for (a in superArgs)
			addExpr(ctx, a);
		ctx.line = def.line;
		emit(ctx, EsOp.INIT_CALLER, superArgs.length);

		compileBlock(ctx, def.body, false);
		ctx.settings.pop();
		finalize(ctx);
		if (ctx.usesStatics)
			fn.statics = parentCtx.statics;
		return fn;
	}
}
