class_name AshWall
extends StaticBody3D
## El muro de ceniza del norte: una pared alta, gris pálida, con colisión. Es la
## salida bloqueada de la Hondonada. En mundo.5 se abrirá al vencer al jefe:
## quien lo decida solo tiene que llamar a `open()`.
## Analogía web: un modal que está "cerrado" hasta que alguien llama a close().

var is_open: bool = false


## Abre el muro: lo esconde (con su bruma y sus partículas) y quita la colisión.
func open() -> void:
	if is_open:
		return
	is_open = true
	hide()
	for child: Node in get_children():
		if child is CollisionShape3D:
			# set_deferred: no se puede cambiar la física en pleno paso de física.
			(child as CollisionShape3D).set_deferred("disabled", true)
