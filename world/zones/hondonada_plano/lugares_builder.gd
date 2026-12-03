class_name LugaresBuilder
extends RefCounted
## Los "lugares" de la Hondonada (mundo.4), todos con formas simples (cajas y
## prismas) sin arte final: el pueblo en ruinas con la Plaza, la Fundición del
## jefe, el campanario roto del Otero, dos piedras-ancla y dos atajos con reja.
##
## Lo usa HondonadaBuilder al final de su _ready: `LugaresBuilder.new(self).build()`.
## Pide las alturas del suelo a `b.height_at` y cuelga todo de `b`.
## Para gastar poco, cada lugar junta TODA su geometría en una sola malla
## (ver LugaresGeom). Las colisiones son cajas simples (StaticBody3D + BoxShape3D).
## Ver docs/mundo-hondonada.md.

const FOUNDRY_CENTER: Vector2 = Vector2(78.0, -201.0)
const FOUNDRY_SIZE: Vector3 = Vector3(30.0, 12.0, 18.0)  # ancho, alto (alero), fondo
const GOLEM_POS: Vector2 = Vector2(54.0, -159.0)  # el patio al que mira el portón
const BELL_TOWER_POS: Vector2 = Vector2(12.0, -159.0)
const ENEMY_POSITIONS: Array[Vector2] = [Vector2(27, -72), Vector2(6, -95)]
const STONE: Color = Color(0.36, 0.33, 0.3)
const ROOF: Color = Color(0.07, 0.065, 0.075)
const AMBER: Color = Color(1.0, 0.6, 0.15)

var b: HondonadaBuilder
## Los rectángulos (x, z, ancho, fondo) de las casas, por si alguien los quiere.
var houses: Array[Rect2] = []


func _init(builder: HondonadaBuilder) -> void:
	b = builder


func build() -> void:
	_village()
	_foundry()
	_bell_tower()
	_anchor_stone(&"loma", Vector2(8.0, -13.0))
	_anchor_stone(&"plaza", Vector2(HondonadaBuilder.PLAZA.x, HondonadaBuilder.PLAZA.y))
	_shortcuts()


func _holder(node_name: String) -> Node3D:
	var n: Node3D = Node3D.new()
	n.name = node_name
	b.add_child(n)
	return n


## Cuerpo estático con una sola caja de colisión (`xf` es relativo al padre).
func _box_body(parent: Node, node_name: String, xf: Transform3D, size: Vector3) -> StaticBody3D:
	var body: StaticBody3D = StaticBody3D.new()
	body.name = node_name
	body.transform = xf
	var cs: CollisionShape3D = CollisionShape3D.new()
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	parent.add_child(body)
	return body


# --- 1. El pueblo en ruinas ----------------------------------------------------

## Distancia (m) de un punto a un rectángulo (0 si está dentro).
static func rect_distance(p: Vector2, r: Rect2) -> float:
	var dx: float = maxf(maxf(r.position.x - p.x, 0.0), p.x - r.end.x)
	var dy: float = maxf(maxf(r.position.y - p.y, 0.0), p.y - r.end.y)
	return Vector2(dx, dy).length()


## ¿Cabe una casa en `r`? Revisa la plaza, el camino, los enemigos, el estanque,
## los atajos, las otras casas (calles de 4 m o más) y que el suelo sea parejo.
func _house_fits(r: Rect2) -> bool:
	var plaza: Vector2 = Vector2(HondonadaBuilder.PLAZA.x, HondonadaBuilder.PLAZA.y)
	if rect_distance(plaza, r) < HondonadaBuilder.PLAZA.z + 2.0:
		return false
	for e: Vector2 in ENEMY_POSITIONS:
		if rect_distance(e, r) < 4.6:
			return false
	for o: Rect2 in houses:
		var gap_x: float = maxf(r.position.x - o.end.x, o.position.x - r.end.x)
		var gap_z: float = maxf(r.position.y - o.end.y, o.position.y - r.end.y)
		if maxf(gap_x, gap_z) < 4.2:
			return false
	var lo: float = INF
	var hi: float = -INF
	var x: float = r.position.x
	while x <= r.end.x + 0.01:
		var z: float = r.position.y
		while z <= r.end.y + 0.01:
			if b.path_distance(x, z) < 3.2 or b.shortcut_distance(x, z) < 3.0:
				return false
			if HondonadaBuilder.ell(x, z, HondonadaBuilder.ESTANQUE) < 1.2:
				return false
			var h: float = b.height_at(x, z)
			lo = minf(lo, h)
			hi = maxf(hi, h)
			z += 1.5
		x += 1.5
	if hi - lo > 1.3:
		return false
	return true


