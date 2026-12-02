class_name SpellFx
extends Control
## Efecto al terminar una canción de hechizo, sobre las fichas de SongDisplay.
## ok = true: las runas doradas despegan escalonadas y vuelan en curva al
## centro del dial del rival; al llegar, un anillo dorado se expande y se
## desvanece. ok = false: las fichas se agrietan, se rompen en 3-4 trozos que
## caen con gravedad, giran y se desvanecen (tinte rojo apagado).
## Se libera solo al terminar.

## Duración del viaje (Duel.SPELL_TRAVEL); DuelUI la sobrescribe si Duel la tiene.
const SPELL_TRAVEL: float = 0.45
const STAGGER: float = 0.05
const FLASH_TIME: float = 0.2
const CRACK_TIME: float = 0.1
const FALL_TIME: float = 0.4
const GRAVITY: float = 2400.0
const TRAIL_STEPS: int = 5
const TRAIL_DT: float = 0.018
const GOLD: Color = Color(1.0, 0.85, 0.3)
const DULL_RED: Color = Color(0.55, 0.2, 0.2)

var spell_index: int = 0
var travel: float = SPELL_TRAVEL

var _ok: bool = true
var _runes: Array = []
var _rects: Array[Rect2] = []
var _target: Vector2 = Vector2.ZERO
var _k: float = 1.0
var _t: float = 0.0
var _running: bool = false
var _ctrl: Array[Vector2] = []
## Trozos: {tile, poly (local a la ficha), pos (centro local), v, w}
var _shards: Array[Dictionary] = []
var _cracks: Array[PackedVector2Array] = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## runes: índices de runa; rects: rectángulo global de cada ficha; target:
## gema global del dial del rival; k: escala de la UI.
func start(runes: Array, rects: Array[Rect2], ok: bool, target: Vector2, k: float) -> void:
	_runes = runes
	_rects = rects
	_ok = ok
	_target = target
	_k = k
	_t = 0.0
	_running = true
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 7 + runes.size()
	for i: int in rects.size():
		var from: Vector2 = rects[i].get_center()
		var mid: Vector2 = (from + target) * 0.5
		var dir: Vector2 = (target - from).normalized()
		var side: Vector2 = Vector2(-dir.y, dir.x)
		if side.x < 0.0:
			side = -side
		_ctrl.append(mid + side * rng.randf_range(60.0, 140.0))
		if not ok:
			_make_shards(i, rng)
	set_process(true)
	queue_redraw()


func _make_shards(tile: int, rng: RandomNumberGenerator) -> void:
	var s: float = rects_size()
	var c: Vector2 = Vector2(rng.randf_range(0.35, 0.65), rng.randf_range(0.35, 0.65)) * s
	var corners: Array[Vector2] = [Vector2(0, 0), Vector2(s, 0), Vector2(s, s), Vector2(0, s)]
	var polys: Array[PackedVector2Array] = []
	if rng.randi_range(3, 4) == 4:
		for k: int in 4:
			polys.append(PackedVector2Array([c, corners[k], corners[(k + 1) % 4]]))
	else:
		polys.append(PackedVector2Array([c, corners[0], corners[1], corners[2]]))
		polys.append(PackedVector2Array([c, corners[2], corners[3]]))
		polys.append(PackedVector2Array([c, corners[3], corners[0]]))
	var crack: PackedVector2Array = PackedVector2Array()
	for poly: PackedVector2Array in polys:
		var cen: Vector2 = Vector2.ZERO
		for p: Vector2 in poly:
			cen += p
		cen /= poly.size()
		var local: PackedVector2Array = PackedVector2Array()
		for p: Vector2 in poly:
			local.append(p - cen)
		var out: Vector2 = (cen - Vector2(s, s) * 0.5)
		_shards.append({"tile": tile, "poly": local, "pos": cen,
				"v": out * rng.randf_range(2.0, 4.0) + Vector2(rng.randf_range(-60.0, 60.0), rng.randf_range(-260.0, -80.0)),
				"w": rng.randf_range(-6.0, 6.0)})
		crack.append(poly[1])
	_cracks.append(PackedVector2Array([c, corners[0], c, corners[2], c, corners[1], c, corners[3]]))


func rects_size() -> float:
	return SongDisplay.TILE


func _total() -> float:
	return travel + FLASH_TIME if _ok else CRACK_TIME + FALL_TIME


func _process(delta: float) -> void:
	if not _running:
		return
	_t += delta
	if _t >= _total():
		_running = false
		set_process(false)
		queue_free()
		return
	queue_redraw()


## Posición de la runa i en el instante t (curva cuadrática hacia el dial).
func _pos(i: int, t: float) -> Vector2:
	var t0: float = i * STAGGER
	var u: float = clampf((t - t0) / maxf(travel - t0, 0.01), 0.0, 1.0)
	u = u * u * (3.0 - 2.0 * u) * 0.5 + u * 0.5
	var a: Vector2 = _rects[i].get_center()
	return a.lerp(_ctrl[i], u).lerp(_ctrl[i].lerp(_target, u), u)


