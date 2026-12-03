class_name LugaresGeom
extends RefCounted
## Ayudas para dibujar figuras simples (cajas, troncos de prisma) en UNA malla
## con color por vértice. Así un pueblo entero o la Fundición cuestan 1 sola
## llamada de dibujo. Solo geometría: no sabe nada del juego.
## Analogía web: como juntar muchos <div> en un solo <canvas>.
##
## Truco de Godot: la cara de FRENTE es la que se ve en sentido horario. Por eso
## `_tri` revisa hacia dónde apunta la cara y, si hace falta, invierte el orden.


## Un triángulo con su color y su normal hacia afuera (`out`).
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color, out: Vector3) -> void:
	var n: Vector3 = out
	if (b - a).cross(c - a).dot(n) > 0.0:
		var tmp: Vector3 = b
		b = c
		c = tmp
	for p: Vector3 in [a, b, c]:
		st.set_color(col)
		st.set_normal(n)
		st.add_vertex(p)


## Triángulo de una figura convexa: "hacia afuera" = lejos de `center`.
static func tri_c(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color, center: Vector3) -> void:
	var n: Vector3 = (b - a).cross(c - a)
	if n.length_squared() < 0.0000001:
		return
	n = n.normalized()
	if n.dot((a + b + c) / 3.0 - center) < 0.0:
		n = -n
	_tri(st, a, b, c, col, n)


## Un cuadrilátero (dos triángulos) de una figura convexa.
static func quad_c(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, center: Vector3) -> void:
	tri_c(st, a, b, c, col, center)
	tri_c(st, a, c, d, col, center)


## Una caja de tamaño `size` con su transformación `xf` (posición = su centro).
static func box(st: SurfaceTool, xf: Transform3D, size: Vector3, col: Color) -> void:
	var h: Vector3 = size * 0.5
	var p: Array[Vector3] = []
	for i: int in 8:
		p.append(xf * Vector3(h.x if i & 1 else -h.x, h.y if i & 2 else -h.y, h.z if i & 4 else -h.z))
	var c: Vector3 = xf.origin
	for f: Array in [[0, 1, 3, 2], [4, 5, 7, 6], [0, 1, 5, 4], [2, 3, 7, 6], [0, 2, 6, 4], [1, 3, 7, 5]]:
		quad_c(st, p[f[0]], p[f[1]], p[f[2]], p[f[3]], col, c)


## Caja puesta en `pos` (su centro), girada `yaw` radianes sobre el eje vertical.
static func box_at(st: SurfaceTool, pos: Vector3, size: Vector3, col: Color, yaw: float = 0.0) -> void:
	box(st, Transform3D(Basis(Vector3.UP, yaw), pos), size, col)


## Tronco de prisma (torre, campana): `sides` lados, radio r0 abajo y r1 arriba,
## altura h, con su base en el origen de `xf` y su eje en el Y local de `xf`.
static func frustum(st: SurfaceTool, xf: Transform3D, r0: float, r1: float, h: float, sides: int, col: Color, rot: float = 0.0) -> void:
	var bot: Array[Vector3] = []
	var top: Array[Vector3] = []
	for i: int in sides:
		var a: float = rot + TAU * i / sides
		bot.append(xf * Vector3(cos(a) * r0, 0.0, sin(a) * r0))
		top.append(xf * Vector3(cos(a) * r1, h, sin(a) * r1))
	var c: Vector3 = xf * Vector3(0.0, h * 0.5, 0.0)
	var cb: Vector3 = xf * Vector3.ZERO
	var ct: Vector3 = xf * Vector3(0.0, h, 0.0)
	for i: int in sides:
		var j: int = (i + 1) % sides
		quad_c(st, bot[i], bot[j], top[j], top[i], col, c)
		tri_c(st, cb, bot[i], bot[j], col, c)
		tri_c(st, ct, top[i], top[j], col, c)


## Techo a dos aguas (un prisma triangular). Local: la base está en y = 0, mide
## w (x) por d (z) y la cumbrera sube `rise`; corre a lo largo de la dimensión
## más larga. `ov` = cuánto sobresale el alero.
static func gable(st: SurfaceTool, xf: Transform3D, w: float, d: float, rise: float, col: Color, ov: float = 0.35) -> void:
	var hw: float = w * 0.5 + ov
	var hd: float = d * 0.5 + ov
	var c: Vector3 = xf * Vector3(0.0, rise * 0.3, 0.0)
	var a: Vector3 = xf * Vector3(-hw, 0.0, -hd)
	var b: Vector3 = xf * Vector3(hw, 0.0, -hd)
	var e: Vector3 = xf * Vector3(hw, 0.0, hd)
	var f: Vector3 = xf * Vector3(-hw, 0.0, hd)
	if w >= d:
		var r0: Vector3 = xf * Vector3(-hw, rise, 0.0)
		var r1: Vector3 = xf * Vector3(hw, rise, 0.0)
		quad_c(st, a, b, r1, r0, col, c)  # agua norte
		quad_c(st, f, e, r1, r0, col, c)  # agua sur
		tri_c(st, a, f, r0, col, c)  # hastial oeste
		tri_c(st, b, e, r1, col, c)  # hastial este
	else:
		var r0: Vector3 = xf * Vector3(0.0, rise, -hd)
		var r1: Vector3 = xf * Vector3(0.0, rise, hd)
		quad_c(st, a, f, r1, r0, col, c)
		quad_c(st, b, e, r1, r0, col, c)
		tri_c(st, a, b, r0, col, c)
		tri_c(st, f, e, r1, col, c)
	quad_c(st, a, b, e, f, col.darkened(0.3), c)  # el fondo


## Convierte lo dibujado en una MeshInstance3D con material por color de vértice.
## `lit` = false lo hace sin luz (para los brillos de fuego).
static func to_mesh(st: SurfaceTool, node_name: String, lit: bool = true, glow: Color = Color.WHITE) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = st.commit()
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 1.0
	if not lit:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = glow
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static func new_surface() -> SurfaceTool:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st
