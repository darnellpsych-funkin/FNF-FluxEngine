class_name Estrella
extends Sprite2D
# Un archivo con class_name es una clase para los otros .gd del mod: el juego no lo corre solo.
# Desde cualquier script:
#
#   var e := Estrella.new(Vector2(300, 100))
#   e.agarrada.connect(func(): print("¡una menos!"))
#   add_child(e)

signal agarrada

@export var velocidad := 120.0


func _init(donde := Vector2.ZERO) -> void:
	texture = load("res://images/estrella.png") # "res://" es la carpeta del mod
	position = donde # en un Sprite2D, position es el centro


func _process(delta: float) -> void:
	position.y += velocidad * delta
	rotation_degrees += 90 * delta
	if position.y > 900:
		queue_free()


func agarrar() -> void:
	agarrada.emit()
	set_process(false)
	var tween := create_tween().set_parallel()
	tween.tween_property(self, "scale", Vector2(2, 2), 0.3)
	tween.tween_property(self, "modulate:a", 0.0, 0.3)
	tween.chain().tween_callback(queue_free)
