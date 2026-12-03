class_name HondonadaBuilder
extends PaisajeBuilder
## Arma la Hondonada (plano nuevo) POR CÓDIGO, con la misma técnica que la
## prueba de paisaje: el terreno sale de UNA fórmula (`height_at`) y de ella
## salen la malla que ves y la colisión que pisas.
##
## Hereda de PaisajeBuilder para reutilizar sus patrones de suelo, los árboles
## billboard (MultiMesh) y las cajas; lo demás (relieve, caminos, muro,
## Ciudadela) es propio. Ver docs/mundo-hondonada.md.
## Analogía web: una clase que extiende a otra y sobrescribe solo lo que cambia.
##
## Coordenadas: X = este (+) / oeste (-); Z negativo = norte. Todo en metros.

const TERRAIN_SHADER_PLANO: Shader = preload("res://world/zones/hondonada_plano/hondonada_terrain.gdshader")
const CITADEL_SHADER: Shader = preload("res://world/zones/hondonada_plano/citadel.gdshader")

## Límites del terreno (más allá hay paredes invisibles).
const GX0: float = -140.0
const GX1: float = 140.0
const GZ0: float = -300.0
const GZ1: float = 40.0

## Elipses del plano: (centro x, centro z, radio x, radio z).
const LOMA: Vector4 = Vector4(0.0, -12.0, 78.0, 33.0)
const OTERO: Vector4 = Vector4(12.0, -159.0, 28.0, 21.0)
const BOSQUE: Vector4 = Vector4(-69.0, -174.0, 45.0, 57.0)
const FUNDICION: Vector4 = Vector4(78.0, -201.0, 36.0, 27.0)
const ESTANQUE: Vector4 = Vector4(-39.0, -90.0, 28.0, 16.0)
const PUEBLO: Vector4 = Vector4(21.0, -90.0, 20.0, 14.0)

const LOMA_HEIGHT: float = 12.0
const OTERO_HEIGHT: float = 10.0
const FUNDICION_HEIGHT: float = 4.0
const POND_DEPTH: float = 1.5
## Desde esta |X| empiezan los acantilados de las paredes del valle.
const CLIFF_START: float = 105.0
## Medio ancho del camino (el camino mide ~4 m).
const PATH_HALF_WIDTH: float = 2.0

## Camino principal en zigzag y sus dos ramas, en el orden en que se recorren.
const MAIN_PATH: Array[Vector2] = [
	Vector2(0, 9), Vector2(0, -12), Vector2(-24, -30), Vector2(18, -45),
	Vector2(-6, -63), Vector2(6, -90), Vector2(18, -120), Vector2(-15, -144),
	Vector2(-12, -180), Vector2(0, -222), Vector2(0, -249),
]
const FOREST_BRANCH: Array[Vector2] = [Vector2(6, -90), Vector2(-39, -132), Vector2(-63, -159)]
## La rama a la Fundición cruza el Escorial por un tajo con forma de codo.
const FOUNDRY_BRANCH: Array[Vector2] = [
	Vector2(18, -120), Vector2(54, -159), Vector2(58, -163), Vector2(58, -171),
	Vector2(68, -171), Vector2(68, -182), Vector2(72, -188),
]
## El Escorial: cresta de escoria que tapa la nave de la Fundición desde la Loma.
## Corre de x ~50 al acantilado este, centrada en z = RIDGE_Z. Dos tajos la cruzan:
## el del camino (en codo: no se ve a través) y el del atajo este (recto).
const RIDGE_HEIGHT: float = 22.0
const RIDGE_Z: float = -172.5
const RIDGE_X0: float = 52.0
const RIDGE_CUT_ROAD: Array[Vector2] = [Vector2(58, -156), Vector2(58, -171), Vector2(68, -171), Vector2(68, -190)]
const RIDGE_CUT_EAST: Array[Vector2] = [Vector2(96, -154), Vector2(96, -192)]

