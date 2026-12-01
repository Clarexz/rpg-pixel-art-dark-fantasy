extends Control
## Cartel del final del duelo: VICTORIA (rayos dorados + oscurecido), CAÍSTE
## (pantalla gris con tinte rojo) y HUISTE (oscurecido y cartel sobrio). Cubre
## la pantalla REAL de borde a borde: es top_level, así que no hereda el rect de
## su padre (DuelUI vive dentro de SafeArea, que le quita el margen del notch y
## de la barra de gestos: por eso antes se veía como un recuadro) y toma su
## tamaño del viewport. Lleva dentro la narración final y el botín.
## Sin _process: todo lo mueven tweens.
## Sin class_name a propósito: DuelUI la carga con preload.

const GOLD: Color = Color8(245, 205, 100)
const PARCHMENT: Color = Color8(240, 232, 214)
const RED: Color = Color8(200, 40, 44)
const RAYS: int = 16
const CENTER_Y: float = 0.40
const FALL: float = 40.0

const DESAT_SHADER: String = "shader_type canvas_item;
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap;
uniform vec4 tint : source_color = vec4(0.157, 0.0, 0.016, 0.55);
uniform float amount : hint_range(0.0, 1.0) = 0.0;
void fragment() {
	vec3 c = textureLod(screen, SCREEN_UV, 0.0).rgb;
	float g = dot(c, vec3(0.299, 0.587, 0.114));
	vec3 d = mix(c, vec3(g), 0.9 * amount);
	COLOR = vec4(mix(d, tint.rgb, tint.a * amount), 1.0);
}
"

var _kind: StringName = &""
var _title: String = ""
var _title_size: int = 80
var _title_color: Color = GOLD
var _dim: ColorRect
var _art: Control
var _mat: ShaderMaterial
var _scale: float = 1.0:
	set(v):
		_scale = v
		_redraw()
var _off: Vector2 = Vector2.ZERO:
	set(v):
		_off = v
		_redraw()
var _alpha: float = 1.0:
	set(v):
		_alpha = v
		_redraw()
var _rot: float = 0.0:
	set(v):
		_rot = v
		_redraw()
var _rays: bool = false
var _tween: Tween
var _spin: Tween
var _left: bool = false
var _notes: VBoxContainer
var _narr: Label
var _loot: Label


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_level = true
	set_anchors_preset(Control.PRESET_FULL_RECT)
	set_process(false)
	_dim = ColorRect.new()
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dim)
	_art = Control.new()
	_art.set_anchors_preset(Control.PRESET_FULL_RECT)
	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_art.draw.connect(_paint)
	add_child(_art)
	_notes = VBoxContainer.new()
	_notes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_notes.alignment = BoxContainer.ALIGNMENT_BEGIN
	_notes.add_theme_constant_override("separation", 14)
	_narr = _note_label(30, PARCHMENT)
	_loot = _note_label(32, GOLD)
	add_child(_notes)
	var sh: Shader = Shader.new()
	sh.code = DESAT_SHADER
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	hide()


func _note_label(font_size: int, color: Color) -> Label:
	var l: Label = Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", CombatStyle.OUTLINE)
	l.add_theme_constant_override("outline_size", 8)
	l.hide()
	_notes.add_child(l)
	return l


func _enter_tree() -> void:
	var vp: Viewport = get_viewport()
	if vp != null and not vp.size_changed.is_connected(_fit):
		vp.size_changed.connect(_fit)


func _exit_tree() -> void:
	var vp: Viewport = get_viewport()
	if vp != null and vp.size_changed.is_connected(_fit):
		vp.size_changed.disconnect(_fit)


## Se pega a todo el rect visible del viewport (en unidades del juego).
func _fit() -> void:
	if not is_inside_tree():
		return
	var r: Rect2 = get_viewport().get_visible_rect()
	position = r.position
	size = r.size
	_layout_notes()
	_redraw()


## Rect (global) que cubre el velo oscuro.
func veil_rect() -> Rect2:
	return _dim.get_global_rect()


## Narración y botín dentro del cartel, bajo el título y la línea dorada.
func set_notes(narration: String, loot: String) -> void:
	_narr.text = narration.strip_edges()
	_narr.visible = not _narr.text.is_empty()
	_loot.text = loot.strip_edges()
	_loot.visible = not _loot.text.is_empty()
	_layout_notes()


func notes_text() -> String:
	return "\n".join(PackedStringArray([_narr.text, _loot.text]))


func notes_visible() -> bool:
	return _notes.visible and (_narr.visible or _loot.visible)


func _layout_notes() -> void:
	var w: float = minf(560.0, size.x - 64.0)
	_notes.size = Vector2(w, 0.0)
	_narr.custom_minimum_size.x = w
	_loot.custom_minimum_size.x = w
	_notes.reset_size()
	_notes.position = Vector2((size.x - w) * 0.5, size.y * CENTER_Y + 92.0)