func _draw() -> void:
	if not _running:
		return
	if _ok:
		_draw_flight()
	else:
		_draw_break()


func _draw_flight() -> void:
	for i: int in _runes.size():
		var t0: float = i * STAGGER
		var u: float = clampf((_t - t0) / maxf(travel - t0, 0.01), 0.0, 1.0)
		if _t < travel:
			# Antes de despegar la ficha sigue en su sitio, ya dorada.
			var at: float = clampf((_t - t0) / 0.06, 0.0, 1.0)
			var stone_a: float = 1.0 - at
			var r: Rect2 = _rects[i]
			if stone_a > 0.0:
				draw_rect(r, Color(CombatStyle.RUNE_STONE, stone_a))
				draw_rect(r, Color(GOLD, stone_a), false, 4.0)
			if u > 0.0:
				for k: int in range(TRAIL_STEPS, 0, -1):
					var tp: float = _t - k * TRAIL_DT
					if tp < t0:
						continue
					var f: float = 1.0 - float(k) / (TRAIL_STEPS + 1)
					draw_circle(_pos(i, tp), 9.0 * f * (1.0 - u * 0.5), Color(GOLD, 0.35 * f))
			var p: Vector2 = _pos(i, _t)
			var sz: float = lerpf(SongDisplay.RUNE_SIZE, SongDisplay.RUNE_SIZE * 0.55, u)
			draw_circle(p, sz * 0.75, Color(GOLD, 0.22))
			draw_circle(p, sz * 0.5, Color(1, 0.95, 0.7, 0.18))
			CombatStyle.draw_rune(self, int(_runes[i]), p, sz, GOLD)
	# Destello propio de cada runa al llegar.
	for i: int in _runes.size():
		var f: float = clampf((_t - travel) / FLASH_TIME, 0.0, 1.0)
		if _t >= travel and f < 1.0:
			var spark: float = 1.0 - f
			var jitter: Vector2 = Vector2.from_angle(i * 2.1) * 14.0 * _k
			var sp: Vector2 = _target + jitter * (0.4 + f)
			draw_circle(sp, 10.0 * _k * (1.0 + f), Color(1, 0.95, 0.7, 0.8 * spark))
			for ang: int in 4:
				var d: Vector2 = Vector2.from_angle(ang * PI * 0.5 + PI * 0.25 + i) * (8.0 + 22.0 * f) * _k
				draw_line(sp, sp + d, Color(GOLD, spark), 2.5)
	if _t >= travel:
		var f: float = clampf((_t - travel) / FLASH_TIME, 0.0, 1.0)
		var a: float = 1.0 - f
		draw_circle(_target, lerpf(30.0, 60.0, f) * _k, Color(1.0, 0.92, 0.55, 0.7 * a))
		draw_arc(_target, lerpf(20.0, 110.0, f) * _k, 0.0, TAU, 64, Color(GOLD, a), 6.0 * _k, true)


func _draw_break() -> void:
	var tint: Color = CombatStyle.RUNE_STONE.lerp(DULL_RED, 0.55)
	if _t < CRACK_TIME:
		var f: float = _t / CRACK_TIME
		for i: int in _rects.size():
			var r: Rect2 = _rects[i]
			draw_rect(r, tint)
			draw_rect(r, CombatStyle.OUTLINE, false, 3.0)
			CombatStyle.draw_rune(self, int(_runes[i]), r.get_center(), SongDisplay.RUNE_SIZE, Color(DULL_RED, 0.8))
			var cr: PackedVector2Array = _cracks[i]
			var n: int = int(ceil(cr.size() * 0.5 * f)) * 2
			for k: int in range(0, mini(n, cr.size()) - 1, 2):
				draw_line(r.position + cr[k], r.position + cr[k + 1].lerp(cr[k], 1.0 - f), Color(0.03, 0.01, 0.01), 3.0)
		return
	var u: float = (_t - CRACK_TIME) / FALL_TIME
	var fade: float = 1.0 - u * u
	var tt: float = _t - CRACK_TIME
	for sh: Dictionary in _shards:
		var r: Rect2 = _rects[int(sh.tile)]
		var pos: Vector2 = r.position + (sh.pos as Vector2) + (sh.v as Vector2) * tt + Vector2(0, 0.5 * GRAVITY * tt * tt)
		draw_set_transform(pos, float(sh.w) * tt, Vector2.ONE)
		var poly: PackedVector2Array = sh.poly as PackedVector2Array
		draw_colored_polygon(poly, Color(tint, fade))
		var loop: PackedVector2Array = poly.duplicate()
		loop.append(poly[0])
		draw_polyline(loop, Color(CombatStyle.OUTLINE, fade), 2.5)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
