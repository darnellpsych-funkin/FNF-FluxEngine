/*
 * FluxModChart: las funciones de Modcharting Tools para Lua y HScript.
 *
 * De FNF Modcharting Tools (TheZoroForce240, forks de EdwhakKB y Glowsoony), licencia Apache 2.0
 * (ver LICENSE-Apache-2.0.txt y NOTICE.md).
 * Cambios de FluxModChart: el PlayfieldRenderer sale de PlayfieldRenderer.get() (se crea al usarlo),
 * las funciones encienden el modchart, los nombres de las clases se buscan primero en la
 * versión elegida (original/edwhak/glow), y las funciones de Lua se registran con
 * addLocalCallback de Psych 1.0.
 */
package modcharting;

import modcharting.Modifier;

//for lua and hscript
class ModchartFuncs
{
    // FluxModChart: startMod busca los modificadores por nombre, así que estos módulos se compilan siempre
    @:keep static var __modules:Array<Class<Dynamic>> = [
        modcharting.ModifiersGlow.DrunkScaleModifier,
        modcharting.variants.original.Modifiers.TipsyXModifier,
        modcharting.variants.glow.Modifiers.ReverseModifier
    ];

    /** Las funciones de Lua (Psych 0.7/1.0: funk es el FunkinLua). */
    public static function loadLuaFunctions(funk:Dynamic)
    {
        if (funk == null)
            return;
        var add = function(name:String, func:Dynamic) funk.addLocalCallback(name, func);

        add('startMod', function(name:String, modClass:String, ?type:String = '', ?pf:Int = -1) {
            startMod(name, modClass, type, pf);

            PlayfieldRenderer.get().modifierTable.reconstructTable(); //needs to be reconstructed for lua modcharts
        });
        add('setMod', function(name:String, value:Float) {
            setMod(name, value);
        });
        add('setSubMod', function(name:String, subValName:String, value:Float) {
            setSubMod(name, subValName, value);
        });
        add('setModTargetLane', function(name:String, value:Int) {
            setModTargetLane(name, value);
        });
        add('setModPlayfield', function(name:String, value:Int) {
            setModPlayfield(name, value);
        });
        // también es el addPlayfield() de FunkinModchart: sin x, y, z y sin usar Modcharting Tools
        // agrega un PlayField de FunkinModchart (devuelve el número del nuevo)
        add('addPlayfield', function(?x:Null<Float>, ?y:Null<Float>, ?z:Null<Float>) {
            return addPlayfieldAuto(x, y, z);
        });
        add('removePlayfield', function(idx:Int) {
            removePlayfield(idx);
        });
        add('tweenModifier', function(modifier:String, val:Float, time:Float, ease:String, ?tag:String = null) {
            tweenModifier(modifier, val, time, ease, null, tag);
        });
        add('tweenModifierSubValue', function(modifier:String, subValue:String, val:Float, time:Float, ease:String, ?tag:String = null) {
            tweenModifierSubValue(modifier, subValue, val, time, ease, null, tag);
        });
        add('setModEaseFunc', function(name:String, ease:String) {
            setModEaseFunc(name, ease);
        });
        add('set', function(beat:Float, argsAsString:String) {
            set(beat, argsAsString);
        });
        add('ease', function(beat:Float, time:Float, easeStr:String, argsAsString:String, ?tag:String = null) {
            ease(beat, time, easeStr, argsAsString, null, tag);
        });

        // FluxModChart: extras
        add('getMod', function(name:String) {
            return getMod(name);
        });
        add('getSubMod', function(name:String, subValName:String) {
            return getSubMod(name, subValName);
        });
        add('setModchartingToolsVersion', function(version:String) {
            return fluxmodchart.FluxModChart.setMTVersion(version);
        });
    }