## --- mundo.4: lugares ---
## La Plaza: (x, z, radio). Explanada plana a 0 m con suelo de losas.
const PLAZA: Vector3 = Vector3(18.0, -108.0, 10.0)
## Atajos: senderos que llegan al pie de una escalera. Cada escalera ("rampa")
## va de su pie (en el valle) a su cima (sobre la Loma).
## El oeste da un rodeo para no cruzar el estanque.
const WEST_SHORTCUT: Array[Vector2] = [
	Vector2(-12, -180), Vector2(-33, -132), Vector2(-14, -112), Vector2(-6, -92),
	Vector2(-12, -72), Vector2(-24, -62),
]
const EAST_SHORTCUT: Array[Vector2] = [
	Vector2(88, -192), Vector2(96, -184), Vector2(96, -158), Vector2(66, -108), Vector2(44, -62),
]
const WEST_RAMP: Array[Vector2] = [Vector2(-24, -62), Vector2(-24, -38)]
const EAST_RAMP: Array[Vector2] = [Vector2(44, -62), Vector2(36, -38)]
## Medio ancho plano de una escalera (más allá, el suelo cae en 2 m).
const RAMP_HALF_WIDTH: float = 2.2
## Medio ancho de un sendero de atajo (más angosto que el camino principal).
const SHORTCUT_HALF_WIDTH: float = 1.0
## Parte del camino principal que baja de la Loma (para dejarla caminable).
const DESCENT_PATH: Array[Vector2] = [
	Vector2(0, -12), Vector2(-24, -30), Vector2(18, -45), Vector2(-6, -63), Vector2(6, -90),
]
## Z donde la Loma cae como un escalón (fuera del camino y de las escaleras).
const LOMA_STEP_Z: float = -45.5

## Muro de ceniza: franja en Z y semiancho en X.
const WALL_Z_NORTH: float = -275.0
const WALL_Z_SOUTH: float = -250.0
const WALL_HALF_WIDTH: float = 112.0  # un poco más que 100 para sellar contra los acantilados
const WALL_HEIGHT: float = 33.0

## La Ciudadela: muy lejos al norte, sobre una colina lejana.
const CITADEL_POS: Vector3 = Vector3(0.0, 60.0, -1000.0)
## Escala de la Ciudadela (sus medidas de abajo son "locales"; esto la agranda).
const CITADEL_SCALE: float = 1.25

var _path_segments: Array[Vector4] = []  # (x1, z1, x2, z2) de todos los tramos
var _shortcut_segments: Array[Vector4] = []  # lo mismo, de los senderos de atajo
var _ash_wall: AshWall


func _init() -> void:
	super()  # el _init de PaisajeBuilder deja listos los ruidos
	for line: Array[Vector2] in [MAIN_PATH, FOREST_BRANCH, FOUNDRY_BRANCH]:
		for i: int in line.size() - 1:
			_path_segments.append(Vector4(line[i].x, line[i].y, line[i + 1].x, line[i + 1].y))
	for line: Array[Vector2] in [WEST_SHORTCUT, EAST_SHORTCUT]:
		for i: int in line.size() - 1:
			_shortcut_segments.append(Vector4(line[i].x, line[i].y, line[i + 1].x, line[i + 1].y))


func _ready() -> void:
	_env()
	_terrain()
	_collision()
	_snap_siblings()
	_water()
	_trees()
	_mine_mouth()
	_ash_wall_build()
	_citadel()
	# mundo.4: pueblo, Fundición, campanario, piedras-ancla y atajos.
	LugaresBuilder.new(self).build()


# --- Fórmulas del relieve -------------------------------------------------------

## Distancia normalizada a una elipse: <1 dentro, 1 en el borde.
static func ell(x: float, z: float, e: Vector4) -> float:
	var dx: float = (x - e.x) / e.z
	var dz: float = (z - e.y) / e.w
	return sqrt(dx * dx + dz * dz)


## Distancia (m) de un punto a una polilínea (lista de puntos unidos en orden).
## Para cada tramo busca el punto más cercano del segmento y se queda con el menor.
static func polyline_distance(p: Vector2, pts: Array[Vector2]) -> float:
	var best: float = INF
	for i: int in pts.size() - 1:
		var a: Vector2 = pts[i]
		var ab: Vector2 = pts[i + 1] - a
		var t: float = clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		best = minf(best, p.distance_to(a + ab * t))
	return best


## Distancia al camino más cercano (principal o ramas). Usa la lista ya hecha.
func path_distance(x: float, z: float) -> float:
	var best: float = INF
	var p: Vector2 = Vector2(x, z)
	for s: Vector4 in _path_segments:
		var a: Vector2 = Vector2(s.x, s.y)
		var ab: Vector2 = Vector2(s.z, s.w) - a
		var t: float = clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		best = minf(best, p.distance_to(a + ab * t))
	return best


## Distancia (m) al sendero de atajo más cercano.
func shortcut_distance(x: float, z: float) -> float:
	var best: float = INF
	var p: Vector2 = Vector2(x, z)
	for s: Vector4 in _shortcut_segments:
		var a: Vector2 = Vector2(s.x, s.y)
		var ab: Vector2 = Vector2(s.z, s.w) - a
		var t: float = clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		best = minf(best, p.distance_to(a + ab * t))
	return best


