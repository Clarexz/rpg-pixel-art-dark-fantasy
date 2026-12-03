extends Node
## Prueba automática de la Hondonada del plano nuevo (mundo.3):
## 1) la zona carga por World y el PlayerStart queda sobre el suelo,
## 2) el relieve: la Loma más alta que el pueblo, el Otero sobresale, la
##    Fundición plana a +4, el estanque hundido y las paredes altas,
## 3) hay 5 enemigos comunes con bloque rojo (placeholder_block),
## 4) el muro de ceniza (AshWall) tiene colisión y se abre con open(),
## 5) existe la Ciudadela lejana y la paleta de la zona está puesta,
## 6) el jugador se apoya en el suelo y no se hunde caminando al norte,
## mundo.4 (lugares):
## 8) el pueblo: >= 12 casas con colisión, lejos de enemigos y del camino,
## 9) la Fundición: portón cerrado con colisión (y open()), 3 chimeneas,
## 10) el campanario sobre el Otero, 11) las 2 piedras-ancla,
## 12) las rejas de los atajos: abren solo desde el lado del valle,
## 13) el camino principal sigue caminable y los flancos de la Loma son un escalón,
## 14) el Escorial tapa la nave desde la Loma (no las chimeneas) y se ve desde el Otero.
## Corre en CI con: godot --headless --path . res://tools/tests/hondonada_plano_test.tscn

const WORLD: PackedScene = preload("res://world/world.tscn")
const ZONE: PackedScene = preload("res://world/zones/hondonada_plano/hondonada_plano.tscn")

var _failures: PackedStringArray = []
var _world: World


func _ready() -> void:
	RivalRegistry.save_enabled = false
	Piedra.save_enabled = false
	Inventory.save_enabled = false
	Piedra.use_record(PlayerRecord.new())
	_world = WORLD.instantiate() as World
	_world.start_zone = ZONE
	var t0: int = Time.get_ticks_msec()
	add_child(_world)
	print("  zona armada en %d ms" % (Time.get_ticks_msec() - t0))
	await _run()
	if _failures.is_empty():
		print("HONDONADA PLANO TEST OK")
		get_tree().quit(0)
	else:
		for f: String in _failures:
			printerr("HONDONADA PLANO TEST FAIL: ", f)
		get_tree().quit(1)


