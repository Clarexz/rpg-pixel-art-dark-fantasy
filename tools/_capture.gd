extends Node
const WORLD: PackedScene = preload("res://world/world.tscn")
const OUT: String = "/mnt/project-files/mundo/mundo3/"
func _ready() -> void:
	RivalRegistry.save_enabled = false
	Piedra.save_enabled = false
	Inventory.save_enabled = false
	Piedra.use_record(PlayerRecord.new())
	var w: World = WORLD.instantiate() as World
	var zp: String = OS.get_environment("ZONEPATH")
	w.start_zone = load(zp if zp != "" else "res://world/zones/hondonada_plano/hondonada_plano.tscn") as PackedScene
	add_child(w)
	await get_tree().create_timer(1.0).timeout
	var p: Player = w.get_node("Player")
	w.get_node("HUD").hide()
	p.set_physics_process(false)
	p._weapon.hide()
	var head: Node3D = p.get_node("Head")
	var shots: Array = [
		["1-desde-la-loma", Vector3(0, 13.7, -4.5), 0.0, 3.0],
		["2-desde-el-pueblo", Vector3(14, 1.7, -78), 0.0, 0.0],
		["3-vista-aerea", Vector3(0, 140, 40), 0.0, -38.0],
		["4-bloque-rojo", Vector3(-24, 0, -22), 0.0, -6.0],
	]
	if zp != "":
		shots = [["pais", Vector3(-13, 21.5, -22), 0.0, 0.0]]
	for s: Array in shots:
		p.global_position = s[1]
		p.rotation.y = s[2]
		head.rotation.x = deg_to_rad(s[3])
		if s[0] == "4-bloque-rojo":
			var b: HondonadaBuilder = w.zone.get_node("Builder")
			p.global_position.y = b.height_at(-24, -22) + 0.1
			var e: Enemy = w.zone.get_node("Enemies/Scavenger1")
			e.set_physics_process(false)
			e.global_position = Vector3(-24, b.height_at(-24, -30) + 0.05, -30)
		for i: int in 12:
			await get_tree().process_frame
		var img: Image = get_viewport().get_texture().get_image()
		img.save_png(OUT + s[0] + ".png")
		print("guardada ", s[0], " ", img.get_size())
	get_tree().quit()