## Qué parte (0..1) de la altura de la Loma queda en la cara SUR de la Loma.
## Junto al camino principal baja suave (el viejo `smoothstep(-80, -40, z)`);
## en el resto es un escalón empinado; y las dos escaleras de los atajos son
## rampas que suben ese escalón.
func _loma_south(x: float, z: float) -> float:
	var smooth_down: float = smoothstep(-80.0, -40.0, z)
	var steep: float = smoothstep(LOMA_STEP_Z - 2.5, LOMA_STEP_Z + 2.5, z)
	var near_path: float = 1.0 - smoothstep(7.0, 16.0, polyline_distance(Vector2(x, z), DESCENT_PATH))
	var f: float = lerpf(steep, smooth_down, near_path)
	for ramp: Array[Vector2] in [WEST_RAMP, EAST_RAMP]:
		var a: Vector2 = ramp[0]
		var ab: Vector2 = ramp[1] - a
		var t: float = clampf((Vector2(x, z) - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		var d: float = Vector2(x, z).distance_to(a + ab * t)
		f = lerpf(f, t, 1.0 - smoothstep(RAMP_HALF_WIDTH, RAMP_HALF_WIDTH + 2.0, d))
	return f


## Altura del suelo en (x, z). El fondo del valle es ~0.
func height_at(x: float, z: float) -> float:
	var ax: float = absf(x)
	# Loma: meseta a +12 m que baja hacia el pueblo entre Z -40 y Z -80.
	var dz_sur: float = maxf(0.0, z - LOMA.y) / LOMA.w
	var dx_loma: float = ax / LOMA.z
	var d_loma: float = sqrt(dx_loma * dx_loma + dz_sur * dz_sur)
	# Los flancos este y oeste caen en un escalón empinado (no se pueden subir).
	var y: float = LOMA_HEIGHT * (1.0 - smoothstep(0.78, 0.86, d_loma)) * _loma_south(x, z)
	# El Otero: loma de laderas suaves.
	y += OTERO_HEIGHT * (1.0 - smoothstep(0.4, 1.35, ell(x, z, OTERO)))
	# Cuesta arriba al norte: de 0 a +6.
	y += 6.0 * smoothstep(-165.0, -250.0, z)
	# Bosque quemado: suelo irregular entre +1 y +3.
	var f: float = 1.0 - smoothstep(0.75, 1.2, ell(x, z, BOSQUE))
	y += f * (2.0 + 1.2 * _noise2.get_noise_2d(x, z))
	# Ondulación suave del valle (el pueblo queda plano).
	var calm: float = 1.0 - smoothstep(0.8, 1.4, ell(x, z, PUEBLO))
	var on_loma: float = smoothstep(8.0, 12.0, y)
	y += 0.5 * _noise.get_noise_2d(x, z) * (1.0 - calm) * (1.0 - on_loma)
	# Fundición: explanada plana a +4 m.
	var w_fun: float = 1.0 - smoothstep(0.85, 1.4, ell(x, z, FUNDICION))
	y = lerpf(y, FUNDICION_HEIGHT, w_fun)
	# Estanque de escoria: hundido 1.5 m.
	y -= POND_DEPTH * (1.0 - smoothstep(0.55, 1.0, ell(x, z, ESTANQUE)))
	# Caminos: hundidos ~0.45 m.
	y -= 0.45 * (1.0 - smoothstep(1.3, 3.0, path_distance(x, z)))
	# La Plaza: explanada plana a 0 m (su borde se funde en 4 m).
	var wp: float = 1.0 - smoothstep(PLAZA.z, PLAZA.z + 4.0, Vector2(x, z).distance_to(Vector2(PLAZA.x, PLAZA.y)))
	y = lerpf(y, 0.0, wp)
	# El Escorial: cresta de escoria empinada (no se sube) con dos tajos.
	var rz: float = 1.0 - smoothstep(5.0, 9.0, absf(z - RIDGE_Z))
	if rz > 0.0:
		var rx: float = smoothstep(RIDGE_X0 - 4.0, RIDGE_X0 + 4.0, x)
		var p2: Vector2 = Vector2(x, z)
		var cut: float = minf(polyline_distance(p2, RIDGE_CUT_ROAD), polyline_distance(p2, RIDGE_CUT_EAST))
		y += RIDGE_HEIGHT * rx * rz * smoothstep(2.4, 4.4, cut)
	# Paredes del valle: acantilados que no se pueden escalar.
	y += 45.0 * smoothstep(CLIFF_START, CLIFF_START + 15.0, ax)
	y += 25.0 * smoothstep(CLIFF_START + 15.0, CLIFF_START + 30.0, ax)
	return y


# --- Cielo y luz ---------------------------------------------------------------

func _env() -> void:
	var sky_mat: ProceduralSkyMaterial = ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.2, 0.15, 0.3)
	sky_mat.sky_horizon_color = Color(0.78, 0.5, 0.36)
	sky_mat.sky_curve = 0.14
	sky_mat.ground_horizon_color = Color(0.5, 0.34, 0.28)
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
	# Niebla de ceniza: gris cálido, que se espesa con la distancia.
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color(0.7, 0.47, 0.36)
	env.fog_depth_begin = 70.0
	env.fog_depth_end = 700.0
	env.fog_depth_curve = 1.3
	env.fog_aerial_perspective = 0.3
	env.fog_sky_affect = 0.15
	var we: WorldEnvironment = WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.66, 0.4)
	sun.light_energy = 1.0
	sun.shadow_enabled = false  # barato: el suelo ya trae su luz por bandas
	sun.rotation_degrees = Vector3(-14, 125, 0)
	add_child(sun)


