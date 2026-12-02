class_name PaisajeBuilder
extends Node3D
## Arma la "prueba de paisaje" POR CÓDIGO al entrar a la zona: terreno con
## relieve, montañas lejanas, agua, árboles, aldea en ruinas, castillo,
## antorchas, brasas, cielo y luz. Es la maqueta del paisaje portada al juego
## (ver docs/mundo-paisaje.md).
##
## El terreno sale de UNA fórmula (height_at) y de ahí salen la malla que ves
## y la colisión que pisas, así que coinciden siempre.
## Analogía web: un componente que genera su propio <canvas> desde una función
## en vez de cargar una imagen.

const STEP: float = 2.0
const X0: float = -260.0
const X1: float = 260.0
const Z0: float = -420.0
const Z1: float = 40.0
const TREE_COUNT: int = 600
const TERRAIN_SHADER: Shader = preload("res://world/zones/paisaje/terrain.gdshader")
const TORCH_SHEET: Texture2D = preload("res://assets/fx/torch.png")

var _noise: FastNoiseLite = FastNoiseLite.new()
var _noise2: FastNoiseLite = FastNoiseLite.new()
var _terrain_mat: ShaderMaterial
var _torch_list: Array[Vector4] = []
var _torch_frames: SpriteFrames


func _init() -> void:
	# En _init (no en _ready) para poder preguntar alturas desde fuera siempre.
	_noise.seed = 7
	_noise.frequency = 0.012
	_noise2.seed = 3
	_noise2.frequency = 0.08


func _ready() -> void:
	_env()
	_terrain()
	_collision()
	_mountains()
	_water()
	_trees()
	_village()
	_castle()
	_torches()
	_embers()
	var torches: PackedVector4Array = PackedVector4Array(_torch_list)
	_terrain_mat.set_shader_parameter("torches", torches)
	_terrain_mat.set_shader_parameter("torch_count", torches.size())


## x del centro del camino a esa z.
func path_x(z: float) -> float:
	return 14.0 * sin(z * 0.025) + 6.0 * sin(z * 0.061)


## Altura del terreno en (x, z): loma donde empiezas (z ~ 0), baja a un valle
## (z -90..-210), sube a colinas al norte.
func height_at(x: float, z: float) -> float:
	var y: float = 22.0
	y -= 30.0 * smoothstep(-20.0, -110.0, z)
	y += 38.0 * smoothstep(-200.0, -320.0, z)
	y += 45.0 * smoothstep(80.0, 190.0, absf(x))  # paredes del valle
	y += 12.0 * _noise.get_noise_2d(x, z) * (0.25 + 0.75 * smoothstep(-15.0, -80.0, z))
	y += 1.0 * _noise2.get_noise_2d(x, z)
	var d: float = absf(x - path_x(z))
	if z < 30.0:
		y -= 0.6 * (1.0 - smoothstep(2.0, 4.0, d))
	return y


func _add_box(pos: Vector3, size: Vector3, col: Color, emissive: bool = false) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	var bm: BoxMesh = BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 1.0
	if emissive:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = 2.5
	mi.material_override = m
	add_child(mi)
	return mi


# --- Cielo y luz -------------------------------------------------------------

func _env() -> void:
	var sky_mat: ProceduralSkyMaterial = ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.22, 0.16, 0.32)
	sky_mat.sky_horizon_color = Color(0.98, 0.52, 0.18)
	sky_mat.sky_curve = 0.12
	sky_mat.ground_horizon_color = Color(0.55, 0.3, 0.18)
	sky_mat.ground_bottom_color = Color(0.1, 0.08, 0.1)
	sky_mat.sun_angle_max = 8.0
	sky_mat.sun_curve = 0.05
	var sky: Sky = Sky.new()
	sky.sky_material = sky_mat
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 1.1
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color(0.85, 0.45, 0.25)
	env.fog_depth_begin = 90.0
	env.fog_depth_end = 1100.0
	env.fog_depth_curve = 1.2
	env.fog_aerial_perspective = 0.3
	env.fog_sky_affect = 0.2
	var we: WorldEnvironment = WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.62, 0.35)
	sun.light_energy = 1.0
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 120.0
	sun.rotation_degrees = Vector3(-14, 125, 0)  # sol bajo, al frente-derecha
	add_child(sun)


