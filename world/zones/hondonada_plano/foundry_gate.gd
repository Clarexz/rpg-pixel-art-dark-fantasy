class_name FoundryGate
extends StaticBody3D
## El portón de la Fundición: grande y cerrado. Hoy siempre está cerrado; el
## jefe (otro equipo) llamará a `open()` más adelante. Igual que AshWall.

var is_open: bool = false


## Abre el portón: lo esconde (con su brillo) y le quita la colisión.
func open() -> void:
	if is_open:
		return
	is_open = true
	hide()
	for child: Node in get_children():
		if child is CollisionShape3D:
			(child as CollisionShape3D).set_deferred("disabled", true)