# --- Terreno y colisión --------------------------------------------------------

func _grid() -> Vector2i:
	return Vector2i(int((GX1 - GX0) / STEP) + 1, int((GZ1 - GZ0) / STEP) + 1)


## Parche de 32x32 de suelo de escoria (fundición y estanque): placas oscuras
## con grietas y alguna brasa (nivel 3).
func _pattern_slag() -> ImageTexture:
	var img: Image = Image.create(32, 32, false, Image.FORMAT_RGB8)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 99
	for y: int in 32:
		for x: int in 32:
			var level: float = 1.0 / 3.0
			if (x + (y / 8) * 5) % 16 == 0 or y % 8 == 0:
				level = 0.0  # juntas entre placas
			img.set_pixel(x, y, Color(level, level, level))
	for k: int in 45:
		img.set_pixel(rng.randi() % 32, rng.randi() % 32, Color(2.0 / 3.0, 2.0 / 3.0, 2.0 / 3.0))
	for k: int in 5:
		img.set_pixel(rng.randi() % 32, rng.randi() % 32, Color(1, 1, 1))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## Parche de 32x32 de losas de piedra de la Plaza: losas de 16 px con juntas
## oscuras y algunas losas más claras o desgastadas.
func _pattern_flagstone() -> ImageTexture:
	var img: Image = Image.create(32, 32, false, Image.FORMAT_RGB8)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 5
	var tone: Array[float] = [1.0 / 3.0, 1.0 / 3.0, 2.0 / 3.0, 1.0 / 3.0]
	for y: int in 32:
		for x: int in 32:
			var cell: int = (x / 16) + 2 * (y / 16)
			var level: float = tone[cell]
			if x % 16 == 0 or y % 16 == 0:
				level = 0.0  # juntas
			img.set_pixel(x, y, Color(level, level, level))
	for k: int in 18:
		var v: float = 2.0 / 3.0 if k % 2 == 0 else 0.0
		img.set_pixel(rng.randi() % 32, rng.randi() % 32, Color(v, v, v))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _terrain() -> void:
	var size: Vector2i = _grid()
	_heights = PackedFloat32Array()
	_heights.resize(size.x * size.y)
	for iz: int in size.y:
		for ix: int in size.x:
			_heights[iz * size.x + ix] = height_at(GX0 + ix * STEP, GZ0 + iz * STEP)
	var verts: PackedVector3Array = PackedVector3Array()
	var norms: PackedVector3Array = PackedVector3Array()
	var idx: PackedInt32Array = PackedInt32Array()
	verts.resize(size.x * size.y)
	norms.resize(size.x * size.y)
	for iz: int in size.y:
		for ix: int in size.x:
			var i: int = iz * size.x + ix
			verts[i] = Vector3(GX0 + ix * STEP, _heights[i], GZ0 + iz * STEP)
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
	mi.material_override = _terrain_material()
	add_child(mi)