func _village() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 404
	# Candidatos (esquina de una casa) en una cuadrícula, del centro del pueblo hacia
	# afuera con un poco de azar: así las casas quedan juntas y salen más que al azar puro.
	var spots: Array[Vector2] = []
	var keys: Dictionary = {}
	var pl: Vector2 = Vector2(HondonadaBuilder.PLAZA.x, HondonadaBuilder.PLAZA.y)
	var gx: float = -2.0
	while gx <= 44.0:
		var gz: float = -126.0
		while gz <= -72.0:
			var p: Vector2 = Vector2(gx, gz)
			if HondonadaBuilder.ell(gx, gz, HondonadaBuilder.PUEBLO) < 1.2 or p.distance_to(pl) < 26.0:
				spots.append(p)
				keys[p] = HondonadaBuilder.ell(gx, gz, HondonadaBuilder.PUEBLO) + rng.randf() * 0.35
			gz += 1.0
		gx += 1.0
	spots.sort_custom(func(a: Vector2, c: Vector2) -> bool: return keys[a] < keys[c])
	var holder: Node3D = _holder("Village")
	var st: SurfaceTool = LugaresGeom.new_surface()
	for p: Vector2 in spots:
		if houses.size() >= 16:
			break
		var w: float = rng.randf_range(5.0, 7.5)
		var d: float = rng.randf_range(5.0, 7.5)
		var r: Rect2 = Rect2(p.x, p.y, w, d)
		if not _house_fits(r):
			continue
		houses.append(r)
		var idx: int = houses.size() - 1
		var h: float = rng.randf_range(4.0, 6.0)
		_house(st, r, idx % 3, h, rng)
		var low: float = INF
		for corner: Vector2 in [r.position, r.end, Vector2(r.position.x, r.end.y), Vector2(r.end.x, r.position.y)]:
			low = minf(low, b.height_at(corner.x, corner.y))
		var body: StaticBody3D = _box_body(holder, "House%02d" % (idx + 1), Transform3D(Basis.IDENTITY, Vector3(r.get_center().x, low - 0.5 + h * 0.5, r.get_center().y)), Vector3(w, h, d))
		body.set_meta("rect", r)
	holder.add_child(LugaresGeom.to_mesh(st, "HousesMesh"))