# --- Terreno -----------------------------------------------------------------

func _hexs(a: Array) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	for hx: String in a:
		var c: Color = Color(hx)
		out.append(Vector3(c.r, c.g, c.b))
	return out


## Patrón de 32x32 px (= 2 m de suelo) con 4 niveles de gris; el shader los
## convierte en la rampa de colores del material.
func _pattern(kind: String) -> ImageTexture:
	var img: Image = Image.create(32, 32, false, Image.FORMAT_RGB8)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = kind.hash()
	var v: Callable = func(i: int) -> Color: return Color(i / 3.0, i / 3.0, i / 3.0)
	for y: int in 32:
		for x: int in 32:
			img.set_pixel(x, y, v.call(1))
	match kind:
		"grass":
			for k: int in 70:
				var x: int = rng.randi() % 32
				var y: int = rng.randi() % 32
				var hgt: int = 1 + rng.randi() % 3
				for j: int in hgt:
					img.set_pixel(x, (y - j + 32) % 32, v.call(2))
				img.set_pixel(x, (y - hgt + 32) % 32, v.call(3))
			for k: int in 40:
				img.set_pixel(rng.randi() % 32, rng.randi() % 32, v.call(0))
		"path":
			for y: int in 32:
				for x: int in 32:
					img.set_pixel(x, y, v.call(0))
			for k: int in 40:
				var cx: int = rng.randi() % 32
				var cy: int = rng.randi() % 32
				var rx: int = 2 + rng.randi() % 3
				var ry: int = 1 + rng.randi() % 2
				for dy: int in range(-ry, ry + 1):
					for dx: int in range(-rx, rx + 1):
						if float(dx * dx) / (rx * rx + 0.5) + float(dy * dy) / (ry * ry + 0.5) <= 1.0:
							var c: int = 1
							if dy == -ry and dx <= 0:
								c = 2
							if dy == ry:
								c = 0
							img.set_pixel((cx + dx + 32) % 32, (cy + dy + 32) % 32, v.call(c))
		"rock":
			for y: int in 32:
				var band: int = 1 if (y / 5) % 2 == 0 else 2
				for x: int in 32:
					img.set_pixel(x, y, v.call(band))
				if y % 5 == 0:
					for x: int in 32:
						img.set_pixel(x, y, v.call(0))
			for k: int in 8:
				var x: int = rng.randi() % 32
				var y: int = rng.randi() % 32
				for j: int in 4:
					img.set_pixel((x + j / 2) % 32, (y + j) % 32, v.call(0))
				img.set_pixel(x, (y + 31) % 32, v.call(3))
		"ash":
			for k: int in 90:
				img.set_pixel(rng.randi() % 32, rng.randi() % 32, v.call(2))
			for k: int in 25:
				img.set_pixel(rng.randi() % 32, rng.randi() % 32, v.call(0))
			for k: int in 12:
				img.set_pixel(rng.randi() % 32, rng.randi() % 32, v.call(3))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _grid_size() -> Vector2i:
	return Vector2i(int((X1 - X0) / STEP) + 1, int((Z1 - Z0) / STEP) + 1)


## Alturas de la cuadrícula de 2 m, fila por fila (z) y de izquierda a derecha (x).
func _grid_heights() -> PackedFloat32Array:
	var size: Vector2i = _grid_size()
	var heights: PackedFloat32Array = PackedFloat32Array()
	heights.resize(size.x * size.y)
	for iz: int in size.y:
		for ix: int in size.x:
			heights[iz * size.x + ix] = height_at(X0 + ix * STEP, Z0 + iz * STEP)
	return heights