## El material del suelo: patrones + rampas de color + datos del camino y las zonas.
func _terrain_material() -> ShaderMaterial:
	var m: ShaderMaterial = ShaderMaterial.new()
	m.shader = TERRAIN_SHADER_PLANO
	m.set_shader_parameter("pat_grass", _pattern("grass"))
	m.set_shader_parameter("pat_path", _pattern("path"))
	m.set_shader_parameter("pat_rock", _pattern("rock"))
	m.set_shader_parameter("pat_ash", _pattern("ash"))
	m.set_shader_parameter("pat_slag", _pattern_slag())
	m.set_shader_parameter("pat_flag", _pattern_flagstone())
	m.set_shader_parameter("ramp_flag", _hexs(["#2a2626", "#463f3d", "#625955", "#827870", "#a39a8e"]))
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
	m.set_shader_parameter("ramp_slag", _hexs(["#0c0a0e", "#1a1519", "#2a2226", "#40302f", "#7a4a34"]))
	m.set_shader_parameter("sun_dir", Vector3(0.82, 0.4, -0.57))
	var segs: PackedVector4Array = PackedVector4Array(_path_segments)
	segs.resize(24)  # el shader espera exactamente 24 (los sobrantes no se usan)
	m.set_shader_parameter("segs", segs)
	m.set_shader_parameter("seg_count", _path_segments.size())
	m.set_shader_parameter("path_half_width", PATH_HALF_WIDTH)
	var sc: PackedVector4Array = PackedVector4Array(_shortcut_segments)
	sc.resize(16)
	m.set_shader_parameter("sc_segs", sc)
	m.set_shader_parameter("sc_count", _shortcut_segments.size())
	m.set_shader_parameter("sc_half_width", SHORTCUT_HALF_WIDTH)
	m.set_shader_parameter("plaza_area", Vector4(PLAZA.x, PLAZA.y, PLAZA.z, PLAZA.z))
	m.set_shader_parameter("forest_area", BOSQUE)
	m.set_shader_parameter("foundry_area", FUNDICION)
	m.set_shader_parameter("pond_area", ESTANQUE)
	return m


## Colisión: un HeightMapShape3D con las MISMAS alturas que la malla (ver
## PaisajeBuilder._collision: shape de 1 m por muestra, escalado x2 en x/z).
func _collision() -> void:
	var size: Vector2i = _grid()
	var body: StaticBody3D = StaticBody3D.new()
	body.name = "TerrainBody"
	var shape: HeightMapShape3D = HeightMapShape3D.new()
	shape.map_width = size.x
	shape.map_depth = size.y
	shape.map_data = _heights
	var cs: CollisionShape3D = CollisionShape3D.new()
	cs.shape = shape
	cs.scale = Vector3(STEP, 1.0, STEP)
	cs.position = Vector3((GX0 + GX1) * 0.5, 0.0, (GZ0 + GZ1) * 0.5)
	body.add_child(cs)
	# Cuatro paredes invisibles en los bordes del mundo.
	var cx: float = (GX0 + GX1) * 0.5
	var cz: float = (GZ0 + GZ1) * 0.5
	var wx: float = GX1 - GX0
	var wz: float = GZ1 - GZ0
	var t: float = 2.0
	var tall: float = 400.0
	for w: Array in [
		[Vector3(cx, 0.0, GZ0 - t * 0.5), Vector3(wx + 2.0 * t, tall, t)],
		[Vector3(cx, 0.0, GZ1 + t * 0.5), Vector3(wx + 2.0 * t, tall, t)],
		[Vector3(GX0 - t * 0.5, 0.0, cz), Vector3(t, tall, wz)],
		[Vector3(GX1 + t * 0.5, 0.0, cz), Vector3(t, tall, wz)],
	]:
		var wall: CollisionShape3D = CollisionShape3D.new()
		var box: BoxShape3D = BoxShape3D.new()
		box.size = w[1]
		wall.shape = box
		wall.position = w[0]
		body.add_child(wall)
	add_child(body)


## Pone sobre el suelo al jugador (PlayerStart) y a los enemigos de la zona. Así
## basta con escribir (x, z) en la escena y la altura sale del terreno. Corre
## antes que el _ready de los enemigos (el Builder es el primer hijo).
func _snap_siblings() -> void:
	var zone: Node = get_parent()
	if zone == null:
		return
	var start: Node3D = zone.get_node_or_null("PlayerStart") as Node3D
	if start:
		start.position.y = height_at(start.position.x, start.position.z) + 0.15
	var enemies: Node = zone.get_node_or_null("Enemies")
	if enemies:
		for e: Node in enemies.get_children():
			var n3: Node3D = e as Node3D
			if n3:
				n3.position.y = height_at(n3.position.x, n3.position.z) + 0.05


# --- Decorado ------------------------------------------------------------------