## Una casa: `kind` 0 = techo entero, 1 = medio techo y muro caído, 2 = sin techo.
func _house(st: SurfaceTool, r: Rect2, kind: int, h: float, rng: RandomNumberGenerator) -> void:
	var low: float = INF
	for corner: Vector2 in [r.position, r.end, Vector2(r.position.x, r.end.y), Vector2(r.end.x, r.position.y)]:
		low = minf(low, b.height_at(corner.x, corner.y))
	var y0: float = low - 0.5  # los muros se hunden un poco para no dejar huecos
	var hh: float = h + 0.5
	var t: float = 0.55
	var tone: float = rng.randf_range(0.85, 1.12)
	var col: Color = Color(STONE.r * tone, STONE.g * tone, STONE.b * tone)
	var x0: float = r.position.x
	var z0: float = r.position.y
	var x1: float = r.end.x
	var z1: float = r.end.y
	var full: Array[float] = [hh]
	var broken: Array[float] = [hh, hh * rng.randf_range(0.5, 0.75), hh * rng.randf_range(0.25, 0.45)]
	var broken2: Array[float] = [hh * rng.randf_range(0.3, 0.5), hh * rng.randf_range(0.6, 0.85), hh]
	# Muros norte/sur (largos) y oeste/este (entre ellos). Los de la casa en ruinas se parten.
	match kind:
		0:
			_wall(st, x0, z0, x1, z0 + t, y0, full, col, true)
			_wall(st, x0, z1 - t, x1, z1, y0, full, col, true)
			_wall(st, x0, z0 + t, x0 + t, z1 - t, y0, full, col, false)
			_wall(st, x1 - t, z0 + t, x1, z1 - t, y0, full, col, false)
		1:
			_wall(st, x0, z0, x1, z0 + t, y0, broken, col, true)
			_wall(st, x0, z1 - t, x1, z1, y0, full, col, true)
			_wall(st, x0, z0 + t, x0 + t, z1 - t, y0, broken2, col, false)
			_wall(st, x1 - t, z0 + t, x1, z1 - t, y0, full, col, false)
		_:
			_wall(st, x0, z0, x1, z0 + t, y0, broken, col, true)
			_wall(st, x0, z1 - t, x1, z1, y0, broken2, col, true)
			_wall(st, x0, z0 + t, x0 + t, z1 - t, y0, broken2, col, false)
			_wall(st, x1 - t, z0 + t, x1, z1 - t, y0, broken, col, false)
	# Techo a dos aguas, casi negro.
	var cx: float = (x0 + x1) * 0.5
	var cz: float = (z0 + z1) * 0.5
	if kind == 0:
		LugaresGeom.gable(st, Transform3D(Basis.IDENTITY, Vector3(cx, y0 + hh, cz)), r.size.x, r.size.y, 1.8, ROOF)
	elif kind == 1:
		# Solo cubre la mitad este: el resto del techo se cayó.
		LugaresGeom.gable(st, Transform3D(Basis.IDENTITY, Vector3(cx + r.size.x * 0.25, y0 + hh, cz)), r.size.x * 0.5, r.size.y, 1.6, ROOF)
	else:
		# Escombros dentro de la casa.
		for k: int in 3:
			var s: float = rng.randf_range(0.5, 1.1)
			LugaresGeom.box_at(st, Vector3(rng.randf_range(x0 + 1.5, x1 - 1.5), y0 + 0.5 + s * 0.3, rng.randf_range(z0 + 1.5, z1 - 1.5)), Vector3(s * 1.4, s * 0.7, s), col.darkened(0.25), rng.randf() * PI)
	# Puerta oscura mirando a la Plaza.
	var plaza: Vector2 = Vector2(HondonadaBuilder.PLAZA.x, HondonadaBuilder.PLAZA.y)
	var door: Color = Color(0.02, 0.02, 0.03)
	var dgy: float = y0 + 0.5 + 1.2
	if absf(plaza.x - cx) > absf(plaza.y - cz):
		var dx: float = x1 if plaza.x > cx else x0
		LugaresGeom.box_at(st, Vector3(dx, dgy, cz), Vector3(0.3, 2.4, 1.4), door)
	else:
		var dz: float = z1 if plaza.y > cz else z0
		LugaresGeom.box_at(st, Vector3(cx, dgy, dz), Vector3(1.4, 2.4, 0.3), door)


## Un muro recto (esquinas x0,z0 a x1,z1), partido en tramos de las alturas dadas.
func _wall(st: SurfaceTool, x0: float, z0: float, x1: float, z1: float, y0: float, heights: Array[float], col: Color, along_x: bool) -> void:
	var n: int = heights.size()
	for i: int in n:
		var hgt: float = heights[i]
		var tone: float = 1.0 - 0.06 * float(i % 2)
		var c: Color = Color(col.r * tone, col.g * tone, col.b * tone)
		var sx: float = (x1 - x0) / (n if along_x else 1)
		var sz: float = (z1 - z0) / (1 if along_x else n)
		var cx: float = x0 + sx * (i + 0.5 if along_x else 0.5)
		var cz: float = z0 + sz * (0.5 if along_x else i + 0.5)
		LugaresGeom.box_at(st, Vector3(cx, y0 + hgt * 0.5, cz), Vector3(sx, hgt, sz), c)


# --- 2. La Fundición -----------------------------------------------------------

