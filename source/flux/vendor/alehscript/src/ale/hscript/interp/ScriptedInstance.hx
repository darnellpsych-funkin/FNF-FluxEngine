package ale.hscript.interp;

import ale.hscript.macros.ExtensibleMacro;

import ale.hscript.errors.ErrorType;

import ale.hscript.parser.Expr;

#if (ALE_HS_MODULES == 'true')
import ale.hscript.module.ModuleClass;
#end

import ale.hscript.utils.Util;

import ale.hscript.Config;

import haxe.Constraints.Function;

#if (ALE_HS_CLASSES == 'true')
class ScriptedInstance extends Interp
{
    var type:ScriptedClass;
    var superType:Extensible;

    var allowMethodToString:Bool = true;
    
    public function toString()
        return (allowMethodToString && methods.exists('toString')) ? call('toString') : type.id;

    public var methods:Map<String, Scope> = [];

    public var _this(default, set):Dynamic;
    function set__this(val:Dynamic):Dynamic
    {
        if (superType is ScriptedClass)
            (superInstance : ScriptedInstance)._this = val;

        return _this = val;
    }

    public var _scriptedThis(default, set):ScriptedInstance;
    function set__scriptedThis(val:ScriptedInstance):ScriptedInstance
    {
        if (superType is ScriptedClass)
            (superInstance : ScriptedInstance)._scriptedThis = val;

        return _scriptedThis = val;
    }

    var _constructor:Constructor;
    public var nativeInstance:IExtensible;
        
    public function new(type:ScriptedClass, body:Array<Expr>, ?superType:Extensible, ?imports:Map<String, Dynamic>, ?usings:Array<Dynamic>, ?pack:String)
    {
        if (superType != null && !(superType is ScriptedClass) && !(Type.createEmptyInstance(superType) is IExtensible))
        {
            final saved = superType;
            
            superType = cast Type.resolveClass(Type.getClassName(superType) + ExtensibleMacro.SUFFIX);

            if (superType == null)
                throw ECannotExtend(Type.getClassName(saved));
        }

        this.type = type;
        this.superType = superType;

        super();

        if (imports != null)
            this.imports = imports;

        if (usings != null)
            this.usings = usings;
        
        if (pack != null)
            _package = pack;

        name = type.id;

        if (superType is ScriptedClass)
        {
            superInstance = (superType : ScriptedClass).instance();
         
            scope = variables = new Scope(superInstance.variables);
            methods = superInstance.methods;

            chain = superInstance.chain;
        }

        chain.unshift(type);

        _this = _scriptedThis = this;

        executeBody(body);

        if (!methods.exists('toString'))
        {
            define('toString', () -> {
                _scriptedThis.allowMethodToString = false;

                final res:String = _scriptedThis.toString();

                _scriptedThis.allowMethodToString = true;

                return res;
            }, [], PDefault, PNever, true);

            methods['toString'] = variables;
        }
    }

    public function preConstructor(?args:Array<Dynamic>)
        errorHandled(() -> {
            if (_constructor == null)
                return;

            enterScope(variables);

            try
            {
                for (i => arg in _constructor.funcArgs)
                    scope.define(arg.id, args[i] ?? eval(arg.value));

                eval(_constructor.pre);
            } catch(e:Dynamic) {
                exitScope();

                throw e;
            }
        });

    public function constructorArgs():Array<Dynamic>
        return errorHandled(() -> _constructor == null ? null : evalArray(_constructor.superArgs));

    public function postConstructor()
        errorHandled(() -> {
            if (_constructor == null)
                return;

            eval(_constructor.post);

            exitScope();
        });

    public function callConstructor(?args:Array<Dynamic>):Dynamic
        return errorHandled(() -> {
            if (args != null)
            {
                _this = this;

                if (_constructor == null)
                {
                    if (superType == null)
                    {
                        final scp:Scope = variables.resolve('new');

                        if (scp == null)
                            throw EUnknownVariable('new');

                        Reflect.callMethod(null, Scope.read(scp, 'new'), args);
                    } else {
                        if (superType is ScriptedClass)
                        {
                            superInstance.callConstructor(args);

                            if (superInstance.nativeInstance != null)
                            {
                                _this = nativeInstance = superInstance.nativeInstance;

                                nativeInstance._ALE_HScript_Scripted = this;
                            }
                        } else {
                            Type.createInstance(superType, [this, args]);
                        }
                    }
                } else {
                    if (superType is ScriptedClass)
                    {
                        preConstructor(args);

                        superInstance.callConstructor(constructorArgs());

                        if (superInstance.nativeInstance != null)
                        {
                            _this = nativeInstance = superInstance.nativeInstance;

                            _this._ALE_HScript_Scripted = this;
                        }
                        postConstructor();
                    } else {
                        Type.createInstance(superType, [this, args]);
                    }
                }
            }

            _scriptedThis = this;

            return _this;
        });

    public function executeBody(body:Array<Expr>)
        errorHandled(() -> {
            for (expr in body)
                switch ((lastExpr = expr)?.type)
                {
                    case EExtendedConstructor(pre, superArgs, post, funcArgs):
                        _constructor = new Constructor(pre, superArgs, post, funcArgs);

                        null;

                    case EVarDecl(id, _, access, _, _, _):
                        if (access != null && access.contains(TStatic))
                            continue;

                        final scp:Scope = variables.resolve(id);

                        if (scp != null)
                            throw EDuplicated(id);

                        eval(expr);

                    case EFunctionDecl(id, access, value, overr):
                        if (access != null && access.contains(TStatic))
                            continue;

                        if (methods.exists(id) && !overr)
                        {
                            throw EDuplicated(id);
                        } else {
                            final func:Dynamic = eval(value);

                            define(id, func, access, PDefault, PNever, true);

                            if (id != 'new')
                                methods[id] = scope;
                        }

                    case EEof, null:

                    default:
                        throw EInvalidExpression(expr.type);
                }
        });