    /** Las funciones y clases para HScript y los otros lenguajes (parent tiene set(nombre, valor)). */
    public static function loadHScriptFunctions(parent:Dynamic)
    {
        if (parent == null)
            return;
        var set = function(name:String, value:Dynamic) parent.set(name, value);

        set('startMod', function(name:String, modClass:String, ?type:String = '', ?pf:Int = -1) {
            startMod(name, modClass, type, pf);
            PlayfieldRenderer.get().modifierTable.reconstructTable(); //needs to be reconstructed for lua modcharts
        });
        set('setMod', function(name:String, value:Float) {
            setMod(name, value);
        });
        set('setSubMod', function(name:String, subValName:String, value:Float) {
            setSubMod(name, subValName, value);
        });
        set('setModTargetLane', function(name:String, value:Int) {
            setModTargetLane(name, value);
        });
        set('setModPlayfield', function(name:String, value:Int) {
            setModPlayfield(name, value);
        });
        set('addPlayfield', function(?x:Float = 0, ?y:Float = 0, ?z:Float = 0) {
            return addPlayfield(x, y, z);
        });
        set('removePlayfield', function(idx:Int) {
            removePlayfield(idx);
        });
        set('tweenModifier', function(modifier:String, val:Float, time:Float, ease:String, ?tag:String = null) {
            tweenModifier(modifier, val, time, ease, null, tag);
        });
        set('tweenModifierSubValue', function(modifier:String, subValue:String, val:Float, time:Float, ease:String, ?tag:String = null) {
            tweenModifierSubValue(modifier, subValue, val, time, ease, null, tag);
        });
        set('setModEaseFunc', function(name:String, ease:String, ?tag:String = null) {
            setModEaseFunc(name, ease);
        });
        // en HScript "set" y "ease" se llaman así (como en el fork de EdwhakKB)
        set('setModValue', function(beat:Float, argsAsString:String) {
            ModchartFuncs.set(beat, argsAsString);
        });
        set('easeModValue', function(beat:Float, time:Float, easeStr:String, argsAsString:String, ?tag:String = null) {
            ModchartFuncs.ease(beat, time, easeStr, argsAsString, null, tag);
        });
        set('getMod', getMod);
        set('getSubMod', getSubMod);
        set('setModchartingToolsVersion', fluxmodchart.FluxModChart.setMTVersion);

        set('PlayfieldRenderer', PlayfieldRenderer);
        set('ModchartUtil', ModchartUtil);
        set('Modifier', Modifier);
        set('ModifierSubValue', ModifierSubValue);
        set('NoteMovement', NoteMovement);
        set('NotePositionData', NotePositionData);
        set('ModchartFile', ModchartFile);
        set('ModchartFuncs', ModchartFuncs);
        set('ModchartEventManager', ModchartEventManager);
        set('ModchartEvent', ModchartEvent);
        set('ModTable', ModTable);
        set('SimpleQuaternion', SimpleQuaternion);
    }

    /** La clase de un modificador por su nombre ("Drunk", "DrunkXModifier"...), o null. */
    public static function resolveModifierClass(modClass:String):Class<Dynamic>
    {
        if (modClass == null)
            return null;
        var packs = ['modcharting.'];
        var version = fluxmodchart.FluxModChart.mtVersion;
        if (version != 'edwhak')
            packs.unshift('modcharting.variants.' + version + '.');
        for (pack in packs)
        {
            var mod = Type.resolveClass(pack + modClass);
            if (mod == null) {mod = Type.resolveClass(pack + modClass + "Modifier");} //dont need to add "Modifier" to the end of every mod
            if (mod != null)
                return mod;
        }
        return null;
    }

    public static function startMod(name:String, modClass:String, type:String = '', pf:Int = -1, ?instance:Dynamic = null)
    {
        var renderer = PlayfieldRenderer.get();
        if (instance == null)
        {
            instance = renderer.instance;
            renderer.use();
            if (renderer.modchart != null && renderer.modchart.scriptListen)
            {
                renderer.modchart.data.modifiers.push([name, modClass, type, pf]);
            }
        }
        if (type == null)
            type = '';

        if (renderer.modchart != null && renderer.modchart.customModifiers.exists(modClass))
        {
            var modifier = new Modifier(name, getModTypeFromString(type), pf);
            var custom = renderer.modchart.customModifiers.get(modClass);
            if (custom.interp != null)
                custom.set('instance', instance);
            custom.initMod(modifier); //need to do it this way instead because using current value in the modifier script didnt work
            renderer.modifierTable.add(modifier);
            return;
        }

        var mod = resolveModifierClass(modClass);
        if (mod != null)
        {
            var modType = getModTypeFromString(type);
            var modifier = Type.createInstance(mod, [name, modType, pf]);
            renderer.modifierTable.add(modifier);
        }
        else
            PlayfieldRenderer.warn('No existe el modificador "$modClass" (startMod de "$name")');
    }
    public static function getModTypeFromString(type:String)
    {
        var modType = ModifierType.ALL;
        switch ((type != null ? type : '').toLowerCase())
        {
            case 'player':
                modType = ModifierType.PLAYERONLY;
            case 'opponent':
                modType = ModifierType.OPPONENTONLY;
            case 'lane' | 'lanespecific':
                modType = ModifierType.LANESPECIFIC;
        }
        return modType;
    }