var _heights: PackedFloat32Array


func _terrain() -> void:
	var size: Vector2i = _grid_size()
	_heights = _grid_heights()
	var verts: PackedVector3Array = PackedVector3Array()
	var norms: PackedVector3Array = PackedVector3Array()
	var idx: PackedInt32Array = PackedInt32Array()
	verts.resize(size.x * size.y)
	norms.resize(size.x * size.y)
	for iz: int in size.y:
		for ix: int in size.x:
			var i: int = iz * size.x + ix
			verts[i] = Vector3(X0 + ix * STEP, _heights[i], Z0 + iz * STEP)
			# Normal suave: pendiente por diferencias finitas entre vecinos.
			var xa: int = maxi(ix - 1, 0)
			var xb: int = mini(ix + 1, size.x - 1)
			var za: int = maxi(iz - 1, 0)
			var zb: int = mini(iz + 1, size.y - 1)
			var sx: float = (_heights[iz * size.x + xb] - _heights[iz * size.x + xa]) / ((xb - xa) * STEP)
			var sz: float = (_heights[zb * size.x + ix] - _heights[za * size.x + ix]) / ((zb - za) * STEP)
			norms[i] = Vector3(-sx, 1.0, -sz).normalized()
	for iz: int in size.y - 1:
		for ix: int in size.x - 1:
			var a: int = iz * size.x + ix
			var b: int = a + 1
			var c: int = a + size.x
			var d: int = c + 1
			idx.append_array([a, b, c, b, d, c])
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = "Terrain"
	mi.mesh = mesh
	var m: ShaderMaterial = ShaderMaterial.new()
	m.shader = TERRAIN_SHADER
	m.set_shader_parameter("pat_grass", _pattern("grass"))
	m.set_shader_parameter("pat_path", _pattern("path"))
	m.set_shader_parameter("pat_rock", _pattern("rock"))
	m.set_shader_parameter("pat_ash", _pattern("ash"))
	var ni: Image = Image.create(64, 64, false, Image.FORMAT_RGB8)
	for y: int in 64:
		for x: int in 64:
			var nv: float = 0.5 + 0.5 * _noise.get_noise_2d(x * 6.0, y * 6.0)
			ni.set_pixel(x, y, Color(nv, nv, nv))
	m.set_shader_parameter("ash_noise", ImageTexture.create_from_image(ni))
	m.set_shader_parameter("ramp_grass", _hexs(["#1c1a22", "#2c2c26", "#45452c", "#6a6236", "#a08850"]))
	m.set_shader_parameter("ramp_path", _hexs(["#24181c", "#45302a", "#6a4c36", "#93683f", "#c99a5e"]))
	m.set_shader_parameter("ramp_rock", _hexs(["#17121c", "#2a2030", "#45363f", "#66504e", "#8f6e5e"]))
	m.set_shader_parameter("ramp_ash", _hexs(["#221e26", "#3a3439", "#58504f", "#7c736c", "#a89c92"]))
	m.set_shader_parameter("sun_dir", Vector3(0.82, 0.25, -0.57))
	m.set_shader_parameter("ash_amount", 0.0)
	_terrain_mat = m
	mi.material_override = m
	add_child(mi)


