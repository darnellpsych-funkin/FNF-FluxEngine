package ale.hscript.interp;

import ale.hscript.interp.ControlSignal;

import ale.hscript.lexer.TokenType;

import ale.hscript.parser.Property;
import ale.hscript.parser.Expr;

import ale.hscript.errors.ErrorType;
import ale.hscript.errors.Error;

import ale.hscript.Config;

import ale.hscript.macros.AbstractsMacro;
import ale.hscript.macros.TypeListMacro;
import ale.hscript.macros.EnumsMacro;

import ale.hscript.module.ModuleType;
import ale.hscript.module.Module;

import ale.hscript.utils.Util;

import haxe.ds.GenericStack;

import haxe.Constraints.IMap;
import haxe.Exception;
import haxe.Log;

import ale.hscript.interp.Misc;

using StringTools;

class Interp
{
    public var variables:Scope;

    public var scope:Scope;

    var superFields(default, null):Null<Array<String>>;
    
    public var superInstance(default, set):Dynamic;
    function set_superInstance(val:Dynamic):Dynamic
    {
        if (superInstance == val)
            return superInstance;

        superFields = val == null ? null : TypeListMacro.fields[Type.getClassName(Type.getClass(val))];

        return superInstance = val;
    }

    public var name:String = 'ale-hscript';

    public var context:Scope;

    var imports:Map<String, Dynamic>;

    public function new(?superInstance:Dynamic, ?context:Scope)
    {
        this.superInstance = superInstance;
        this.context = context;

        scope = variables = new Scope(null);

        init();
    }

    function init()
    {
        imports = new Map();

        usings = [];

        for (cls in TypeListMacro.packages[''])
            imports[cls] = Type.resolveClass(cls);

        for (cls in Config.IMPORTS)
            imports[Type.getClassName(cls).split('.').pop()] = cls;

        for (abs in Config.ABSTRACTS)
            imports[abs.split('.').pop()] = Type.resolveClass(abs + AbstractsMacro.SUFFIX);

        for (enu in Config.ENUMS)
            imports[enu.split('.').pop()] = Type.resolveClass(enu + EnumsMacro.SUFFIX);

        for (key => cls in Config.TYPEDEFS)
            imports[key] = cls;

        for (key => val in Config.VARIABLES)
            scope.define(key, val);

        scopeStack = new GenericStack();
    }

    var lastExpr:Expr;

    public function error(e:Dynamic):Error
    {
        if (e is Error)
            return e;

        final line:Int = lastExpr?.line ?? -1;
        final column:Int = lastExpr?.column ?? -1;

        return new Error(switch (Type.typeof(e))
        {
            case TEnum(en) if (en == ErrorType):
                e;

            default:
                ENative(e is Exception ? (e : Exception).message : Std.string(e));
        }, line, column, name);
    }

    function errorHandled<T>(call:Void -> T):T
        return try
        {
            call();
        } catch(ctrl:ControlSignal) {
            switch (Type.typeof(ctrl))
            {
                case TEnum(en) if (en == ControlSignal):
                    switch (ctrl)
                    {
                        case CReturn(val):
                            return val;

                        default:
                            throw error(EInvalidControl(ctrl));
                    }

                default:
                    throw error(ctrl);
            }
        } catch(e:Dynamic) {
            throw error(e);
        }

    public function execute(exprs:Array<Expr>):Dynamic
        return errorHandled(() -> {
            for (expr in exprs)
                eval(expr);

            return null;
        });

    // Flux: `import flixel.*;`
    var packageImports:Array<String> = [];

    function fromPackages(id:String):Dynamic
    {
        for (module in packageImports)
        {
            final found:Dynamic = Type.resolveClass(module + '.' + id);

            if (found != null)
                return imports[id] = found;
        }

        return null;
    }

    var _package:String;
    var usings:Array<Dynamic>;

    var allowWildcard(default, null):Bool = false;

