class_name AnchorStone
extends Node3D
## Piedra-ancla: un monolito con vetas ámbar. Aquí es SOLO decorado; el
## descanso lo hará otro equipo. Se reconoce por el grupo `anchor_stone` y por
## `anchor_id` (&"loma", &"plaza").

@export var anchor_id: StringName = &""


func _enter_tree() -> void:
	add_to_group("anchor_stone")
