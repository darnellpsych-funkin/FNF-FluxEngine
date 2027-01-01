extends Node
# GDScript (.gd): el lenguaje de Godot Engine (https://godotengine.org), en SKEngine.
# Va en mods/TuMod/scripts/ o en mods/TuMod/data/<canción>/, como un .lua o un .hx.
# (Un .gdg en mods/TuMod/scripts/ es un script global.)

## Las señales de Godot: se avisan con emit() y las escucha quien quiera.
signal racha_nueva(cuantas: int)

enum Estado { TRANQUILO, CON_TODO }

const COLORES := [Color.CYAN, Color.GREEN, Color.HOT_PINK]

@onready var bf = boyfriend # lo del juego se usa directo (también game.boyfriend o $boyfriend)

var racha := 0
var estado := Estado.TRANQUILO
var cartel: Label
var barra: ColorRect


# _ready() corre cuando la canción ya cargó todo (como onCreatePost)
func _ready() -> void:
	var hud := CanvasLayer.new() # lo que va adentro se dibuja en el HUD
	add_child(hud)

	cartel = Label.new()
	cartel.text = "¡Hola desde GDScript!"
	cartel.position = Vector2(20, 120)
	cartel.add_theme_font_size_override("font_size", 28)
	cartel.add_theme_constant_override("outline_size", 6)
	cartel.add_theme_color_override("font_outline_color", Color.BLACK)
	hud.add_child(cartel)

	barra = ColorRect.new()
	barra.color = COLORES[0]
	barra.position = Vector2(20, 160)
	barra.size = Vector2(0, 8)
	hud.add_child(barra)

	racha_nueva.connect(_al_crecer_la_racha)
	presentacion()


# await espera sin trabar el juego: a un tiempo, a un tween, a una señal o a un beat
func presentacion() -> void:
	await song_start
	await wait(1.0)
	await create_tween().tween_property(cartel, "modulate:a", 0.0, 0.5).finished
	cartel.text = "Racha: 0"
	cartel.modulate = Color.WHITE

	await until_beat(32)
	estado = Estado.CON_TODO
	camGame.flash(Color.WHITE, 0.5)


# _process(delta) corre en cada cuadro (como onUpdate)
func _process(delta: float) -> void:
	barra.size.x = lerpf(barra.size.x, racha * 4.0, 8.0 * delta)


# Los eventos del juego van con su nombre (onBeatHit) o al estilo de Godot
func _on_beat_hit(beat: int) -> void:
	match estado:
		Estado.TRANQUILO:
			if beat % 4 == 0:
				camGame.zoom += 0.02
		Estado.CON_TODO:
			camGame.zoom += 0.04
			barra.color = COLORES[beat % COLORES.size()]


func good_note_hit(nota) -> void:
	if nota.isSustainNote:
		return
	racha += 1
	racha_nueva.emit(racha)


func note_miss(_nota) -> void:
	racha = 0


func _al_crecer_la_racha(cuantas: int) -> void:
	cartel.text = "Racha: %d" % cuantas
	if cuantas % 25 == 0:
		var tween := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_property(bf, "scale", Vector2(1.15, 1.15), 0.1)
		tween.tween_property(bf, "scale", Vector2.ONE, 0.2)