func _run() -> void:
	var player: Player = _world.get_node("Player")
	player.settings.haptics_enabled = false
	_check(_world.zone != null and _world.zone.zone_id() == &"hondonada_plano", "la zona inicial debería ser hondonada_plano")
	if _world.zone == null:
		return
	var b: HondonadaBuilder = _world.zone.get_node("Builder")
	var start: Vector3 = (_world.zone.get_node("PlayerStart") as Node3D).global_position

	print("Paso 1: PlayerStart sobre el suelo")
	_check(absf(start.y - b.height_at(start.x, start.z)) < 0.5, "PlayerStart no está sobre el terreno")
	_check(absf(start.x) < 0.01 and absf(start.z + 4.5) < 0.01, "PlayerStart debería estar en (0, -4.5)")

	print("Paso 2: relieve")
	var loma: float = b.height_at(0.0, -12.0)
	var pueblo: float = b.height_at(21.0, -90.0)
	var otero: float = b.height_at(12.0, -159.0)
	var otero_lado: float = b.height_at(12.0, -125.0)
	var fundicion: float = b.height_at(78.0, -201.0)
	var estanque: float = b.height_at(-39.0, -90.0)
	var pared: float = b.height_at(125.0, -132.0)
	print("  loma %.1f pueblo %.1f otero %.1f fundición %.1f estanque %.1f pared %.1f" % [loma, pueblo, otero, fundicion, estanque, pared])
	_check(loma > 11.0, "la Loma debería estar a ~+12 m (%.1f)" % loma)
	_check(loma > pueblo + 8.0, "la Loma debería estar bastante más alta que el pueblo")
	_check(absf(pueblo) < 0.5, "el pueblo debería ser plano ~0 (%.1f)" % pueblo)
	_check(otero > otero_lado + 6.0, "el Otero debería sobresalir (%.1f vs %.1f)" % [otero, otero_lado])
	_check(absf(fundicion - 4.0) < 0.3, "la Fundición debería estar a ~+4 (%.1f)" % fundicion)
	_check(estanque < -1.0, "el estanque debería estar hundido (%.1f)" % estanque)
	_check(pared > 30.0, "la pared del valle debería pasar de +30 m (%.1f)" % pared)
	# Un camino hundido respecto a su orilla (el tramo plano del pueblo).
	var en_camino: float = b.height_at(6.0, -90.0)
	var al_lado: float = b.height_at(12.0, -88.0)
	_check(en_camino < al_lado - 0.2, "el camino debería estar hundido (%.2f vs %.2f)" % [en_camino, al_lado])
	_check(HondonadaBuilder.polyline_distance(Vector2(0, -20), [Vector2(0, 0), Vector2(0, -40)] as Array[Vector2]) < 0.01, "polyline_distance falla")

	print("Paso 3: enemigos con bloque rojo")
	var enemies: Array[Enemy] = _world.zone.enemies()
	_check(enemies.size() == 5, "debería haber 5 enemigos, hay %d" % enemies.size())
	for e: Enemy in enemies:
		_check(e.placeholder_block, "%s no tiene placeholder_block" % e.name)
		_check(e.get_node_or_null("PlaceholderBlock") != null, "%s no tiene su bloque rojo" % e.name)
		_check(not (e.get_node("Sprite") as Sprite3D).visible, "%s muestra el sprite" % e.name)
		_check(not e.is_rival(), "%s es un rival; deberían ser comunes" % e.name)
		_check(e.engaged.get_connections().size() == 1, "%s no está conectado a World" % e.name)
		var diff: float = e.global_position.y - b.height_at(e.global_position.x, e.global_position.z)
		_check(diff > -0.3 and diff < 1.5, "%s no está apoyado en el terreno (dif %.2f)" % [e.name, diff])

	print("Paso 4: muro de ceniza")
	var wall: AshWall = _world.zone.get_node_or_null("Builder/AshWall") as AshWall
	_check(wall != null, "no existe AshWall")
	if wall:
		var shapes: int = 0
		for c: Node in wall.get_children():
			if c is CollisionShape3D and not (c as CollisionShape3D).disabled:
				shapes += 1
		_check(shapes >= 1, "AshWall no tiene colisión")
		_check(wall.visible, "AshWall debería verse cerrado")

	print("Paso 5: Ciudadela y paleta")
	var citadel: Node3D = _world.zone.get_node_or_null("Builder/Citadel") as Node3D
	_check(citadel != null, "no existe la Ciudadela")
	if citadel:
		_check(citadel.global_position.z < -900.0 and citadel.global_position.z > -1200.0, "la Ciudadela debería estar entre Z -900 y -1200")
		_check(citadel.get_node_or_null("CitadelBell") != null, "falta la campana")
	_check(_world.zone.data.palette_lut != null, "la zona no tiene palette_lut")
	_check(Graphics.has_palette(), "Graphics no tiene la paleta puesta")

	print("Paso 6: caminar al norte no hunde al jugador")
	for i: int in 60:
		await get_tree().physics_frame
	var ground: float = b.height_at(player.global_position.x, player.global_position.z)
	_check(absf(player.global_position.y - ground) < 1.5, "el jugador no está sobre el terreno (y=%.2f, terreno=%.2f)" % [player.global_position.y, ground])
	player.sprinting = true
	player.move_input = Vector2(0.0, -1.0)
	var worst: float = INF
	for i: int in 300:
		await get_tree().physics_frame
		var p: Vector3 = player.global_position
		worst = minf(worst, p.y - b.height_at(p.x, p.z))
	player.move_input = Vector2.ZERO
	player.sprinting = false
	var moved: float = player.global_position.distance_to(start)
	print("  avanzó %.1f m; margen mínimo sobre el terreno %.2f m" % [moved, worst])
	_check(moved > 10.0, "el jugador casi no avanzó (%.1f m)" % moved)
	_check(worst > -0.3, "el jugador se hundió bajo el terreno (%.2f m)" % worst)

	print("Paso 7: open() quita el muro")
	if wall:
		wall.open()
		await _frames(2)
		_check(not wall.visible, "AshWall debería esconderse con open()")
		for c: Node in wall.get_children():
			if c is CollisionShape3D:
				_check((c as CollisionShape3D).disabled, "open() debería quitar la colisión")

	await _lugares(b, player)

	Graphics.set_palette_lut(null)