## Estanque de escoria: agua oscura, gris y aceitosa, un poco bajo el borde.
func _water() -> void:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = "SlagPond"
	var pm: PlaneMesh = PlaneMesh.new()
	pm.size = Vector2(ESTANQUE.z * 2.0 + 4.0, ESTANQUE.w * 2.0 + 4.0)
	mi.mesh = pm
	mi.position = Vector3(ESTANQUE.x, -0.45, ESTANQUE.y)
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_color = Color(0.1, 0.11, 0.12)
	m.metallic = 0.7
	m.roughness = 0.2
	mi.material_override = m
	add_child(mi)


## Árboles muertos: mucho bosque quemado al oeste y algunos sueltos por el valle.
## Reusa los billboards de paisaje (un solo MultiMesh).
func _trees() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 17
	var dead: Array[Transform3D] = []
	var in_forest: int = 0
	var scattered: int = 0
	var tries: int = 0
	while (in_forest < 260 or scattered < 70) and tries < 6000:
		tries += 1
		var in_wood: bool = in_forest < 260
		var x: float
		var z: float
		if in_wood:
			x = BOSQUE.x + rng.randf_range(-BOSQUE.z, BOSQUE.z)
			z = BOSQUE.y + rng.randf_range(-BOSQUE.w, BOSQUE.w)
			if ell(x, z, BOSQUE) > 0.95:
				continue
		else:
			x = rng.randf_range(-100.0, 100.0)
			z = rng.randf_range(-245.0, -95.0)
			if ell(x, z, BOSQUE) < 1.0 or ell(x, z, ESTANQUE) < 1.15 or ell(x, z, FUNDICION) < 1.0:
				continue
		if path_distance(x, z) < 4.5 or shortcut_distance(x, z) < 4.5:
			continue
		# Sin árboles en el pueblo, la Plaza ni la cima del Otero.
		if (x > 20.0 and z < -156.0 and z > -190.0) or ell(x, z, PUEBLO) < 1.6 or Vector2(x, z).distance_to(Vector2(PLAZA.x, PLAZA.y)) < 20.0 or Vector2(x, z).distance_to(Vector2(OTERO.x, OTERO.y)) < 10.0:
			continue
		var s: float = rng.randf_range(0.3, 0.45)  # metros por pixel del sprite
		var y: float = height_at(x, z)
		dead.append(Transform3D(Basis.from_scale(Vector3(12.0 * s, 28.0 * s, 1.0)), Vector3(x, y + 14.0 * s - 0.3, z)))
		if in_wood:
			in_forest += 1
		else:
			scattered += 1
	_tree_layer(_tree_texture(true), dead)


## Boca de mina cerrada en la pared este: un arco oscuro hecho de cajas, sin entrada.
func _mine_mouth() -> void:
	var holder: Node3D = Node3D.new()
	holder.name = "MineMouth"
	add_child(holder)
	var x: float = 105.0
	var z: float = -132.0
	var y: float = height_at(x, z)
	var wood: Color = Color(0.2, 0.13, 0.09)
	var dark: Color = Color(0.015, 0.015, 0.025)
	var parts: Array[MeshInstance3D] = [
		_add_box(Vector3(x + 0.6, y + 2.0, z), Vector3(2.0, 4.4, 5.2), dark),  # el hueco negro
		_add_box(Vector3(x, y + 2.2, z - 3.1), Vector3(1.0, 5.2, 1.0), wood),  # poste norte
		_add_box(Vector3(x, y + 2.2, z + 3.1), Vector3(1.0, 5.2, 1.0), wood),  # poste sur
		_add_box(Vector3(x, y + 5.0, z), Vector3(1.2, 1.0, 7.4), wood),  # dintel
		_add_box(Vector3(x - 0.3, y + 0.5, z), Vector3(0.5, 1.0, 5.2), Color(0.3, 0.22, 0.16)),  # tablones del cierre
	]
	for p: MeshInstance3D in parts:
		remove_child(p)
		holder.add_child(p)


func _ash_wall_texture() -> ImageTexture:
	var img: Image = Image.create(16, 16, false, Image.FORMAT_RGB8)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 41
	for y: int in 16:
		for x: int in 16:
			var v: float = 0.74 + rng.randf_range(-0.06, 0.06)
			if rng.randf() < 0.08:
				v -= 0.12
			img.set_pixel(x, y, Color(v, v * 0.98, v * 0.96))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## El muro de ceniza (AshWall): pared de ~30 m con colisión, con bruma y ceniza