func _foundry() -> void:
	var ground: float = b.height_at(FOUNDRY_CENTER.x, FOUNDRY_CENTER.y)
	# La fachada mira al patio (donde está el gólem): el +Z local apunta hacia allá.
	var to_yard: Vector2 = (GOLEM_POS - FOUNDRY_CENTER).normalized()
	var yaw: float = atan2(to_yard.x, to_yard.y)
	var holder: Node3D = _holder("Foundry")
	holder.transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(FOUNDRY_CENTER.x, ground, FOUNDRY_CENTER.y))
	var hx: float = FOUNDRY_SIZE.x * 0.5
	var hz: float = FOUNDRY_SIZE.z * 0.5
	var h_front: float = FOUNDRY_SIZE.y
	var h_back: float = FOUNDRY_SIZE.y + 4.0  # techo inclinado: más alto atrás
	var brick: Color = Color(0.2, 0.12, 0.1)
	var dark_roof: Color = Color(0.07, 0.065, 0.07)
	var st: SurfaceTool = LugaresGeom.new_surface()
	# La nave: una caja con la tapa inclinada.
	var c: Vector3 = Vector3(0.0, 7.0, 0.0)
	var fl: Vector3 = Vector3(-hx, -1.0, hz)
	var fr: Vector3 = Vector3(hx, -1.0, hz)
	var bl: Vector3 = Vector3(-hx, -1.0, -hz)
	var br: Vector3 = Vector3(hx, -1.0, -hz)
	var flt: Vector3 = Vector3(-hx, h_front, hz)
	var frt: Vector3 = Vector3(hx, h_front, hz)
	var blt: Vector3 = Vector3(-hx, h_back, -hz)
	var brt: Vector3 = Vector3(hx, h_back, -hz)
	LugaresGeom.quad_c(st, fl, fr, frt, flt, brick, c)  # fachada
	LugaresGeom.quad_c(st, bl, br, brt, blt, brick.darkened(0.2), c)  # trasera
	LugaresGeom.quad_c(st, fl, bl, blt, flt, brick.darkened(0.1), c)  # lado oeste
	LugaresGeom.quad_c(st, fr, br, brt, frt, brick.darkened(0.1), c)  # lado este
	LugaresGeom.quad_c(st, flt, frt, brt, blt, dark_roof, c)  # techo
	# Pilastras en la fachada y vigas del techo (relieve barato con cajas).
	for k: int in 7:
		var px: float = -hx + 2.5 + k * (FOUNDRY_SIZE.x - 5.0) / 6.0
		LugaresGeom.box_at(st, Vector3(px, h_front * 0.5, hz + 0.25), Vector3(1.0, h_front, 0.5), Color(0.12, 0.085, 0.08))
		LugaresGeom.box_at(st, Vector3(px, (h_front + h_back) * 0.5 + 0.15, 0.0), Vector3(0.6, 0.3, FOUNDRY_SIZE.z), Color(0.1, 0.09, 0.1))
	# Tres chimeneas altas en fila, de alturas distintas (28 a 34 m sobre la explanada).
	var tops: Array[float] = [28.0, 34.0, 31.0]
	for i: int in 3:
		var cxp: float = -9.0 + 9.0 * i
		var pos: Vector3 = Vector3(cxp, 10.0, -4.0)
		LugaresGeom.frustum(st, Transform3D(Basis.IDENTITY, pos), 1.9, 1.3, tops[i] - 10.0, 4, Color(0.19, 0.11, 0.09), PI / 4.0)
		LugaresGeom.box_at(st, Vector3(cxp, tops[i] + 0.2, -4.0), Vector3(3.0, 0.6, 3.0), Color(0.1, 0.07, 0.07))
		var marker: Marker3D = Marker3D.new()
		marker.name = "Chimney%d" % (i + 1)
		marker.position = Vector3(cxp, tops[i] + 0.5, -4.0)
		holder.add_child(marker)
		marker.add_child(_smoke(i))
	holder.add_child(LugaresGeom.to_mesh(st, "FoundryMesh"))
	# Ventanas altas con fuego dentro: un brillo naranja tenue (sin luz, 1 malla).
	var gl: SurfaceTool = LugaresGeom.new_surface()
	for k: int in 6:
		var wx: float = -12.5 + k * 5.0
		LugaresGeom.box_at(gl, Vector3(wx, 9.2, hz + 0.52), Vector3(1.3, 1.1, 0.1), Color.WHITE)
	holder.add_child(LugaresGeom.to_mesh(gl, "FoundryGlow", false, Color(0.85, 0.36, 0.08)))
	# Colisión de la nave (una caja; el techo inclinado se aproxima con el alto medio).
	_box_body(holder, "FoundryBody", Transform3D(Basis.IDENTITY, Vector3(0.0, 7.0, 0.0)), Vector3(FOUNDRY_SIZE.x, 15.0, FOUNDRY_SIZE.z))
	holder.add_child(_foundry_gate(hz))