## Muestra el cartel que toca según el texto; "" lo quita.
func show_for(text: String, left_handed: bool) -> void:
	if text.is_empty():
		clear()
		return
	_stop()
	_fit()
	_left = left_handed
	_notes.modulate.a = 0.0
	_scale = 1.0
	_off = Vector2.ZERO
	_alpha = 1.0
	_rot = 0.0
	_rays = false
	_dim.material = null
	_tween = create_tween().set_parallel()
	show()
	if text.begins_with("¡VICTORIA"):
		_kind = &"win"
		_title = "¡VICTORIA!"
		_title_size = 80
		_title_color = GOLD
		_rays = true
		_dim.color = Color(0.06, 0.02, 0.1, 0.55)
		_dim.modulate.a = 0.0
		_scale = 1.3
		_alpha = 0.0
		_tween.tween_property(_dim, "modulate:a", 1.0, 0.25)
		_tween.tween_property(self, "_scale", 1.0, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_tween.tween_property(self, "_alpha", 1.0, 0.15)
		_spin = create_tween()
		_spin.tween_property(self, "_rot", TAU / RAYS * 3.0, 10.0)
	elif text.begins_with("Ca"):
		_kind = &"lose"
		_title = "CAÍSTE"
		_title_size = 90
		_title_color = RED
		_dim.color = Color.WHITE
		_dim.material = _mat
		_mat.set_shader_parameter("amount", 0.0)
		_dim.modulate.a = 1.0
		_off = Vector2(0.0, -FALL)
		_alpha = 0.0
		_tween.tween_method(func(v: float) -> void: _mat.set_shader_parameter("amount", v), 0.0, 1.0, 0.4)
		_tween.tween_property(self, "_off:y", 0.0, 0.4).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		_tween.tween_property(self, "_alpha", 1.0, 0.12)
	else:
		_kind = &"flee"
		_title = "HUISTE"
		_title_size = 72
		_title_color = PARCHMENT
		_dim.color = Color(0, 0, 0, 0.4)
		_dim.modulate.a = 0.0
		_off = Vector2(-size.x * 0.6 if not _left else size.x * 0.6, 0.0)
		_alpha = 0.0
		_tween.tween_property(_dim, "modulate:a", 1.0, 0.25)
		_tween.tween_property(self, "_off:x", 0.0, 0.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_tween.tween_property(self, "_alpha", 1.0, 0.15)
	_tween.tween_property(_notes, "modulate:a", 1.0, 0.3).set_delay(0.3)
	_art.queue_redraw()


func clear() -> void:
	_stop()
	_kind = &""
	set_notes("", "")
	_dim.material = null
	hide()


func kind() -> StringName:
	return _kind


func title() -> String:
	return _title if _kind != &"" else ""


func running() -> bool:
	return (_tween != null and _tween.is_valid() and _tween.is_running()) \
			or (_spin != null and _spin.is_valid() and _spin.is_running())


func _stop() -> void:
	if _tween:
		_tween.kill()
		_tween = null
	if _spin:
		_spin.kill()
		_spin = null


func _redraw() -> void:
	if _art:
		_art.queue_redraw()


func _paint() -> void:
	if _kind == &"":
		return
	var c: Vector2 = Vector2(size.x * 0.5, size.y * CENTER_Y)
	if _rays:
		_paint_rays(c)
	var a: CanvasItem = _art
	a.draw_set_transform(c + _off, 0.0, Vector2(_scale, _scale))
	var font: Font = CombatStyle.title_font()
	var base: float = (font.get_ascent(_title_size) - font.get_descent(_title_size)) * 0.5
	var at: Vector2 = Vector2(-size.x * 0.5, base)
	var oc: Color = CombatStyle.OUTLINE
	oc.a = _alpha
	var tc: Color = _title_color
	tc.a = _alpha
	a.draw_string_outline(font, at, _title, HORIZONTAL_ALIGNMENT_CENTER, size.x, _title_size, 7, oc)
	a.draw_string(font, at, _title, HORIZONTAL_ALIGNMENT_CENTER, size.x, _title_size, tc)
	if _kind == &"win":
		var lc: Color = PARCHMENT
		lc.a = _alpha
		var y: float = base + 28.0
		a.draw_line(Vector2(-190.0, y), Vector2(190.0, y), lc, 3.0)


func _paint_rays(c: Vector2) -> void:
	_art.draw_set_transform(c, _rot, Vector2.ONE)
	var r: float = maxf(size.x, size.y) * 1.2
	var col: Color = Color(0.91, 0.72, 0.28, 0.15 * _alpha)
	var clear_col: Color = Color(col, 0.0)
	var half: float = TAU / RAYS * 0.2
	for k: int in RAYS:
		var t: float = TAU / RAYS * k
		var p1: Vector2 = Vector2.from_angle(t - half) * r
		var p2: Vector2 = Vector2.from_angle(t + half) * r
		_art.draw_polygon(PackedVector2Array([Vector2.ZERO, p1, p2]),
				PackedColorArray([col, clear_col, clear_col]))
