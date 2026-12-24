package flux.langs.gdscript;

import flux.langs.gdscript.GdValues;

/** El `event` de _input(event): una tecla, un botón del mouse o el mouse que se movió. */
class GdInputEvent extends GdValue
{
	/** InputEventKey, InputEventMouseButton o InputEventMouseMotion */
	public var kind(default, null):String;

	/** El número de la tecla (KEY_*) o del botón (MOUSE_BUTTON_*) */
	public var code(default, null):Int;

	public var pressed(default, null):Bool;
	public var position(default, null):GdVector2;
	public var relative(default, null):GdVector2;

	public function new(kind:String, code:Int, pressed:Bool, ?position:GdVector2, ?relative:GdVector2)
	{
		this.kind = kind;
		this.code = code;
		this.pressed = pressed;
		this.position = position != null ? position : new GdVector2(0, 0);
		this.relative = relative != null ? relative : new GdVector2(0, 0);
	}

	override public function getField(name:String):Dynamic
	{
		return switch (name)
		{
			case 'pressed': pressed;
			case 'echo' | 'double_click' | 'canceled': false;
			case 'keycode' | 'scancode' | 'physical_keycode' | 'key_label' if (kind == 'InputEventKey'): code;
			case 'button_index' if (kind == 'InputEventMouseButton'): code;
			case 'position' | 'global_position' if (kind != 'InputEventKey'): position;
			case 'relative' | 'screen_relative' if (kind == 'InputEventMouseMotion'): relative;
			default: GdValue.NONE;
		}
	}

	override public function callMethod(interp:GdInterp, name:String, args:Array<Dynamic>):Dynamic
	{
		switch (name)
		{
			case 'is_action_pressed':
				return pressed && isAction(args[0], 'just_pressed');
			case 'is_action_released':
				return !pressed && isAction(args[0], 'just_released');
			case 'is_action':
				return isAction(args[0], 'just_pressed') || isAction(args[0], 'just_released');
			case 'is_pressed':
				return pressed;
			case 'is_released':
				return !pressed;
			case 'is_echo':
				return false;
			case 'as_text' | 'as_text_keycode':
				var key:String = GdKeys.nameOf(code);
				return kind == 'InputEventKey' && key != null ? key.charAt(0) + key.substr(1).toLowerCase() : kind;
			case 'get_class':
				return kind;
			default:
				return GdValue.NONE;
		}
	}

	/** La acción se hizo en este mismo cuadro, y con el teclado si el evento es de una tecla. */
	function isAction(action:Dynamic, what:String):Bool
		return kind == 'InputEventKey' && GdHost.platform.action(GdOps.str(action), what) && GdHost.platform.actionHasKey(GdOps.str(action), code);

	override public function typeName():String
		return kind;
}