## El portón grande de la fachada: hojas de hierro, tiras, y rendijas con fuego.
func _foundry_gate(hz: float) -> FoundryGate:
	var gate: FoundryGate = FoundryGate.new()
	gate.name = "FoundryGate"
	gate.position = Vector3(0.0, 0.0, hz + 0.5)
	var st: SurfaceTool = LugaresGeom.new_surface()
	var iron: Color = Color(0.1, 0.09, 0.1)
	LugaresGeom.box_at(st, Vector3(-2.3, 4.0, 0.0), Vector3(4.4, 8.0, 0.8), iron)
	LugaresGeom.box_at(st, Vector3(2.3, 4.0, 0.0), Vector3(4.4, 8.0, 0.8), iron)
	for y: float in [1.2, 4.0, 6.8]:
		LugaresGeom.box_at(st, Vector3(0.0, y, 0.45), Vector3(9.0, 0.4, 0.2), Color(0.17, 0.14, 0.13))
	LugaresGeom.box_at(st, Vector3(0.0, 8.4, 0.0), Vector3(9.6, 0.8, 1.0), Color(0.08, 0.07, 0.08))  # dintel
	gate.add_child(LugaresGeom.to_mesh(st, "GateMesh"))
	var gl: SurfaceTool = LugaresGeom.new_surface()
	for x: float in [-3.6, -2.0, 0.0, 2.0, 3.6]:
		LugaresGeom.box_at(gl, Vector3(x, 4.0, 0.42), Vector3(0.14, 5.4, 0.05), Color.WHITE)
	gate.add_child(LugaresGeom.to_mesh(gl, "GateGlow", false, Color(0.9, 0.4, 0.08)))
	var cs: CollisionShape3D = CollisionShape3D.new()
	cs.name = "Collision"
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = Vector3(9.0, 8.0, 0.8)
	cs.shape = shape
	cs.position = Vector3(0.0, 4.0, 0.0)
	gate.add_child(cs)
	return gate


## Humo gris que sube de una chimenea: pocos cartelitos que crecen y se apagan.
func _smoke(i: int) -> CPUParticles3D:
	var p: CPUParticles3D = CPUParticles3D.new()
	p.name = "Smoke"
	p.amount = 14
	p.lifetime = 12.0
	p.preprocess = 12.0 + i * 1.7  # ya viene "andando" desde el primer cuadro
	p.randomness = 0.4
	p.direction = Vector3(0.12, 1.0, 0.0)
	p.spread = 9.0
	p.gravity = Vector3(0.25, 0.0, 0.0)  # el viento lo empuja al este
	p.initial_velocity_min = 2.6
	p.initial_velocity_max = 3.4
	var grow: Curve = Curve.new()
	grow.add_point(Vector2(0.0, 0.5))
	grow.add_point(Vector2(1.0, 1.0))
	p.scale_amount_min = 3.0
	p.scale_amount_max = 6.0
	p.scale_amount_curve = grow
	var fade: Gradient = Gradient.new()
	fade.colors = PackedColorArray([Color(0.5, 0.48, 0.48, 0.55), Color(0.4, 0.38, 0.38, 0.0)])
	p.color_ramp = fade
	var q: QuadMesh = QuadMesh.new()
	q.size = Vector2.ONE
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true
	q.material = m
	p.mesh = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