## Pruebas de mundo.4: pueblo, Fundición, campanario, anclas, atajos y relieve.
func _lugares(b: HondonadaBuilder, player: Player) -> void:
	print("Paso 8: pueblo en ruinas")
	var village: Node = b.get_node_or_null("Village")
	_check(village != null, "no existe el nodo Village")
	var houses: Array[StaticBody3D] = []
	if village:
		for n: Node in village.get_children():
			if n is StaticBody3D and n.has_meta("rect"):
				houses.append(n as StaticBody3D)
	print("  casas: %d" % houses.size())
	_check(houses.size() >= 12, "debería haber al menos 12 casas, hay %d" % houses.size())
	var enemy_pts: Array[Vector2] = [Vector2(27, -72), Vector2(6, -95)]
	for h: StaticBody3D in houses:
		var r: Rect2 = h.get_meta("rect")
		var cs: CollisionShape3D = h.get_child(0) as CollisionShape3D
		_check(cs != null and cs.shape is BoxShape3D and not cs.disabled, "%s no tiene colisión" % h.name)
		_check(r.size.x >= 5.0 and r.size.x <= 8.0 and r.size.y >= 5.0 and r.size.y <= 8.0, "%s mide fuera de 5-8 m" % h.name)
		for e: Vector2 in enemy_pts:
			_check(LugaresBuilder.rect_distance(e, r) >= 4.0, "%s está a menos de 4 m de un enemigo %s" % [h.name, e])
		_check(LugaresBuilder.rect_distance(Vector2(18, -108), r) >= 10.0, "%s invade la Plaza" % h.name)
		var x: float = r.position.x
		while x <= r.end.x:
			var z: float = r.position.y
			while z <= r.end.y:
				_check(b.path_distance(x, z) > 2.5, "%s está sobre el camino (%.1f, %.1f)" % [h.name, x, z])
				z += 1.0
			x += 1.0
	for i: int in houses.size():
		for j: int in range(i + 1, houses.size()):
			var ra: Rect2 = houses[i].get_meta("rect")
			var rb: Rect2 = houses[j].get_meta("rect")
			var gap: float = maxf(maxf(ra.position.x - rb.end.x, rb.position.x - ra.end.x), maxf(ra.position.y - rb.end.y, rb.position.y - ra.end.y))
			_check(gap >= 4.0, "%s y %s dejan una calle de menos de 4 m (%.1f)" % [houses[i].name, houses[j].name, gap])
	_check(absf(b.height_at(18.0, -108.0)) < 0.05 and absf(b.height_at(26.0, -108.0)) < 0.05, "la Plaza debería ser plana a 0 m")

	print("Paso 9: Fundición")
	var foundry: Node3D = b.get_node_or_null("Foundry") as Node3D
	_check(foundry != null, "no existe la Fundición")
	if foundry:
		var gate: FoundryGate = foundry.get_node_or_null("FoundryGate") as FoundryGate
		_check(gate != null, "no existe FoundryGate")
		if gate:
			_check(gate.visible and not gate.is_open, "FoundryGate debería estar cerrada")
			var gcs: CollisionShape3D = gate.get_node("Collision")
			_check(not gcs.disabled, "FoundryGate debería tener colisión")
			# Mira hacia el gólem (suroeste): su +Z apunta a (54, -159).
			var to_golem: Vector3 = Vector3(54.0, 0.0, -159.0) - gate.global_position
			to_golem.y = 0.0
			_check(gate.global_transform.basis.z.dot(to_golem.normalized()) > 0.95, "el portón no mira al patio del gólem")
		var tops: Array[float] = []
		for i: int in range(1, 4):
			var ch: Node3D = foundry.get_node_or_null("Chimney%d" % i) as Node3D
			_check(ch != null, "falta la chimenea %d" % i)
			if ch:
				tops.append(ch.global_position.y - 4.0)
				_check(ch.get_node_or_null("Smoke") is CPUParticles3D, "la chimenea %d no echa humo" % i)
		print("  alturas de chimeneas: %s" % [tops])
		_check(tops.size() == 3 and tops.min() >= 27.5 and tops.max() <= 35.0, "las chimeneas deberían medir 28-34 m")
		_check(tops.size() == 3 and absf(tops[0] - tops[1]) > 1.0 and absf(tops[1] - tops[2]) > 1.0, "las chimeneas deberían tener alturas distintas")
		_check(foundry.get_node_or_null("FoundryBody") != null, "la nave no tiene colisión")
		_check(foundry.get_node_or_null("FoundryGlow") != null, "falta el brillo de las ventanas")

	print("Paso 10: campanario")
	var tower: Node3D = b.get_node_or_null("BellTower") as Node3D
	_check(tower != null, "no existe el campanario")
	if tower:
		_check(Vector2(tower.global_position.x - 12.0, tower.global_position.z + 159.0).length() < 1.0, "el campanario debería estar en (12, -159)")
		_check(absf(tower.global_position.y - b.height_at(12.0, -159.0)) < 0.5, "el campanario no está sobre el Otero")
		_check(tower.get_node_or_null("TowerBody") != null, "la torre no tiene colisión")
		var top: float = (tower.get_node("BellTowerMesh") as MeshInstance3D).get_aabb().end.y
		_check(top >= 10.0 and top <= 13.0, "la torre debería medir 10-12 m (%.1f)" % top)

	print("Paso 11: piedras-ancla")
	var anchors: Array[Node] = get_tree().get_nodes_in_group("anchor_stone")
	var ids: Array[StringName] = []
	for a: Node in anchors:
		ids.append((a as AnchorStone).anchor_id)
	print("  anclas: %s" % [ids])
	_check(anchors.size() == 2 and ids.has(&"loma") and ids.has(&"plaza"), "deberían existir las anclas loma y plaza")
	for a: Node in anchors:
		var a3: Node3D = a as Node3D
		if (a as AnchorStone).anchor_id == &"plaza":
			_check(Vector2(a3.global_position.x - 18.0, a3.global_position.z + 108.0).length() < 0.5, "la ancla de la Plaza debería estar en (18, -108)")
		else:
			_check(Vector2(a3.global_position.x - 8.0, a3.global_position.z + 13.0).length() < 0.5, "la ancla de la Loma debería estar en (8, -13)")
			_check(a3.global_position.distance_to(Vector3(0.0, 12.0, -4.5)) > 3.0, "la ancla de la Loma estorba al PlayerStart")

	print("Paso 12: rejas de los atajos")
	player.move_input = Vector2.ZERO
	for gate_name: String in ["ShortcutGateWest", "ShortcutGateEast"]:
		var sg: ShortcutGate = b.find_child(gate_name, true, false) as ShortcutGate
		_check(sg != null, "no existe %s" % gate_name)
		if sg == null:
			continue
		_check(not sg.is_open and sg.visible, "%s debería empezar cerrada" % gate_name)
		_check(not (sg.get_node("Collision") as CollisionShape3D).disabled, "%s debería tener colisión" % gate_name)
		# Desde arriba (lado de la escalera, z local < 0): no abre ni por la detección ni por contacto.
		_check(not sg.touch_from(sg.to_global(Vector3(0.0, 1.0, -1.5))), "%s se abrió desde arriba" % gate_name)
		player.global_position = sg.to_global(Vector3(0.0, 0.6, -1.5))
		await _phys(4)
		_check(not sg.is_open, "%s se abrió con el jugador arriba" % gate_name)
		# Desde el valle: abre sola por el Area3D.
		player.global_position = sg.to_global(Vector3(0.0, 0.6, 1.5))
		await _phys(8)
		_check(sg.is_open, "%s no se abrió desde el valle" % gate_name)
		_check(not sg.visible and (sg.get_node("Collision") as CollisionShape3D).disabled, "%s abierta debería esconderse y quitar colisión" % gate_name)

	print("Paso 13: relieve de la Loma y caminos")
	var worst: float = 0.0
	for i: int in HondonadaBuilder.MAIN_PATH.size() - 1:
		var pa: Vector2 = HondonadaBuilder.MAIN_PATH[i]
		var pb: Vector2 = HondonadaBuilder.MAIN_PATH[i + 1]
		var steps: int = int(pa.distance_to(pb))
		for k: int in steps:
			var q: Vector2 = pa.lerp(pb, float(k) / steps)
			var gx: float = (b.height_at(q.x + 1.0, q.y) - b.height_at(q.x - 1.0, q.y)) * 0.5
			var gz: float = (b.height_at(q.x, q.y + 1.0) - b.height_at(q.x, q.y - 1.0)) * 0.5
			worst = maxf(worst, rad_to_deg(atan(Vector2(gx, gz).length())))
	print("  pendiente máxima del camino principal: %.1f°" % worst)
	_check(worst < 35.0, "el camino principal es muy empinado (%.1f°)" % worst)
	# Los flancos caen como escalón: >= 8 m en pocos metros, fuera del camino.
	_check(b.height_at(-40.0, -42.0) - b.height_at(-40.0, -52.0) > 8.0, "el flanco oeste de la Loma debería ser un escalón")
	_check(b.height_at(50.0, -42.0) - b.height_at(50.0, -52.0) > 8.0, "el flanco este de la Loma debería ser un escalón")
	_check(b.height_at(62.0, -12.0) - b.height_at(70.0, -12.0) > 8.0, "el borde este de la Loma debería ser un escalón")
	for ramp: Array[Vector2] in [HondonadaBuilder.WEST_RAMP, HondonadaBuilder.EAST_RAMP]:
		_check(b.height_at(ramp[0].x, ramp[0].y) < 1.0 and b.height_at(ramp[1].x, ramp[1].y) > 11.0, "la rampa debería subir del valle a la Loma")
		var rworst: float = 0.0
		for k: int in 25:
			var q: Vector2 = ramp[0].lerp(ramp[1], k / 24.0)
			var gx: float = (b.height_at(q.x + 1.0, q.y) - b.height_at(q.x - 1.0, q.y)) * 0.5
			var gz: float = (b.height_at(q.x, q.y + 1.0) - b.height_at(q.x, q.y - 1.0)) * 0.5
			rworst = maxf(rworst, rad_to_deg(atan(Vector2(gx, gz).length())))
		_check(rworst < 35.0, "la escalera es muy empinada (%.1f°)" % rworst)

	print("Paso 14: el Escorial y la vista a la Fundición")
	_check(b.height_at(78.0, -172.0) > 18.0, "el Escorial debería medir 18 m o más (%.1f)" % b.height_at(78.0, -172.0))
	_check(b.height_at(78.0, -166.0) - b.height_at(78.0, -161.0) > 12.0, "las laderas del Escorial deberían ser empinadas")
	# El tajo del camino (en codo) y el del atajo este quedan al nivel del suelo.
	for q: Vector2 in [Vector2(58, -165), Vector2(63, -171), Vector2(68, -178), Vector2(96, -172)]:
		_check(b.height_at(q.x, q.y) < 5.0, "el tajo en %s debería estar al nivel del suelo (%.1f)" % [q, b.height_at(q.x, q.y)])
	var fnode: Node3D = b.get_node("Foundry")
	var eye_loma: Vector3 = Vector3(0.0, b.height_at(0.0, -4.5) + 1.7, -4.5)
	var eye_otero: Vector3 = Vector3(16.0, b.height_at(16.0, -157.0) + 1.7, -157.0)
	var from_loma: float = _nave_visible(b, fnode, eye_loma)
	var from_otero: float = _nave_visible(b, fnode, eye_otero)
	print("  nave visible: desde la Loma %.0f%%, desde el Otero %.0f%%" % [from_loma * 100.0, from_otero * 100.0])
	_check(from_loma <= 0.10, "la nave se ve demasiado desde la Loma (%.0f%%)" % (from_loma * 100.0))
	_check(from_otero >= 0.60, "la nave debería verse desde el Otero (%.0f%%)" % (from_otero * 100.0))
	for i: int in range(1, 4):
		var top: Vector3 = (fnode.get_node("Chimney%d" % i) as Node3D).global_position
		_check(_sees(b, eye_loma, top), "la chimenea %d debería verse desde la Loma" % i)


## ¿Se ve `p` desde `eye`? Solo cuenta el terreno (muestrea la línea de visión).
func _sees(b: HondonadaBuilder, eye: Vector3, p: Vector3) -> bool:
	for s: int in range(1, 200):
		var q: Vector3 = eye.lerp(p, float(s) / 200.0)
		if b.height_at(q.x, q.z) > q.y:
			return false
	return true


## Qué fracción de una rejilla de 75 puntos de la nave se ve desde `eye`.
func _nave_visible(b: HondonadaBuilder, foundry: Node3D, eye: Vector3) -> float:
	var seen: int = 0
	var total: int = 0
	for lx: float in [-15.0, -7.5, 0.0, 7.5, 15.0]:
		for lz: float in [-9.0, 0.0, 9.0]:
			for ly: float in [0.0, 6.0, 12.0, 14.0, 16.0]:
				total += 1
				if _sees(b, eye, foundry.to_global(Vector3(lx, ly, lz))):
					seen += 1
	return float(seen) / float(total)


func _frames(n: int) -> void:
	for i: int in n:
		await get_tree().process_frame


func _phys(n: int) -> void:
	for i: int in n:
		await get_tree().physics_frame


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failures.append(message)