## Colisión: un HeightMapShape3D con las MISMAS alturas que la malla. El shape
## es de 1 m por muestra y centrado en su origen, así que lo escalamos x2 en
## x/z (nuestra cuadrícula es de 2 m) y lo centramos en medio del terreno.
func _collision() -> void:
	var size: Vector2i = _grid_size()
	var body: StaticBody3D = StaticBody3D.new()
	body.name = "TerrainBody"
	var shape: HeightMapShape3D = HeightMapShape3D.new()
	shape.map_width = size.x
	shape.map_depth = size.y
	shape.map_data = _heights
	var cs: CollisionShape3D = CollisionShape3D.new()
	cs.shape = shape
	cs.scale = Vector3(STEP, 1.0, STEP)
	cs.position = Vector3((X0 + X1) * 0.5, 0.0, (Z0 + Z1) * 0.5)
	body.add_child(cs)
	# Cuatro paredes invisibles en los bordes para no caerse del mundo.
	var cx: float = (X0 + X1) * 0.5
	var cz: float = (Z0 + Z1) * 0.5
	var wx: float = X1 - X0
	var wz: float = Z1 - Z0
	var t: float = 2.0
	var tall: float = 400.0
	for w: Array in [
		[Vector3(cx, 0.0, Z0 - t * 0.5), Vector3(wx + 2.0 * t, tall, t)],
		[Vector3(cx, 0.0, Z1 + t * 0.5), Vector3(wx + 2.0 * t, tall, t)],
		[Vector3(X0 - t * 0.5, 0.0, cz), Vector3(t, tall, wz)],
		[Vector3(X1 + t * 0.5, 0.0, cz), Vector3(t, tall, wz)],
	]:
		var wall: CollisionShape3D = CollisionShape3D.new()
		var box: BoxShape3D = BoxShape3D.new()
		box.size = w[1]
		wall.shape = box
		wall.position = w[0]
		body.add_child(wall)
	add_child(body)


# --- Fondo y decorado ----------------------------------------------------------

## Anillo lejano de montañas (fondo barato: pocos triángulos; la niebla las
## pinta de violeta).
func _mountains() -> void:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n: int = 40
	for i: int in n:
		var a0: float = TAU * i / n
		var a1: float = TAU * (i + 1) / n
		var r: float = 650.0
		var w: float = TAU / n * 1.6
		var p0: Vector3 = Vector3(sin(a0 - w) * r, -20, -cos(a0 - w) * r - 150)
		var p1: Vector3 = Vector3(sin(a1 + w) * r, -20, -cos(a1 + w) * r - 150)
		var hh: float = 90.0 + 70.0 * _noise.get_noise_1d(i * 9.0) + 40.0 * absf(sin(i * 1.7))
		var top: Vector3 = Vector3(sin((a0 + a1) * 0.5) * (r + 20), hh, -cos((a0 + a1) * 0.5) * (r + 20) - 150)
		var col: Color = Color(0.16, 0.13, 0.2)
		var nn: Vector3 = (p1 - p0).cross(top - p0).normalized()
		for p: Vector3 in [p0, top, p1]:
			st.set_color(col)
			st.set_normal(-nn)
			st.add_vertex(p)
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = st.commit()
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _water() -> void:
	var mi: MeshInstance3D = MeshInstance3D.new()
	var pm: PlaneMesh = PlaneMesh.new()
	pm.size = Vector2(120, 60)
	mi.mesh = pm
	mi.position = Vector3(10, -6.5, -150)
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_color = Color(0.12, 0.16, 0.24)
	m.metallic = 0.6
	m.roughness = 0.15
	mi.material_override = m
	add_child(mi)