# --- 3. El campanario roto -----------------------------------------------------

func _bell_tower() -> void:
	var g: float = b.height_at(BELL_TOWER_POS.x, BELL_TOWER_POS.y)
	var holder: Node3D = _holder("BellTower")
	holder.position = Vector3(BELL_TOWER_POS.x, g, BELL_TOWER_POS.y)
	var st: SurfaceTool = LugaresGeom.new_surface()
	var stone: Color = Color(0.37, 0.35, 0.32)
	# Cuerpo de la torre: 4 x 4 m, 8 m de alto (y un poco bajo tierra).
	LugaresGeom.box_at(st, Vector3(0.0, 3.7, 0.0), Vector3(4.0, 8.6, 4.0), stone)
	LugaresGeom.box_at(st, Vector3(0.0, 0.5, 0.0), Vector3(4.6, 1.0, 4.6), stone.darkened(0.15))  # zócalo
	# Huecos oscuros (ventanas del campanario) en las cuatro caras.
	var hole: Color = Color(0.02, 0.02, 0.03)
	LugaresGeom.box_at(st, Vector3(0.0, 5.0, 2.02), Vector3(1.3, 2.4, 0.1), hole)
	LugaresGeom.box_at(st, Vector3(0.0, 5.0, -2.02), Vector3(1.3, 2.4, 0.1), hole)
	LugaresGeom.box_at(st, Vector3(2.02, 5.0, 0.0), Vector3(0.1, 2.4, 1.3), hole)
	LugaresGeom.box_at(st, Vector3(-2.02, 5.0, 0.0), Vector3(0.1, 2.4, 1.3), hole)
	# Arriba, roto: cuatro pilares de alturas distintas y una losa caída de lado.
	var pillar_h: Array[float] = [3.6, 2.2, 3.0, 1.2]  # la cima queda a unos 11.6 m
	for i: int in 4:
		var px: float = 1.45 if i % 2 == 0 else -1.45
		var pz: float = 1.45 if i < 2 else -1.45
		LugaresGeom.box_at(st, Vector3(px, 8.0 + pillar_h[i] * 0.5, pz), Vector3(1.0, pillar_h[i], 1.0), stone.lightened(0.05 * i))
	var slab: Transform3D = Transform3D(Basis(Vector3(0, 0, 1), deg_to_rad(-17.0)), Vector3(0.0, 11.9, 1.45))
	LugaresGeom.box(st, slab, Vector3(3.9, 0.5, 1.0), stone.darkened(0.1))
	# Escombros al pie.
	LugaresGeom.box_at(st, Vector3(-3.0, 0.3, 1.8), Vector3(1.4, 0.8, 1.0), stone.darkened(0.2), 0.5)
	LugaresGeom.box_at(st, Vector3(3.2, 0.25, -2.2), Vector3(1.0, 0.6, 1.2), stone.darkened(0.2), 1.1)
	# La campana caída de lado, de bronce viejo.
	var bell: Transform3D = Transform3D(Basis(Vector3(0, 0, 1), -PI / 2.0 + 0.1), Vector3(3.6, 0.95, 0.4))
	LugaresGeom.frustum(st, bell, 0.95, 0.4, 1.5, 10, Color(0.42, 0.3, 0.14))
	LugaresGeom.box_at(st, Vector3(5.5, 0.3, 0.3), Vector3(0.25, 0.25, 0.25), Color(0.25, 0.2, 0.12))  # el badajo
	holder.add_child(LugaresGeom.to_mesh(st, "BellTowerMesh"))
	_box_body(holder, "TowerBody", Transform3D(Basis.IDENTITY, Vector3(0.0, 5.5, 0.0)), Vector3(4.0, 11.0, 4.0))


# --- 4. Piedras-ancla ----------------------------------------------------------