    public static function setMod(name:String, value:Float, ?instance:Dynamic = null)
    {
        var renderer = PlayfieldRenderer.get();
        if (instance == null)
            renderer.use();
        if (renderer.modchart != null && renderer.modchart.scriptListen)
        {
            renderer.modchart.data.events.push(["set", [0, value+","+name]]);
        }
        if (renderer.modifierTable.modifiers.exists(name))
            renderer.modifierTable.modifiers.get(name).currentValue = value;
    }
    public static function setSubMod(name:String, subValName:String, value:Float, ?instance:Dynamic = null)
    {
        var renderer = PlayfieldRenderer.get();
        if (instance == null)
            renderer.use();
        if (renderer.modchart != null && renderer.modchart.scriptListen)
        {
            renderer.modchart.data.events.push(["set", [0, value+","+name+":"+subValName]]);
        }
        if (renderer.modifiers.exists(name))
        {
            if (renderer.modifiers.get(name).subValues.exists(subValName))
                renderer.modifiers.get(name).subValues.get(subValName).value = value;
            else
                renderer.modifiers.get(name).subValues.set(subValName, new ModifierSubValue(value));
        }
    }
    public static function setModTargetLane(name:String, value:Int, ?instance:Dynamic = null)
    {
        var renderer = PlayfieldRenderer.get();
        if (renderer.modifierTable.modifiers.exists(name))
            renderer.modifierTable.modifiers.get(name).targetLane = value;
    }
    public static function setModPlayfield(name:String, value:Int, ?instance:Dynamic = null)
    {
        var renderer = PlayfieldRenderer.get();
        if (renderer.modifierTable.modifiers.exists(name))
            renderer.modifierTable.modifiers.get(name).playfield = value;
    }
    /** Devuelve el número del playfield nuevo. */
    public static function addPlayfield(?x:Float = 0, ?y:Float = 0, ?z:Float = 0, ?instance:Dynamic = null):Int
    {
        var renderer = PlayfieldRenderer.get();
        if (instance == null)
            renderer.use();
        renderer.addNewPlayfield(x, y, z);
        return renderer.playfields.length - 1;
    }
    /**
     * FluxModChart: addPlayfield de Lua. Con x, y o z (o si ya se usa Modcharting Tools) es el
     * de Modcharting Tools; si no, el de FunkinModchart (un PlayField más, sin moverlo).
     */
    public static function addPlayfieldAuto(?x:Null<Float>, ?y:Null<Float>, ?z:Null<Float>):Int
    {
        if (x != null || y != null || z != null || PlayfieldRenderer.isUsed())
            return addPlayfield(x != null ? x : 0, y != null ? y : 0, z != null ? z : 0);
        return fluxmodchart.FluxModChart.addFunkinPlayfield();
    }
    public static function removePlayfield(idx:Int, ?instance:Dynamic = null)
    {
        var renderer = PlayfieldRenderer.get();
        renderer.removePlayfield(renderer.playfields[idx]);
    }

    public static function tweenModifier(modifier:String, val:Float, time:Float, ease:String, ?instance:Dynamic = null, ?tag:String = null)
    {
        var renderer = PlayfieldRenderer.get();
        if (instance == null)
            renderer.use();
        renderer.modifierTable.tweenModifier(modifier, val, time, ease, Modifier.beat, tag);
    }

    public static function tweenModifierSubValue(modifier:String, subValue:String, val:Float, time:Float, ease:String, ?instance:Dynamic = null, ?tag:String = null)
    {
        var renderer = PlayfieldRenderer.get();
        if (instance == null)
            renderer.use();
        renderer.modifierTable.tweenModifierSubValue(modifier, subValue, val, time, ease, Modifier.beat, tag);
    }