    function eval(expr:Expr):Dynamic
    {
        lastExpr = expr;

        return switch (expr?.type)
        {
            #if (ALE_HS_CLASSES == 'true')
            case EClassDecl(id, body, parent, implem):
                final cls:ScriptedClass = new ScriptedClass(id, body, eval(parent), imports, usings);

                cls.owner = this; // Flux

                imports[id] = cls;

                null;
            #end

            case EEnumDecl(id, values):
                final en:ScriptedEnum = new ScriptedEnum(id, values);

                imports[id] = en;

                en.importConstructors(imports); // Flux

                null;

            case EPackage(module):
                _package = module;

                null;

            case EImport(module, alias):
                #if (ALE_HS_MODULES == 'true')
                final mod:Null<Array<ModuleType>> = Module.check(module, alias);

                if (mod != null)
                {
                    final modId:String = module.split('.').pop();

                    for (type in mod)
                        imports[type.id == modId && (alias ?? '').trim().length > 0 ? alias : type.id] = type.type;
                } else
                #end
                {
                    // Flux: un enum también se puede importar, y si no existe avisa
                    final importName:String = alias ?? module.split('.').pop();

                    var found:Dynamic = Type.resolveClass(module) ?? Type.resolveEnum(module);

                    if (found == null && Config.IMPORT_FAILED != null)
                        found = Config.IMPORT_FAILED(this, module, importName);

                    imports[importName] = found;
                }

                null;

            case EPackageImport(module):
                packageImports.push(module); // Flux: la clase se busca cuando el script la usa

                null;

            case EUsing(module):
                usings.unshift(eval(module));

                null;

            case ETypedef(_, _):
                null;

            case EAlias(id, type):
                imports[id] = eval(type);

            case EField(obj, id):
                Reflect.getProperty(eval(obj), id);

            case ESafeField(obj, id):
                final res:Dynamic = eval(obj);

                res == null ? null : Reflect.getProperty(res, id);

            case EArrayAccess(obj, key):
                final res:Dynamic = eval(obj);

                if (Std.isOfType(res, Array))
                    res[eval(key)];
                else if (Std.isOfType(res, IMap))
                    cast(res, IMap<Dynamic, Dynamic>).get(eval(key));
                else {
                    throw EInvalidArrayAccess(Type.getClassName(Type.getClass(res)));
                    
                    null;
                }

            case ENew(type, args):
                Type.createInstance(eval(type), evalArray(args));

            case EInterpolatedString(parts):
                final buf:StringBuf = new StringBuf();

                for (part in parts)
                    buf.add(eval(part));

                buf.toString();

            case EVarDecl(id, value, access, getter, setter, isFinal):
                define(id, eval(value), access, getter, setter, isFinal);

                null;

            case EFunctionDecl(id, access, value, _):
                define(id, eval(value), access, PDefault, PNever, true);

                null;

            case EFunction(args, block, lambda):
                final curScope:Scope = scope;

                Reflect.makeVarArgs(function(uArgs:Array<Dynamic>)
                {
                    return guarded(() -> scoped(() -> { // Flux: guarded
                        for (i => arg in args)
                            scope.define(arg.id, uArgs[i] ?? eval(arg.value));

                        var res:Dynamic = null;

                        try
                        {
                            res = evalTail(block); // Flux
                            returned = false;
                        } catch(ret:ControlSignal) {
                            switch (ret)
                            {
                                case CReturn(val):
                                    return val;

                                default:
                                    throw ret;
                            }
                        }

                        return res;
                    }, curScope));
                });

            case EThis: // Flux
                thisObject();

            case EBlock(exprs):
                scoped(() -> {
                    var res:Dynamic = null;

                    for (expr in exprs)
                        res = eval(expr);

                    return res;
                });

            case ENull:
                null;

            case ECall(obj, args):
                final resArgs:Array<Dynamic> = evalArray(args);

                switch (obj.type)
                {
                    case EVar(id) if (id == 'cast'):
                        resArgs[0];

                    case EVar(id) if (id == 'trace'):
                        onTrace(expr.line, resArgs);

                        null;

                    case ESafeField(target, id):
                        final obj:Dynamic = eval(target);

                        if (obj == null)
                        {
                            null;
                        } else {
                            final method:Dynamic = Reflect.getProperty(obj, id);

                            if (method == null)
                                null;
                            else
                                Reflect.callMethod(obj, method, resArgs);
                        }

                    case EField(target, id):
                        final obj:Dynamic = eval(target);

                        #if (ALE_HS_CLASSES == 'true')
                        if (obj is ScriptedInstance)
                        {
                            return obj.call(id, resArgs);
                        } else #end if (obj is ScriptedEnum) {
                            return obj.instance(id, resArgs);
                        } else {
                            final method:Dynamic = Reflect.getProperty(obj, id);

                            if (method != null)
                                return Reflect.callMethod(obj, method, resArgs);

                            for (usingClass in usings)
                            {
                                final method:Dynamic = Reflect.field(usingClass, id);

                                if (method != null)
                                    return Reflect.callMethod(usingClass, method, [obj].concat(resArgs));
                            }
                        }

                        null;
                    
                    default:
                        Reflect.callMethod(receiver(), eval(obj), resArgs); // Flux
                }

            case EVar(id):
                allowWildcard && id == '_' ? Misc.MWildcard : resolve(id);

            case EAssign(obj, value):
                assign(obj, eval(value));

            case EFor(indexId, iterId, iter, body):
                evalFor(indexId, iterId, iter, body);

            case EWhile(condition, expr):
                evalWhile(condition, expr);

            case EDoWhile(condition, expr):
                evalDoWhile(condition, expr);

            case ESwitch(val, cases, defaultExpr):
                final key:Dynamic = eval(val);

                for (cas in cases)
                    for (condition in cas.conditions)
                    {
                        // Flux: `case Fuego(cuanto):`, `case [a, b]:` y `case x if (y):`
                        final vars:Map<String, Dynamic> = new Map();

                        if (!matchCase(condition, key, vars, false))
                            continue;

                        if (cas.guard == null && !vars.iterator().hasNext())
                            return eval(cas.body);

                        var passed:Bool = true;

                        final res:Dynamic = scoped(() -> {
                            for (id => value in vars)
                                scope.define(id, value);

                            passed = cas.guard == null || eval(cas.guard) == true;

                            return passed ? eval(cas.body) : null;
                        });

                        if (passed)
                            return res;
                    }

                eval(defaultExpr);

            case EArrayComprehension(expr):
                eval(expr);

            case ETry(body, catches):
                try
                {
                    eval(body);
                } catch(s:ControlSignal) {
                    throw s;
                } catch(e:Dynamic) {
                    var res:Dynamic = null;

                    var error:Dynamic = e;

                    var handled:Bool = false;

                    for (catchy in catches)
                    {
                        try
                        {
                            res = scoped(() -> {
                                scope.define(catchy.argument, error);

                                return eval(catchy.body);
                            });

                            handled = true;

                            break;
                        } catch(s:ControlSignal) {
                            throw s;
                        } catch(e:Dynamic) {
                            error = e;
                        }
                    }

                    if (!handled)
                        throw error;

                    res;
                }

            case EThrow(val):
                throw eval(val);

            case EBinOp(token, a, b):
                switch (token)
                {
                    case TDoubleAmpersand:
                        eval(a) && eval(b);

                    case TDoublePipe:
                        eval(a) || eval(b);

                    case TDoubleQuestion:
                        eval(a) ?? eval(b);
                    
                    case TDoubleQuestionEqual:
                        eval(a) ?? assign(a, eval(b));

                    default:
                        final l:Dynamic = eval(a);
                        final r:Dynamic = eval(b);

                        switch (token)
                        {
                            case TIs:
                                Std.isOfType(l, r);

                            case TTripleDot:
                                new IntIterator(l, r);

                            case TDoubleEqual:
                                l == r;

                            case TExclamationEqual:
                                l != r;

                            case TLess:
                                l < r;

                            case TGreater:
                                l > r;

                            case TLessEqual:
                                l <= r;

                            case TGreaterEqual:
                                l >= r;

                            case TPercent:
                                l % r;

                            case TStar:
                                l * r;

                            case TSlash:
                                l / r;

                            case TPlus:
                                l + r;

                            case TMinus:
                                l - r;

                            case TDoubleLess:
                                Std.int(l) << Std.int(r);

                            case TDoubleGreater:
                                Std.int(l) >> Std.int(r);

                            case TTripleGreater:
                                Std.int(l) >>> Std.int(r);

                            case TAmpersand:
                                Std.int(l) & Std.int(r);

                            case TPipe:
                                Std.int(l) | Std.int(r);

                            case TCaret:
                                Std.int(l) ^ Std.int(r);

                            case TPercentEqual:
                                assign(a, l % r);

                            case TStarEqual:
                                assign(a, l * r);

                            case TSlashEqual:
                                assign(a, l / r);

                            case TPlusEqual:
                                assign(a, l + r);

                            case TMinusEqual:
                                assign(a, l - r);

                            case TDoubleLessEqual:
                                assign(a, Std.int(l) << Std.int(r));

                            case TDoubleGreaterEqual:
                                assign(a, Std.int(l) >> Std.int(r));

                            case TTripleGreaterEqual:
                                assign(a, Std.int(l) >>> Std.int(r));

                            case TAmpersandEqual:
                                assign(a, Std.int(l) & Std.int(r));

                            case TPipeEqual:
                                assign(a, Std.int(l) | Std.int(r));

                            case TCaretEqual:
                                assign(a, Std.int(l) ^ Std.int(r));

                            default:
                                throw EInvalidOp(token);
                        }
                }

            case EPrefix(token, a):
                final l:Dynamic = eval(a);

                switch (token)
                {
                    case TTilde:
                        ~l;

                    case TExclamation:
                        !l;

                    case TMinus:
                        -l;

                    case TDoublePlus:
                        assign(a, l + 1);

                    case TDoubleMinus:
                        assign(a, l - 1);

                    default:
                        throw EInvalidOp(token);
                }

            case EPostfix(token, a):
                final l:Dynamic = eval(a);

                switch (token)
                {
                    case TDoublePlus:
                        assign(a, l + 1);

                        l;

                    case TDoubleMinus:
                        assign(a, l - 1);

                        l;

                    default:
                        throw EInvalidOp(token);
                }

            case EIf(condition, a, b):
                eval(condition) ? eval(a) : eval(b);

            case EString(str):
                str;

            case ENumber(val):
                val;

            case EMetadata(_, _):
                null;

            case ERegex(reg):
                reg;

            case EFalse:
                false;

            case ETrue:
                true;

            case EArray(exprs):
                evalArray(exprs);

            case EMap(members):
                // Flux: el tipo del Map sale de sus claves
                final keys:Array<Dynamic> = [];
                final values:Array<Dynamic> = [];

                for (key => val in members)
                {
                    keys.push(eval(key));
                    values.push(eval(val));
                }

                final res:IMap<Dynamic, Dynamic> = keys.length == 0 || Std.isOfType(keys[0], String) ? cast new haxe.ds.StringMap<Dynamic>() :
                    Std.isOfType(keys[0], Int) ? cast new haxe.ds.IntMap<Dynamic>() :
                    Reflect.isEnumValue(keys[0]) ? cast new haxe.ds.EnumValueMap<Dynamic, Dynamic>() : cast new haxe.ds.ObjectMap<Dynamic, Dynamic>();

                for (i => key in keys)
                    res.set(key, values[i]);

                res;

            case EStructure(values):
                final res:Dynamic = {};

                for (key => val in values)
                    Reflect.setProperty(res, key, eval(val));

                res;

            case ECast(obj, type):
                final resObj:Dynamic = eval(obj);

                if (type == null || isBasicType(type)) // Flux: `cast(x, Int)` y `(x : Float)`
                    resObj;
                else {
                    final res:Dynamic = Std.downcast(resObj, eval(type));

                    if (res == null && resObj != null)
                        throw EInvalidCast;

                    res;
                }

            case EType(id):
                resolveType(id);

            case EReturn(val):
                throw CReturn(eval(val));

            case EContinue:
                throw CContinue;

            case EBreak:
                throw CBreak;

            case EEof, null:
                null;

            default:
                throw EInvalidExpression(expr.type);
        }
    };

    /**
     * Flux: compara un valor con lo que dice un `case`. Adentro de un constructor, de una lista o de un objeto, un nombre en minúscula es una
     * variable nueva con lo que hay en ese lugar, como en Haxe.
     */
    function matchCase(pattern:Expr, value:Dynamic, vars:Map<String, Dynamic>, inside:Bool):Bool
    {
        switch (pattern.type)
        {
            case EVar('_'):
                return true;

            case EVar(id) if (inside && id.charAt(0) == id.charAt(0).toLowerCase()):
                vars[id] = value;

                return true;

            case EBinOp(TPipe, left, right):
                return matchCase(left, value, vars, inside) || matchCase(right, value, vars, inside);

            case ECall({type: EVar(id)}, args) | ECall({type: EField(_, id)}, args):
                var values:Array<Dynamic> = null;

                if (value is ScriptedEnumInstance)
                {
                    if (value.id != id)
                        return false;

                    values = value.arguments;
                } else if (Reflect.isEnumValue(value)) {
                    if (std.Type.enumConstructor(value) != id)
                        return false;

                    values = std.Type.enumParameters(value);
                } else {
                    return matches(eval(pattern), value);
                }

                for (i => arg in args)
                    if (!matchCase(arg, values[i], vars, true))
                        return false;

                return true;

            case EArray(members):
                if (!(value is Array) || value.length != members.length)
                    return false;

                for (i => member in members)
                    if (!matchCase(member, value[i], vars, true))
                        return false;

                return true;

            case EStructure(fields):
                if (value == null)
                    return false;

                for (id => field in fields)
                    if (!matchCase(field, std.Reflect.getProperty(value, id), vars, true))
                        return false;

                return true;

            default:
                return matches(eval(pattern), value);
        }
    }

    function matches(c:Dynamic, v:Dynamic):Bool
        return c is ScriptedEnumInstance && v is ScriptedEnumInstance ? {
            c.arguments.length <= 0 && v.arguments.length <= 0 ? c.id == v.id && c.type == v.type : {
                if (c.type != v.type || c.id != v.id) // Flux: el nombre también (Fuego(3) era igual a Hielo(3))
                    return false;

                for (i => arg in (c : ScriptedEnumInstance).arguments)
                    if (!matches(arg, v.arguments[i]))
                        return false;

                true;
            }
        } : c is Array && v is Array ? c.length <= 0 && v.length <= 0 || {
            for (i => val in (c : Array<Dynamic>))
                if (!matches(val, v[i]))
                    return false;

            true;
        } : c == MWildcard || c == v;

    function define(id:String, val:Dynamic, access:Array<TokenType>, getter:Property, setter:Property, isFinal:Bool = false):Void
        if (context != null && access != null)
        {
            if (access.contains(TStatic))
                throw EUnsupportedStatic;
            if (access.contains(TPublic))
                context.define(id, val, getter, setter, isFinal);
            else
                scope.define(id, val, getter, setter, isFinal);
        } else {
            scope.define(id, val, getter, setter, isFinal);
        }

    function resolve(id:String):Dynamic
    {
        final scp:Scope = scope.resolve(id);

        if (scp != null)
            return Scope.read(scp, id);

        if (context != null)
        {
            final ctxt:Scope = context.resolve(id);

            if (ctxt != null)
                return Scope.read(ctxt, id);
        }

        final imp:Dynamic = imports[id] ?? fromPackages(id);

        if (imp != null)
            return imp;

        if (superInstance != null)
        {
            final res:Dynamic = Reflect.getProperty(superInstance, id);

            if (res != null || hasSuperField(id)) // Flux: si no existe, es un error (y no null)
                return res;
        }

        return unknown(id);
    }

    /** Flux: si el objeto del que se usan los campos tiene ese. */
    function hasSuperField(id:String):Bool
        return true;

    /** Flux: un nombre que no está en ningún lado. */
    function unknown(id:String):Dynamic
        throw EUnknownVariable(id);

    /** Flux: `algo = 5` sin haberlo declarado. */
    function unknownAssign(id:String, value:Dynamic):Dynamic
        throw EUnknownVariable(id);

    /** Flux: el objeto de un método que se llama sin ponerlo (`makeGraphic(...)` en una clase, `add(...)` en un script). */
    function receiver():Dynamic
        return thisObject();

    /** Flux: `this` fuera de una clase. */
    function thisObject():Dynamic
        return superInstance;

    /** Flux: `trace(...)` */
    public function onTrace(line:Int, args:Array<Dynamic>):Void
        Config.SCRIPT_TRACE(name, line, args);

    static final BASIC_TYPES:Array<String> = ['Int', 'Float', 'Bool', 'String', 'Dynamic', 'Any', 'Null', 'UInt', 'FlxColor'];

    static function isBasicType(type:Expr):Bool
        return switch (type?.type)
        {
            case EType(id):
                BASIC_TYPES.contains(id);

            case EVar(id):
                BASIC_TYPES.contains(id);

            default:
                false;
        }

    /** Flux: cuántas llamadas a código de scripts están corriendo (de todos los scripts). */
    public static var depth:Int = 0;

    /** Flux: un error en algo que llamó el juego solo (un tween, un timer, el `update` de un sprite). Sin esto se cierra. */
    public var onCallbackError:Error -> Void = null;

    /** Flux: corre código del script. Si no hay otro script esperando el resultado, el error se avisa y el juego sigue. */
    public function guarded(call:Void -> Dynamic, ?report:Bool = true):Dynamic
    {
        final outermost:Bool = depth == 0;

        depth++;

        try
        {
            final res:Dynamic = call();

            depth--;

            return res;
        } catch (e:Dynamic) {
            depth--;

            returned = false;

            final handler:Error -> Void = report && outermost ? callbackHandler() : null;

            if (handler == null)
                throw e;

            handler(error(e));

            return null;
        }
    }

    function callbackHandler():Error -> Void
        return onCallbackError;

    /** Flux: el `return` de la función ya salió (ver evalTail). */
    var returned:Bool = false;

    /** Flux: el cuerpo de una función. Los `return` que no están dentro de un bucle no necesitan una excepción (es mucho más rápido). */
    function evalTail(expr:Expr):Dynamic
        return switch (expr?.type)
        {
            case EReturn(val):
                lastExpr = expr;

                final res:Dynamic = eval(val);

                returned = true;

                res;

            case EBlock(exprs):
                scoped(() -> {
                    var res:Dynamic = null;

                    for (line in exprs)
                    {
                        res = evalTail(line);

                        if (returned)
                            break;
                    }

                    return res;
                });

            case EIf(condition, a, b):
                lastExpr = expr;

                eval(condition) ? evalTail(a) : evalTail(b);

            default:
                eval(expr);
        }

    function variableAssign(id:String, value:Dynamic):Dynamic
    {
        final scp:Scope = scope.resolve(id);

        if (scp != null)
            return Scope.write(scp, id, value);

        if (context != null)
        {
            final ctxt:Scope = context.resolve(id);

            if (ctxt != null)
                return Scope.write(ctxt, id, value);
        }

        if (superInstance != null && hasSuperField(id)) // Flux
            return Reflect.setProperty(superInstance, id, value);

        return unknownAssign(id, value);
    }

    function assign(obj:Expr, value:Dynamic):Dynamic
        return switch (obj.type)
        {
            case EVar(id):
                variableAssign(id, value);

            case EArrayAccess(arr, key):
                final id:Dynamic = eval(key);
                final res:Dynamic = eval(arr);

                if (Std.isOfType(res, Array))
                    res[id] = value;
                else if (Std.isOfType(res, IMap))
                    cast(res, IMap<Dynamic, Dynamic>).set(id, value);
                else
                    throw EInvalidArrayAccess(Type.getClassName(Type.getClass(res)));

                value;

            case EField(obj, id):
                Reflect.setProperty(eval(obj), id, value);

            default:
                throw EInvalidAssignment;
        }

    function resolveType(module:String):Dynamic
    {
        var res:Dynamic = imports[module] ?? fromPackages(module);

        res ??= Type.resolveClass(module);

        if (res == null)
            throw ETypeNotFound(module);
        
        return res;
    }

    function evalArray(exprs:Array<Expr>):Array<Dynamic>
        return [for (expr in exprs) eval(expr)];


    var scopeStack:GenericStack<Scope>;

    function enterScope(?parent:Scope, ?create:Bool = true):Void
    {
        scopeStack.add(scope);

        scope = parent != null && !create ? parent : new Scope(parent ?? scope);
    }

    function exitScope():Void
        scope = scopeStack.pop();

    function scoped<T>(call:Void -> T, ?parent:Scope, ?create:Bool = true):T
    {
        enterScope(parent, create);

        try
        {
            final res:T = call();

            exitScope();

            return res;
        } catch (e:Dynamic) {
            exitScope();

            throw e;
        }
    }

    function evalWhile(condition:Expr, body:Expr):Array<Dynamic>
    {
        final res:Array<Dynamic> = [];

        while (eval(condition))
        {
            try
            {
                final toPush:Dynamic = eval(body);

                if (toPush != null)
                    res.push(toPush);
            } catch(c:ControlSignal) {
                switch (c)
                {
                    case CBreak:
                        break;

                    case CContinue:
                        continue;

                    default:
                        throw c;
                }
            }
        }

        return res;
    }

    function evalDoWhile(condition:Expr, body:Expr):Array<Dynamic>
    {
        final res:Array<Dynamic> = [];

        do
        {
            try
            {
                final toPush:Dynamic = eval(body);

                if (toPush != null)
                    res.push(toPush);
            } catch(c:ControlSignal) {
                switch (c)
                {
                    case CBreak:
                        break;

                    case CContinue:
                        continue;

                    default:
                        throw c;
                }
            }
        } while (eval(condition));

        return res;
    }

    function evalFor(indexId:String, iterId:String, iter:Expr, body:Expr):Array<Dynamic>
    {
        final res:Array<Dynamic> = [];

        final iterator = indexId == null ? Util.makeIterator(eval(iter)) : Util.makeKeyValueIterator(eval(iter));

        while (iterator.hasNext())
        {
            try
            {
                final toPush:Dynamic = scoped(() -> {
                    if (indexId == null)
                    {
                        scope.define(iterId, iterator.next());
                    } else {
                        final pair = iterator.next();

                        scope.define(indexId, pair.key);
                        scope.define(iterId, pair.value);
                    }

                    return eval(body);
                });

                if (toPush != null)
                    res.push(toPush);
            } catch(c:ControlSignal) {
                switch (c)
                {
                    case CBreak:
                        break;

                    case CContinue:
                        continue;

                    default:
                        throw c;
                }
            }
        }

        return res;
    }
}