## Monolito oscuro de 1.2 x 2.8 m con vetas ámbar y un círculo de piedras bajas.
func _anchor_stone(id: StringName, at: Vector2) -> void:
	var node: AnchorStone = AnchorStone.new()
	node.name = "AnchorStone_%s" % id
	node.anchor_id = id
	node.position = Vector3(at.x, b.height_at(at.x, at.y), at.y)
	b.add_child(node)
	var rock: Color = Color(0.12, 0.11, 0.14)
	var st: SurfaceTool = LugaresGeom.new_surface()
	LugaresGeom.box_at(st, Vector3(0.0, 1.4, 0.0), Vector3(1.2, 2.8, 0.9), rock)
	LugaresGeom.box_at(st, Vector3(0.05, 2.95, 0.0), Vector3(0.9, 0.35, 0.7), rock.lightened(0.08))  # punta quebrada
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 11 + id.length()
	for k: int in 10:
		var a: float = TAU * k / 10.0 + rng.randf_range(-0.1, 0.1)
		var rad: float = 3.0 + rng.randf_range(-0.2, 0.2)
		var s: Vector3 = Vector3(rng.randf_range(0.6, 0.9), rng.randf_range(0.3, 0.5), rng.randf_range(0.5, 0.8))
		var gy: float = b.height_at(at.x + cos(a) * rad, at.y + sin(a) * rad) - node.position.y
		LugaresGeom.box_at(st, Vector3(cos(a) * rad, gy + s.y * 0.4, sin(a) * rad), s, rock.lightened(0.04 * (k % 3)), a)
	node.add_child(LugaresGeom.to_mesh(st, "StoneMesh"))
	# Vetas: tiras finas que brillan ámbar, delante y detrás del monolito.
	var gl: SurfaceTool = LugaresGeom.new_surface()
	for side: float in [1.0, -1.0]:
		var zf: float = 0.46 * side
		LugaresGeom.box_at(gl, Vector3(-0.3, 0.9, zf), Vector3(0.07, 1.2, 0.04), Color.WHITE)
		LugaresGeom.box_at(gl, Vector3(-0.1, 1.6, zf), Vector3(0.5, 0.07, 0.04), Color.WHITE)
		LugaresGeom.box_at(gl, Vector3(0.15, 1.9, zf), Vector3(0.07, 0.9, 0.04), Color.WHITE)
		LugaresGeom.box_at(gl, Vector3(0.3, 1.1, zf), Vector3(0.07, 0.8, 0.04), Color.WHITE)
		LugaresGeom.box_at(gl, Vector3(0.0, 2.55, zf), Vector3(0.45, 0.07, 0.04), Color.WHITE)
	node.add_child(LugaresGeom.to_mesh(gl, "Veins", false, Color(0.9, 0.55, 0.14)))
	_box_body(node, "Collision", Transform3D(Basis.IDENTITY, Vector3(0.0, 1.4, 0.0)), Vector3(1.2, 2.8, 0.9))
	var lamp: OmniLight3D = OmniLight3D.new()
	lamp.name = "Glow"
	lamp.position = Vector3(0.0, 1.8, 0.0)
	lamp.light_color = Color(1.0, 0.65, 0.3)
	lamp.light_energy = 0.8
	lamp.omni_range = 7.0
	lamp.shadow_enabled = false
	node.add_child(lamp)


# --- 5. Atajos con reja --------------------------------------------------------

func _shortcuts() -> void:
	var holder: Node3D = _holder("Shortcuts")
	var st: SurfaceTool = LugaresGeom.new_surface()
	var walls: StaticBody3D = StaticBody3D.new()
	walls.name = "StairWalls"
	holder.add_child(walls)
	_stairs(holder, st, walls, HondonadaBuilder.WEST_RAMP, "ShortcutGateWest")
	_stairs(holder, st, walls, HondonadaBuilder.EAST_RAMP, "ShortcutGateEast")
	holder.add_child(LugaresGeom.to_mesh(st, "StairsMesh"))