    public static function setModEaseFunc(name:String, ease:String, ?instance:Dynamic = null)
    {
        var renderer = PlayfieldRenderer.get();
        if (renderer.modifierTable.modifiers.exists(name))
        {
            var mod = renderer.modifierTable.modifiers.get(name);
            if (Std.isOfType(mod, EaseCurveModifier))
            {
                var temp:Dynamic = mod;
                var castedMod:EaseCurveModifier = temp;
                castedMod.setEase(ease);
            }
        }
    }

    /** Parte "valor, modificador, valor, modificador..." como Modcharting Tools (sin espacios). */
    static function splitArgs(argsAsString:String):Array<String>
    {
        if (argsAsString == null)
            return [];
        // FluxModChart: también saca tabs y saltos de línea de los nombres (los [[ ]] de Lua los tienen)
        return [for (arg in argsAsString.trim().replace(' ', '').split(',')) arg.trim()];
    }

    public static function set(beat:Float, argsAsString:String, ?instance:Dynamic = null)
    {
        var renderer = PlayfieldRenderer.get();
        if (instance == null)
        {
            renderer.use();
            if (renderer.modchart != null && renderer.modchart.scriptListen)
            {
                renderer.modchart.data.events.push(["set", [beat, argsAsString]]);
            }
        }
        var args = splitArgs(argsAsString);

        renderer.eventManager.addEvent(beat, function(arguments:Array<String>) {
            var modifiers = renderer.modifierTable.modifiers;
            for (i in 0...Math.floor(arguments.length/2))
            {
                var name:String = Std.string(arguments[1 + (i*2)]);
                var value:Float = Std.parseFloat(arguments[0 + (i*2)]);
                if(Math.isNaN(value))
                    value = 0;
                if (modifiers.exists(name))
                {
                    modifiers.get(name).currentValue = value;
                }
                else
                {
                    var subModCheck = name.split(':');
                    if (subModCheck.length > 1)
                    {
                        var modName = subModCheck[0];
                        var subModName = subModCheck[1];
                        if (modifiers.exists(modName) && modifiers.get(modName).subValues.exists(subModName))
                            modifiers.get(modName).subValues.get(subModName).value = value;
                    }
                }
            }
        }, args);
    }
    public static function ease(beat:Float, time:Float, ease:String, argsAsString:String, ?instance:Dynamic = null, ?tag:String = null):Void
    {
        var renderer = PlayfieldRenderer.get();
        if (instance == null)
        {
            renderer.use();
            if (renderer.modchart != null && renderer.modchart.scriptListen)
            {
                renderer.modchart.data.events.push(["ease", [beat, time, ease, argsAsString, tag]]);
            }
        }

        if(Math.isNaN(time))
            time = 1;

        var args = splitArgs(argsAsString);

        var func = function(arguments:Array<String>) {
            // la duración pasa a segundos con el tempo de cuando corre el evento (como en Modcharting Tools)
            var seconds = time*Conductor.crochet*0.001;
            for (i in 0...Math.floor(arguments.length/2))
            {
                var name:String = Std.string(arguments[1 + (i*2)]);
                var value:Float = Std.parseFloat(arguments[0 + (i*2)]);
                if(Math.isNaN(value))
                    value = 0;
                var subModCheck = name.split(':');
                if (subModCheck.length > 1)
                {
                    var modName = subModCheck[0];
                    var subModName = subModCheck[1];
                    renderer.modifierTable.tweenModifierSubValue(modName, subModName, value, seconds, ease, beat, tag);
                }
                else
                    renderer.modifierTable.tweenModifier(name, value, seconds, ease, beat, tag);
            }
        };
        renderer.eventManager.addEvent(beat, func, args);
    }

    /** FluxModChart: el valor de un modificador (0 si no existe). */
    public static function getMod(name:String):Float
    {
        var renderer = PlayfieldRenderer.get();
        if (renderer.modifierTable.modifiers.exists(name))
            return renderer.modifierTable.modifiers.get(name).currentValue;
        return 0;
    }
    /** FluxModChart: el valor de un submodificador (0 si no existe). */
    public static function getSubMod(name:String, subValName:String):Float
    {
        var renderer = PlayfieldRenderer.get();
        if (renderer.modifierTable.modifiers.exists(name))
        {
            var sub = renderer.modifierTable.modifiers.get(name).subValues.get(subValName);
            if (sub != null)
                return sub.value;
        }
        return 0;
    }
}