## flotando delante. Es la salida bloqueada; se abre con AshWall.open().
func _ash_wall_build() -> void:
	var zc: float = (WALL_Z_NORTH + WALL_Z_SOUTH) * 0.5
	var depth: float = WALL_Z_SOUTH - WALL_Z_NORTH
	var base: float = height_at(0.0, zc) - 3.0
	_ash_wall = AshWall.new()
	_ash_wall.name = "AshWall"
	_ash_wall.position = Vector3(0.0, base + WALL_HEIGHT * 0.5, zc)
	var mi: MeshInstance3D = MeshInstance3D.new()
	var bm: BoxMesh = BoxMesh.new()
	bm.size = Vector3(WALL_HALF_WIDTH * 2.0, WALL_HEIGHT, depth)
	mi.mesh = bm
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_texture = _ash_wall_texture()
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(0.25, 0.25, 0.25)
	m.albedo_color = Color(0.82, 0.8, 0.8)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ash_wall.add_child(mi)
	var cs: CollisionShape3D = CollisionShape3D.new()
	cs.name = "Collision"
	var box: BoxShape3D = BoxShape3D.new()
	box.size = bm.size
	cs.shape = box
	_ash_wall.add_child(cs)
	# Bruma: dos cortinas translúcidas delante del muro.
	for k: int in 2:
		var haze: MeshInstance3D = MeshInstance3D.new()
		var qm: QuadMesh = QuadMesh.new()
		qm.size = Vector2(WALL_HALF_WIDTH * 2.0, WALL_HEIGHT + 6.0)
		haze.mesh = qm
		haze.position = Vector3(0.0, 3.0, depth * 0.5 + 4.0 + k * 9.0)
		var hm: StandardMaterial3D = StandardMaterial3D.new()
		hm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		hm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		hm.albedo_color = Color(0.72, 0.68, 0.66, 0.14)
		hm.cull_mode = BaseMaterial3D.CULL_DISABLED
		haze.material_override = hm
		haze.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_ash_wall.add_child(haze)
	# Ceniza que flota (pocas partículas: es barato).
	var p: CPUParticles3D = CPUParticles3D.new()
	p.name = "AshDrift"
	p.amount = 100
	p.lifetime = 8.0
	p.preprocess = 8.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(WALL_HALF_WIDTH * 0.9, 9.0, 9.0)
	p.direction = Vector3(1, 0.15, 0)
	p.spread = 40.0
	p.gravity = Vector3(0, -0.05, 0)
	p.initial_velocity_min = 0.4
	p.initial_velocity_max = 1.3
	var pq: QuadMesh = QuadMesh.new()
	pq.size = Vector2(0.4, 0.4)
	var pm: StandardMaterial3D = StandardMaterial3D.new()
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	pm.albedo_color = Color(0.85, 0.82, 0.8)
	pq.material = pm
	p.mesh = pq
	p.position = Vector3(0.0, 8.0, depth * 0.5 + 12.0)
	_ash_wall.add_child(p)
	add_child(_ash_wall)


# --- La Ciudadela --------------------------------------------------------------

## Agrega a `st` un tronco de prisma (como una torre): `sides` lados, radio r0
## abajo y r1 arriba (r1 = 0 da una aguja puntiaguda), de altura h, con su
## base en `base`. `rot` lo gira (con 4 lados y PI/4 sale un cuadrado alineado).
func _prism(st: SurfaceTool, base: Vector3, r0: float, r1: float, h: float, sides: int, rot: float = 0.0) -> void:
	var bot: Array[Vector3] = []
	var top: Array[Vector3] = []
	for i: int in sides:
		var a: float = rot + TAU * i / sides
		bot.append(base + Vector3(cos(a) * r0, 0.0, sin(a) * r0))
		top.append(base + Vector3(cos(a) * r1, h, sin(a) * r1))
	var apex: Vector3 = base + Vector3(0.0, h, 0.0)
	for i: int in sides:
		var j: int = (i + 1) % sides
		st.add_vertex(bot[i])
		st.add_vertex(top[i])
		st.add_vertex(bot[j])
		if r1 > 0.001:
			st.add_vertex(bot[j])
			st.add_vertex(top[i])
			st.add_vertex(top[j])
			st.add_vertex(apex)  # tapa de arriba
			st.add_vertex(top[j])
			st.add_vertex(top[i])


## Una aguja escalonada: fuste + punta. `y` = altura de la base dentro de la Ciudadela.
func _spire(st: SurfaceTool, x: float, z: float, y: float, radius: float, shaft_h: float, sides: int) -> void:
	_prism(st, Vector3(x, y, z), radius, radius * 0.78, shaft_h, sides)
	_prism(st, Vector3(x, y + shaft_h, z), radius * 0.78, 0.0, radius * 4.5, sides)


