class_name ShortcutGate
extends StaticBody3D
## Reja de un atajo. Se abre sola cuando el jugador la toca DESDE EL LADO DEL
## VALLE (un Area3D de ese lado). Desde arriba no hay forma de abrirla: la reja
## te lo impide. Queda abierta mientras dure la sesión (todavía no hay guardado).
##
## Convención: el eje +Z local de la reja apunta hacia el lado del valle.
## Analogía web: un botón que solo responde si el clic viene de un lado.

signal opened

var is_open: bool = false


func _ready() -> void:
	var area: Area3D = get_node_or_null("ValleyTrigger") as Area3D
	if area:
		area.body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node3D) -> void:
	if body is Player:
		touch_from(body.global_position)


## Alguien toca la reja desde `world_pos`. Solo abre si está del lado del valle
## (z local positivo). Devuelve true si se abrió.
func touch_from(world_pos: Vector3) -> bool:
	if is_open:
		return false
	var local: Vector3 = to_local(world_pos)
	if local.z <= 0.0:
		return false  # viene desde arriba: no abre
	open()
	return true


## Abre la reja: la esconde y quita su colisión. Queda abierta.
func open() -> void:
	if is_open:
		return
	is_open = true
	hide()
	for child: Node in get_children():
		if child is CollisionShape3D:
			(child as CollisionShape3D).set_deferred("disabled", true)
	opened.emit()