    override function eval(expr:Expr):Dynamic
        return switch ((lastExpr = expr)?.type)
        {
            case EThis:
                _this;

            case ESuperFieldCall(id, args):
                callSuper(id, evalArray(args));

            default:
                super.eval(expr);
        }

    function callSuper(id:String, args:Array<Dynamic>):Dynamic
    {
        if (superInstance is ScriptedInstance)
        {
            final scp:Scope = superInstance.variables.resolve(id);

            if (scp != null)
                return Reflect.callMethod(null, Scope.read(scp, id), args);
        }

        if (nativeInstance != null)
        {
            final meth:Dynamic = StdReflect.getProperty(nativeInstance, id + ExtensibleMacro.SUPER_SUFFIX);

            if (meth != null || nativeInstance._ALE_HScript_Fields.exists(id + ExtensibleMacro.SUPER_SUFFIX))
                return Reflect.callMethod(nativeInstance, meth, args); // Flux
        }

        throw EUnknownVariable(id);
    }

    override function resolve(id:String):Dynamic
    {
        final scp:Scope = scope.resolve(id, variables);

        if (scp != null)
            return Scope.read(scp, id);

        #if (ALE_HS_MODULES == 'true')
        if (type is ModuleClass)
        {
            final scp:Scope = cast(type, ModuleClass).statics.variables.resolve(id);

            if (scp != null)
                return Scope.read(scp, id);
        }
        #end

        final meth:Scope = methods[id];

        if (meth != null)
            return meth.variables[id].value;

        if (nativeInstance != null && nativeInstance._ALE_HScript_Fields.exists(id))
            return StdReflect.getProperty(nativeInstance, id);

        final varScope:Scope = variables.resolve(id);

        if (varScope != null)
            return Scope.read(varScope, id, methods['get_' + id]);

        final imp:Dynamic = imports[id];

        if (imp != null)
            return imp;

        // Flux: las variables del script donde está la clase
        final owner:Interp = ownerScript();

        if (owner != null)
            return owner.resolve(id);

        if (superInstance != null)
            return Reflect.getProperty(superInstance, id);

        return unknown(id);
    }

    override function receiver():Dynamic // Flux
        return nativeInstance ?? _this;

    override function callbackHandler():ale.hscript.errors.Error -> Void // Flux
        return ownerScript()?.onCallbackError ?? onCallbackError;

    override public function onTrace(line:Int, args:Array<Dynamic>):Void // Flux
    {
        final owner:Interp = ownerScript();

        if (owner != null)
            owner.onTrace(line, args);
        else
            super.onTrace(line, args);
    }

    /** Flux: el script donde está escrita la clase (o uno cualquiera, si es de un módulo). */
    function ownerScript():Interp
        return type.owner ?? (Config.MODULE_OWNER == null ? null : Config.MODULE_OWNER());

    override function variableAssign(id:String, value:Dynamic):Dynamic
    {
        final scp:Scope = scope.resolve(id, variables);

        if (scp != null)
            return Scope.write(scp, id, value);

        #if (ALE_HS_MODULES == 'true')
        if (type is ModuleClass)
        {
            final scp:Scope = cast(type, ModuleClass).statics.variables.resolve(id);

            if (scp != null)
                return Scope.write(scp, id, value);
        }
        #end

        final meth:Scope = methods[id];

        if (meth != null)
            return meth.variables[id].value = value;

        if (nativeInstance != null && nativeInstance._ALE_HScript_Fields.exists(id))
        {
            StdReflect.setProperty(nativeInstance, id, value);

            return value;
        }

        final varScope:Scope = variables.resolve(id);

        if (varScope != null)
            return Scope.write(varScope, id, value, methods['set_' + id]);

        final owner:Interp = ownerScript(); // Flux

        if (owner != null)
            return owner.variableAssign(id, value);

        if (superInstance != null)
            return Reflect.setProperty(superInstance, id, value);

        throw EUnknownVariable(id);
    }
    
    public function call(id:String, ?args:Array<Dynamic>):Dynamic
        return errorHandled(() -> {
            final scp:Scope = methods[id];

            if (scp == null)
                throw EUnknownVariable(id);

            return Reflect.callMethod(null, scp.variables[id].value, args ?? []);
        });

    public function get(id:String, ?allowNative:Bool = true):Dynamic
    {
        final scp:Scope = variables.resolve(id);

        if (scp != null)
            return Scope.read(scp, id, methods['get_' + id]);

        if (allowNative && nativeInstance != null && nativeInstance._ALE_HScript_Fields.exists(id))
            return StdReflect.getProperty(nativeInstance, id);

        throw EUnknownVariable(id);
    }

    public function set(id:String, value:Dynamic, ?allowNative:Bool = true):Dynamic
    {
        final scp:Scope = variables.resolve(id);

        if (scp != null)
            return Scope.write(scp, id, value, methods['set_' + id]);

        if (allowNative && nativeInstance != null && nativeInstance._ALE_HScript_Fields.exists(id))
        {
            StdReflect.setProperty(nativeInstance, id, value);

            return value;
        }

        throw EUnknownVariable(id);
    }

    var chain:Array<ScriptedClass> = [];

    public function isOfType(type:ScriptedClass):Bool
        return chain.contains(type);
}
#end