func _tree_texture(dead: bool) -> ImageTexture:
	var w: int = 12
	var hh: int = 28
	var img: Image = Image.create(w, hh, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var dark: Color = Color(0.10, 0.12, 0.10)
	var mid: Color = Color(0.17, 0.2, 0.14)
	var lit: Color = Color(0.55, 0.32, 0.16)
	if dead:
		for y: int in range(4, hh):
			img.set_pixel(5, y, Color(0.15, 0.12, 0.11))
			img.set_pixel(6, y, Color(0.22, 0.17, 0.14))
		for y: int in [8, 13, 18]:
			for k: int in 3:
				img.set_pixel(3 - k / 2 + k, y - k, Color(0.15, 0.12, 0.11))
				img.set_pixel(7 + k, y - k, Color(0.2, 0.15, 0.12))
	else:
		for y: int in hh - 3:
			var half: int = int(float(y % 8 + y / 3) * 0.45) + 1
			half = mini(half, 5)
			for x: int in range(6 - half, 6 + half):
				var c: Color = mid if x < 6 else dark
				if x == 6 + half - 1 and y % 3 != 0:
					c = lit
				img.set_pixel(x, y, c)
		for y: int in range(hh - 3, hh):
			img.set_pixel(5, y, Color(0.2, 0.13, 0.1))
			img.set_pixel(6, y, Color(0.2, 0.13, 0.1))
	return ImageTexture.create_from_image(img)


## Árboles: carteles que giran hacia ti (billboard) dibujados en UNA sola
## llamada por tipo con MultiMesh, en vez de un nodo por árbol.
func _trees() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 11
	var live: Array[Transform3D] = []
	var dead: Array[Transform3D] = []
	while live.size() + dead.size() < TREE_COUNT:
		var x: float = rng.randf_range(-240, 240)
		var z: float = rng.randf_range(-400, 20)
		if absf(x - path_x(z)) < 6.0:
			continue
		if _noise.get_noise_2d(x * 2.0, z * 2.0) < 0.05:
			continue
		var y: float = height_at(x, z)
		if y < -5.0:
			continue
		var is_dead: bool = rng.randf() < (0.25 + 0.5 * smoothstep(-80.0, -260.0, z))
		var s: float = rng.randf_range(0.28, 0.42)  # metros por pixel del sprite
		var xf: Transform3D = Transform3D(Basis.from_scale(Vector3(12.0 * s, 28.0 * s, 1.0)), Vector3(x, y + 14.0 * s - 0.3, z))
		if is_dead:
			dead.append(xf)
		else:
			live.append(xf)
	_tree_layer(_tree_texture(false), live)
	_tree_layer(_tree_texture(true), dead)


func _tree_layer(tex: Texture2D, xforms: Array[Transform3D]) -> void:
	var qm: QuadMesh = QuadMesh.new()
	qm.size = Vector2.ONE
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_texture = tex
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.5
	m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	m.billboard_keep_scale = true
	qm.material = m
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = qm
	mm.instance_count = xforms.size()
	for i: int in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	# El MultiMesh no sabe lo grande que es: le damos el tamaño del terreno
	# para que no desaparezca al mirar de lado.
	var mi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.custom_aabb = AABB(Vector3(X0, -50, Z0), Vector3(X1 - X0, 200, Z1 - Z0))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _village() -> void:
	# Ruinas de la ciudad fundición en el valle.
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 5
	for i: int in 22:
		var z: float = rng.randf_range(-190, -120)
		var x: float = path_x(z) + rng.randf_range(-45, 45)
		if absf(x - path_x(z)) < 6:
			x += 12
		var y: float = height_at(x, z)
		if y < -6:
			continue
		var w: float = rng.randf_range(5, 9)
		var hh: float = rng.randf_range(4, 9)
		_add_box(Vector3(x, y + hh * 0.5 - 0.5, z), Vector3(w, hh, w * 0.8), Color(0.33, 0.28, 0.27))
		var roof: MeshInstance3D = MeshInstance3D.new()
		var pm: PrismMesh = PrismMesh.new()
		pm.size = Vector3(w + 0.6, 3.0, w * 0.8 + 0.6)
		roof.mesh = pm
		roof.position = Vector3(x, y + hh + 1.0, z)
		var m: StandardMaterial3D = StandardMaterial3D.new()
		m.albedo_color = Color(0.2, 0.13, 0.14)
		roof.material_override = m
		add_child(roof)
		if rng.randf() < 0.6:
			_add_box(Vector3(x, y + hh * 0.55, z + w * 0.41), Vector3(0.9, 1.2, 0.1), Color(1.0, 0.6, 0.2), true)
	# Chimeneas de la fundición
	for i: int in 3:
		var z: float = -205.0 - i * 6
		var x: float = -40.0 + i * 9
		var y: float = height_at(x, z)
		_add_box(Vector3(x, y + 12, z), Vector3(2.5, 24, 2.5), Color(0.25, 0.2, 0.2))


func _castle() -> void:
	var x: float = 55.0
	var z: float = -330.0
	var y: float = height_at(x, z)
	var stone: Color = Color(0.18, 0.15, 0.2)
	_add_box(Vector3(x, y + 15, z), Vector3(34, 30, 20), stone)
	_add_box(Vector3(x - 8, y + 40, z), Vector3(9, 50, 9), stone)
	_add_box(Vector3(x + 12, y + 30, z + 4), Vector3(7, 34, 7), stone)
	var sp: MeshInstance3D = MeshInstance3D.new()
	var cm: CylinderMesh = CylinderMesh.new()
	cm.top_radius = 0.0
	cm.bottom_radius = 5.5
	cm.height = 22
	cm.radial_segments = 4
	sp.mesh = cm
	sp.position = Vector3(x - 8, y + 76, z)
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_color = stone
	sp.material_override = m
	add_child(sp)
	for k: int in 6:
		_add_box(Vector3(x - 14 + k * 5, y + 18 + (k % 2) * 6, z + 10.1), Vector3(1.2, 2.0, 0.2), Color(1.0, 0.55, 0.2), true)


# --- Antorchas y brasas --------------------------------------------------------

## Llama animada de pixelfx (MIT): 60 cuadros de 72x120 en 10 columnas, 30 fps.
func _torch_sprite_frames() -> SpriteFrames:
	var frames: SpriteFrames = SpriteFrames.new()
	frames.set_animation_speed(&"default", 30.0)
	frames.set_animation_loop(&"default", true)
	for i: int in 60:
		var at: AtlasTexture = AtlasTexture.new()
		at.atlas = TORCH_SHEET
		at.region = Rect2((i % 10) * 72, (i / 10) * 120, 72, 120)
		frames.add_frame(&"default", at)
	return frames


func _torches() -> void:
	_torch_frames = _torch_sprite_frames()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 21
	for i: int in 6:
		var z: float = -6.0 - i * 16.0
		var side: float = 1.0 if i % 2 == 0 else -1.0
		var x: float = path_x(z) + side * 3.6
		var y: float = height_at(x, z)
		_add_box(Vector3(x, y + 1.0, z), Vector3(0.25, 2.0, 0.25), Color(0.18, 0.12, 0.1))
		var flame: AnimatedSprite3D = AnimatedSprite3D.new()
		flame.sprite_frames = _torch_frames
		flame.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		flame.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		flame.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
		flame.pixel_size = 0.02  # 120 px = 2.4 m
		flame.offset = Vector2(0, 120.0 / 2.0 - 94.0)  # pivote (36,94) en el poste
		flame.position = Vector3(x, y + 2.0, z)
		flame.frame = rng.randi() % 60  # que no parpadeen todas a la vez
		flame.play(&"default")
		add_child(flame)
		var l: OmniLight3D = OmniLight3D.new()
		l.light_color = Color(1.0, 0.55, 0.25)
		l.light_energy = 2.0
		l.omni_range = 9.0
		l.position = Vector3(x, y + 2.6, z)
		add_child(l)
		_torch_list.append(Vector4(x, y + 1.0, z, 7.0))


func _embers() -> void:
	var p: CPUParticles3D = CPUParticles3D.new()
	p.amount = 160
	p.lifetime = 6.0
	p.preprocess = 6.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(30, 8, 30)
	p.direction = Vector3(0.3, 1, 0)
	p.spread = 30.0
	p.gravity = Vector3(0, 0.15, 0)
	p.initial_velocity_min = 0.3
	p.initial_velocity_max = 1.0
	var qm: QuadMesh = QuadMesh.new()
	qm.size = Vector2(0.18, 0.18)
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.albedo_color = Color(1.0, 0.55, 0.2)
	qm.material = m
	p.mesh = qm
	p.position = Vector3(0, height_at(0, -20) + 4, -20)
	add_child(p)