## Una escalera: peldaños visuales sobre la rampa del terreno (el suelo ya es la
## rampa: sale de `height_at`), parapetos con colisión a los lados y la reja
## abajo. La rampa del suelo es la que se pisa.
func _stairs(holder: Node3D, st: SurfaceTool, walls: StaticBody3D, ramp: Array[Vector2], gate_name: String) -> void:
	var dirh: Vector2 = (ramp[1] - ramp[0]).normalized()
	var gate2: Vector2 = ramp[0] + dirh * 1.0
	var side: Vector3 = Vector3(-dirh.y, 0.0, dirh.x)
	var p0: Vector3 = Vector3(gate2.x, b.height_at(gate2.x, gate2.y), gate2.y)
	var p1: Vector3 = Vector3(ramp[1].x, b.height_at(ramp[1].x, ramp[1].y), ramp[1].y)
	var u: Vector3 = (p1 - p0).normalized()
	var length: float = p0.distance_to(p1)
	var yaw_up: float = atan2(dirh.x, dirh.y)
	var stone: Color = Color(0.45, 0.42, 0.38)
	# Peldaños: losas de 0.95 m con su borde alto a ras del suelo.
	var run: float = gate2.distance_to(ramp[1])
	var steps: int = int(run / 0.95)
	for i: int in steps:
		var c2: Vector2 = gate2 + dirh * (0.5 + 0.95 * i)
		var top: float = b.height_at(c2.x + dirh.x * 0.45, c2.y + dirh.y * 0.45) + 0.06
		var tone: float = 1.0 - 0.07 * float(i % 2)
		LugaresGeom.box_at(st, Vector3(c2.x, top - 0.4, c2.y), Vector3(4.4, 0.8, 0.95), Color(stone.r * tone, stone.g * tone, stone.b * tone), yaw_up)
	# Parapetos: muros a cada lado, con colisión (así no se rodea la reja ni se cae de la rampa).
	var basis: Basis = Basis.looking_at(u, Vector3.UP)
	for s: float in [-1.0, 1.0]:
		var xf: Transform3D = Transform3D(basis, (p0 + p1) * 0.5 + side * s * 2.65 + Vector3.UP * 0.5)
		LugaresGeom.box(st, xf, Vector3(0.5, 3.0, length), stone.darkened(0.2))
		var cs: CollisionShape3D = CollisionShape3D.new()
		var shape: BoxShape3D = BoxShape3D.new()
		shape.size = Vector3(0.5, 3.0, length)
		cs.shape = shape
		cs.transform = xf
		walls.add_child(cs)
	holder.add_child(_shortcut_gate(gate_name, p0, -dirh))


## La reja del pie de la escalera. `valley_dir` = hacia el lado del valle (abajo).
## Su +Z local mira al valle; el Area3D "ValleyTrigger" está de ese lado.
func _shortcut_gate(gate_name: String, at: Vector3, valley_dir: Vector2) -> ShortcutGate:
	var gate: ShortcutGate = ShortcutGate.new()
	gate.name = gate_name
	gate.transform = Transform3D(Basis(Vector3.UP, atan2(valley_dir.x, valley_dir.y)), at)
	var st: SurfaceTool = LugaresGeom.new_surface()
	var iron: Color = Color(0.13, 0.11, 0.1)
	for k: int in 8:
		LugaresGeom.box_at(st, Vector3(-2.1 + k * 0.6, 1.4, 0.0), Vector3(0.14, 3.4, 0.14), iron)
	for y: float in [0.5, 1.7, 2.9]:
		LugaresGeom.box_at(st, Vector3(0.0, y, 0.0), Vector3(4.9, 0.14, 0.18), iron.lightened(0.05))
	gate.add_child(LugaresGeom.to_mesh(st, "GateMesh"))
	var cs: CollisionShape3D = CollisionShape3D.new()
	cs.name = "Collision"
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = Vector3(4.9, 3.4, 0.4)
	cs.shape = shape
	cs.position = Vector3(0.0, 1.4, 0.0)
	gate.add_child(cs)
	# Solo del lado del valle (z local de 0 a 3.2 m).
	var area: Area3D = Area3D.new()
	area.name = "ValleyTrigger"
	var acs: CollisionShape3D = CollisionShape3D.new()
	var ashape: BoxShape3D = BoxShape3D.new()
	ashape.size = Vector3(4.6, 2.6, 3.2)
	acs.shape = ashape
	acs.position = Vector3(0.0, 1.3, 1.6)
	area.add_child(acs)
	gate.add_child(area)
	return gate