## La Ciudadela: torre-catedral colosal, casi negra, muy al norte. Son solo DOS
## mallas (la piedra y la campana) más un resplandor, así que cuesta ~3 llamadas
## de dibujo. Su material ignora la niebla para no borrarse a 1000 m.
func _citadel() -> void:
	var root: Node3D = Node3D.new()
	root.name = "Citadel"
	root.position = CITADEL_POS
	root.scale = Vector3.ONE * CITADEL_SCALE
	add_child(root)
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Basamento escalonado (dos terrazas) y fuste central.
	_prism(st, Vector3.ZERO, 190.0, 160.0, 110.0, 4, PI / 4.0)
	_prism(st, Vector3(0, 110, 0), 125.0, 105.0, 80.0, 8)
	_prism(st, Vector3(0, 190, 0), 62.0, 48.0, 145.0, 8)  # fuste: sube hasta y=335
	# Campanario: cuatro pilares, techo y la aguja central altísima (cima a y=480).
	for i: int in 4:
		var a: float = PI / 4.0 + TAU * i / 4.0
		_prism(st, Vector3(cos(a) * 40.0, 335, sin(a) * 40.0), 7.0, 6.0, 50.0, 4, PI / 4.0)
	_prism(st, Vector3(0, 385, 0), 56.0, 46.0, 14.0, 8)
	_prism(st, Vector3(0, 399, 0), 40.0, 0.0, 81.0, 8)
	# Agujas escalonadas alrededor: de alturas distintas, en dos anillos.
	var inner_h: Array[float] = [120.0, 165.0, 105.0, 190.0, 130.0, 175.0, 110.0, 150.0]
	for i: int in inner_h.size():
		var a: float = 0.2 + TAU * i / inner_h.size()
		_spire(st, cos(a) * 92.0, sin(a) * 92.0, 190.0, 15.0, inner_h[i], 6)
	var outer_h: Array[float] = [70.0, 105.0, 60.0, 120.0, 85.0, 100.0, 65.0, 115.0, 75.0, 95.0]
	for i: int in outer_h.size():
		var a: float = 0.5 + TAU * i / outer_h.size()
		_spire(st, cos(a) * 150.0, sin(a) * 150.0, 100.0, 12.0, outer_h[i], 4)
	var stone: MeshInstance3D = MeshInstance3D.new()
	stone.name = "CitadelStone"
	stone.mesh = st.commit()
	var sm: ShaderMaterial = ShaderMaterial.new()
	sm.shader = CITADEL_SHADER
	# Altura (mundo) de la bruma: la base se funde con el cielo.
	sm.set_shader_parameter("haze_bottom", CITADEL_POS.y)
	sm.set_shader_parameter("haze_color", Color(0.16, 0.1, 0.13))
	sm.set_shader_parameter("haze_top", CITADEL_POS.y + 230.0 * CITADEL_SCALE)
	stone.material_override = sm
	stone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stone.extra_cull_margin = 4000.0
	root.add_child(stone)
	# La campana: cuelga entre los pilares, con brillo ámbar tenue.
	var bs: SurfaceTool = SurfaceTool.new()
	bs.begin(Mesh.PRIMITIVE_TRIANGLES)
	_prism(bs, Vector3(0, 340, 0), 27.0, 12.0, 38.0, 12)
	var bell: MeshInstance3D = MeshInstance3D.new()
	bell.name = "CitadelBell"
	bell.mesh = bs.commit()
	var bm: StandardMaterial3D = StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.disable_fog = true
	bm.cull_mode = BaseMaterial3D.CULL_DISABLED
	bm.albedo_color = Color(1.0, 0.74, 0.4)
	bell.material_override = bm
	bell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bell.extra_cull_margin = 4000.0
	root.add_child(bell)
	# Resplandor suave alrededor de la campana (un cartel con degradado radial).
	var grad: Gradient = Gradient.new()
	grad.colors = PackedColorArray([Color(1.0, 0.7, 0.35, 0.45), Color(1.0, 0.7, 0.35, 0.0)])
	var gt: GradientTexture2D = GradientTexture2D.new()
	gt.gradient = grad
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 64
	gt.height = 64
	var glow: MeshInstance3D = MeshInstance3D.new()
	glow.name = "CitadelGlow"
	var gq: QuadMesh = QuadMesh.new()
	gq.size = Vector2(230.0, 230.0)
	glow.mesh = gq
	var gm: StandardMaterial3D = StandardMaterial3D.new()
	gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	gm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	gm.disable_fog = true
	gm.albedo_texture = gt
	glow.material_override = gm
	glow.position = Vector3(0, 358, 20)
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glow.extra_cull_margin = 4000.0
	root.add_child(glow)
