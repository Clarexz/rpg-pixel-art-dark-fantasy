extends Node
## Prueba de la pantalla del duelo (DuelUI): el menú del turno es un arco de
## 4 sectores alrededor de la esquina de la mano (2 anillos) y se espeja en zurdo.
## Corre en CI con: godot --headless --path . res://tools/tests/duel_ui_test.tscn

var _failures: PackedStringArray = []
var _events: Array = []


func _ready() -> void:
	await _run()
	if _failures.is_empty():
		print("DUEL UI TEST OK")
		get_tree().quit(0)
	else:
		for f: String in _failures:
			printerr("DUEL UI TEST FAIL: ", f)
		get_tree().quit(1)


func _check(ok: bool, msg: String) -> void:
	if not ok:
		_failures.append(msg)


func _run() -> void:
	var host: Control = Control.new()
	host.size = Vector2(720, 1280)
	add_child(host)
	var ui: DuelUI = DuelUI.new()
	host.add_child(ui)
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.show()
	_events.clear()
	ui.event.connect(func(kind: StringName, value: int) -> void: _events.append([kind, value]))
	await _wait(0.1)
	var bounds: Rect2 = Rect2(Vector2.ZERO, host.size)
	for left: bool in [false, true]:
		ui.left_handed = left
		ui.apply_hand()
		ui.show_menu("difícil")
		await _wait(0.6)
		var tag: String = "zurdo" if left else "diestro"
		var arc: ArcMenu = ui.arc_menu()
		_check(arc.visible, "%s: el arco no se ve" % tag)
		_check(arc.entry_count() == 5, "%s: el arco no tiene 5 entradas (4 + franja)" % tag)
		var pivot: Vector2 = arc.get_global_transform() * arc.pivot()
		var want_x: float = 0.0 if left else host.size.x
		_check(is_equal_approx(pivot.x, want_x), "%s: el pivote debería estar en x=%s, está en %s" % [tag, want_x, pivot.x])
		_check(pivot.y > host.size.y - 60.0 and pivot.y <= host.size.y, "%s: el pivote no está abajo %s" % [tag, pivot])
		var dist: Array[float] = []
		for i: int in 4:
			var pt: Vector2 = ui.menu_point(i)
			dist.append(pt.distance_to(pivot))
			_check(bounds.has_point(pt), "%s: el centro de menu:%d cae fuera de la pantalla %s" % [tag, i, pt])
		_check(dist[0] < dist[2] and dist[0] < dist[3], "%s: menu:0 no está en el anillo interior" % tag)
		_check(dist[1] < dist[2] and dist[1] < dist[3], "%s: menu:1 no está en el anillo interior" % tag)
		# Tocar el centro de cada sector emite su índice.
		for i: int in 4:
			_events.clear()
			await _tap(ui.menu_point(i))
			_check(_events == [[&"menu", i]], "%s: tocar menu:%d emitió %s" % [tag, i, _events])
		# Un toque en el hueco entre sectores va a un vecino.
		var side: float = -1.0 if left else 1.0
		var gap_pt: Vector2 = pivot + Vector2(-cos(deg_to_rad(225.0)) * -1.0 * side, sin(deg_to_rad(225.0))) * 280.0
		_events.clear()
		await _tap(gap_pt)
		_check(_events.size() == 1 and _events[0][1] in [0, 1], "%s: el hueco entre sectores emitió %s" % [tag, _events])
		# Lejos del arco (cerca del pivote y en el centro de la pantalla): nada.
		for far: Vector2 in [pivot + Vector2(-60.0 * side, -60.0), host.size * Vector2(0.5, 0.3), pivot + Vector2(-700.0 * side, -20.0)]:
			_events.clear()
			await _tap(far)
			_check(_events.is_empty(), "%s: un toque lejos del arco en %s emitió %s" % [tag, far, _events])
	await _check_menu_strip(ui)
	await _check_spell_fx(ui)
	await _check_grid_arc(ui, host)
	await _check_lists(ui, host)
	await _check_song(ui, host)
	await _check_hud(ui, host)
	await _check_rival(ui, host)
	await _check_feedback(ui, host)
	await _check_block_qte(ui, host)
	await _check_block_layout(ui, host)
	await _check_telegraph(ui)
	await _check_round(ui, host)
	await _check_round_show(ui, host)
	var tb: GDScript = load("res://ui/combat/turn_banner.gd")
	_check(absf(tb.total_time(&"rival") - 0.6) < 0.001 and absf(tb.total_time(&"player") - 0.75) < 0.001, "TurnBanner.total_time")
	await _check_multiplier(ui, host)
	await _check_banners(host)
	await _check_posture(host)
	await _check_end_screen(host)


## Hechizos e items en el arco: reparto por anillos, apagados, toque y Volver.
func _check_lists(ui: DuelUI, host: Control) -> void:
	var spells: Array = [
		{"name": "Fuego", "cost": 4}, {"name": "Curar", "cost": 4},
		{"name": "Égida", "cost": 3}, {"name": "Trueno", "cost": 6}]
	var items: Array = [
		{"name": "Poción", "desc": "Cura 30", "count": 2}, {"name": "Éter", "desc": "+4 PM", "count": 1},
		{"name": "Humo", "desc": "Huir", "count": 0}, {"name": "Piedra", "desc": "Lanza", "count": 3}]
	for left: bool in [false, true]:
		ui.left_handed = left
		ui.apply_hand()
		var tag: String = "zurdo" if left else "diestro"
		var arc: ArcMenu = ui.arc_menu()
		ui.show_spells(spells, 5)
		await _wait(0.5)
		var pivot: Vector2 = arc.get_global_transform() * arc.pivot()
		_check(arc.visible and arc.entry_count() == 5, "%s: hechizos: %d entradas en el arco" % [tag, arc.entry_count()])
		_check(not ui.player_hud().strip, "%s: hechizos: sin franja" % tag)
		for i: int in 4:
			var pt: Vector2 = ui.point_for(&"spell", i)
			_check(Rect2(Vector2.ZERO, host.size).has_point(pt), "%s: hechizo %d fuera de pantalla %s" % [tag, i, pt])
			var ring0: bool = i < 2
			var d: float = pt.distance_to(pivot)
			_check((d < 340.0) == ring0, "%s: hechizo %d en el anillo equivocado (r %.0f)" % [tag, i, d])
		# Trueno (6 PM) no alcanza con 5 PM: apagado, no emite. Los demás sí.
		_events.clear()
		await _tap(ui.point_for(&"spell", 3))
		_check(_events.is_empty(), "%s: el hechizo apagado emitió %s" % [tag, _events])
		for i: int in 3:
			_events.clear()
			await _tap(ui.point_for(&"spell", i))
			_check(_events == [[&"spell", i]], "%s: tocar hechizo %d emitió %s" % [tag, i, _events])
		_events.clear()
		await _tap(ui.point_for(&"back", 0))
		_check(_events == [[&"back", 0]], "%s: Volver emitió %s" % [tag, _events])
		# Uno solo ocupa todo el rango del anillo; 5 se reparten de 3 y 2.
		ui.show_spells([spells[0]], 9)
		await _wait(0.3)
		_check(arc.entry_count() == 2, "%s: un hechizo da 2 entradas con Volver" % tag)
		ui.show_spells(spells + [{"name": "Hielo", "cost": 2}], 9)
		await _wait(0.3)
		_check(arc.entry_count() == 6, "%s: 5 hechizos dan 6 entradas (%d)" % [tag, arc.entry_count()])
		_check(ui.point_for(&"spell", 2).distance_to(pivot) < 340.0 and ui.point_for(&"spell", 3).distance_to(pivot) > 340.0, "%s: 3 en el anillo interior y 2 afuera" % tag)
		# Items: el que se acabó (count 0) está apagado.
		ui.show_items(items)
		await _wait(0.5)
		_check(arc.visible and arc.entry_count() == 5, "%s: items: %d entradas" % [tag, arc.entry_count()])
		_events.clear()
		await _tap(ui.point_for(&"item", 2))
		_check(_events.is_empty(), "%s: el item agotado emitió %s" % [tag, _events])
		_events.clear()
		await _tap(ui.point_for(&"item", 1))
		_check(_events == [[&"item", 1]], "%s: tocar item emitió %s" % [tag, _events])
		_events.clear()
		await _tap(ui.point_for(&"back", 0))
		_check(_events == [[&"back", 0]], "%s: Volver de items emitió %s" % [tag, _events])


## Canciones como runas: 6 sectores (3 afuera, 3 adentro) y la fila de runas.
func _check_song(ui: DuelUI, host: Control) -> void:
	for left: bool in [false, true]:
		ui.left_handed = left
		ui.apply_hand()
		var tag: String = "zurdo" if left else "diestro"
		var arc: ArcMenu = ui.arc_menu()
		ui.show_grid(DuelUI.Rows.BOTH, false, false, true)
		ui.show_song([3, 1, 5], 1, true)
		await _wait(0.5)
		var pivot: Vector2 = arc.get_global_transform() * arc.pivot()
		_check(arc.visible and arc.entry_count() == 6, "%s: canción: %d sectores" % [tag, arc.entry_count()])
		for cell: int in 6:
			var pt: Vector2 = ui.point_for(&"cell", cell)
			_check((pt.distance_to(pivot) < 345.0) == (cell >= 3), "%s: runa %d en el anillo equivocado" % [tag, cell])
			_events.clear()
			await _tap(pt)
			_check(_events == [[&"cell", cell]], "%s: tocar la runa %d emitió %s" % [tag, cell, _events])
		for base: int in [0, 3]:
			var xs: Array[float] = [ui.point_for(&"cell", base).x, ui.point_for(&"cell", base + 1).x, ui.point_for(&"cell", base + 2).x]
			_check(xs[0] < xs[1] and xs[1] < xs[2], "%s: izq/centro/der de las runas %s" % [tag, xs])
		ui.mark(&"cell", 2)
		# Con pistas: la siguiente nota (song[1] = celda 1) late; sin pistas, nada.
		_check(arc.pulse_index() == ui._arc_map.find([&"cell", 1]), "%s: late el sector de la siguiente nota" % tag)
		ui.show_song([3, 1, 5], 2, true)
		_check(arc.pulse_index() == ui._arc_map.find([&"cell", 5]), "%s: el pulso no avanzó" % tag)
		ui.show_song([3, 1, 5], 1, false)
		_check(arc.pulse_index() == -1, "%s: sin pistas no debería latir nada" % tag)
		ui.show_song([3, 1, 5], 3, true)
		_check(arc.pulse_index() == -1, "%s: canción completa sin pulso" % tag)
		_check(ui._song.visible and ui._song.get_global_rect().size.x > 0.0, "%s: la fila de runas no se ve" % tag)
		ui.hide_song()
		_check(not ui._song.visible and arc.pulse_index() == -1, "%s: hide_song no limpió" % tag)
		ui.show_menu("fácil")
		_check(arc.entry_count() == 5, "%s: show_menu tras canción" % tag)


## El menú principal también muestra la franja "Terminar turno".
func _check_menu_strip(ui: DuelUI) -> void:
	for left: bool in [false, true]:
		ui.left_handed = left
		ui.apply_hand()
		ui.show_menu("fácil")
		await _wait(0.4)
		var tag: String = "zurdo" if left else "diestro"
		_check(ui.player_hud().strip, "%s: show_menu sin franja" % tag)
		_events.clear()
		await _tap(ui.arc_menu().point_for(4))
		_check(_events == [[&"end", 0]], "%s: tocar la franja en el menú emitió %s" % [tag, _events])
		_events.clear()
		await _tap(ui.menu_point(1))
		_check(_events == [[&"menu", 1]], "%s: menu:1 con franja emitió %s" % [tag, _events])


## spell_result: runas que vuelan (ok) o se rompen (no ok) y el efecto se libera solo.
func _check_spell_fx(ui: DuelUI) -> void:
	for ok: bool in [true, false]:
		var tag: String = "ok" if ok else "fallo"
		ui.show_grid(DuelUI.Rows.BOTH, false, false, true)
		ui.show_song([3, 1, 5], 1, true)
		await _wait(0.2)
		_check(not ui.spell_fx_active(), "fx %s: efecto antes de tiempo" % tag)
		ui.spell_result(0, ok)
		_check(ui.spell_fx_active(), "fx %s: no se creó el efecto" % tag)
		_check(not ui._song.visible, "fx %s: la canción sigue visible" % tag)
		await _wait(0.2)
		_check(ui.spell_fx_active(), "fx %s: el efecto terminó muy pronto" % tag)
		await _wait(0.6)
		_check(not ui.spell_fx_active(), "fx %s: el efecto no se liberó" % tag)
	# Canción ya oculta: 3 runas genéricas.
	ui.hide_song()
	ui._song.song = []
	ui.spell_result(1, true)
	_check(ui.spell_fx_active(), "fx: sin canción no se creó el efecto")
	await _wait(0.8)
	_check(not ui.spell_fx_active(), "fx: sin canción no se liberó")


## Atacar/Bloquear en el arco: 6 sectores + centro (Volver) + franja (Terminar).
func _check_grid_arc(ui: DuelUI, host: Control) -> void:
	for left: bool in [false, true]:
		ui.left_handed = left
		ui.apply_hand()
		var tag: String = "zurdo" if left else "diestro"
		ui.show_grid(DuelUI.Rows.BOTH, true, true)
		await _wait(0.6)
		var arc: ArcMenu = ui.arc_menu()
		_check(arc.visible, "%s: el arco no se ve en show_grid" % tag)
		_check(arc.entry_count() == 8, "%s: el arco de la cuadrícula tiene %d entradas" % [tag, arc.entry_count()])
		_check(ui.player_hud().strip, "%s: la base debería extenderse con la franja" % tag)
		var pivot: Vector2 = arc.get_global_transform() * arc.pivot()
		var kinds: Array = [[&"cell", 0], [&"cell", 1], [&"cell", 2], [&"cell", 3], [&"cell", 4], [&"cell", 5], [&"back", 0], [&"end", 0]]
		for ev: Array in kinds:
			var pt: Vector2 = ui.point_for(ev[0], ev[1])
			_check(Rect2(Vector2.ZERO, host.size).has_point(pt), "%s: %s cae fuera de la pantalla %s" % [tag, ev, pt])
			_events.clear()
			await _tap(pt)
			_check(_events == [ev], "%s: tocar %s emitió %s" % [tag, ev, _events])
		# izq queda a la izquierda de der en pantalla (bloquear y atacar).
		for base: int in [0, 3]:
			var xl: float = ui.point_for(&"cell", base).x
			var xc: float = ui.point_for(&"cell", base + 1).x
			var xr: float = ui.point_for(&"cell", base + 2).x
			_check(xl < xc and xc < xr, "%s: orden izq/centro/der en pantalla (%s, %s, %s)" % [tag, xl, xc, xr])
		# Atacar (anillo interior) más cerca del pivote que Bloquear.
		_check(ui.point_for(&"cell", 4).distance_to(pivot) < ui.point_for(&"cell", 1).distance_to(pivot), "%s: atacar no está en el anillo interior" % tag)
		# Fila apagada: tocar los ataques no emite; bloquear sí. Sin volver a desplegar.
		ui.set_rows(DuelUI.Rows.TOP)
		await _wait(0.05)
		for cell: int in [3, 4, 5]:
			_events.clear()
			await _tap(ui.point_for(&"cell", cell))
			_check(_events.is_empty(), "%s: el ataque %d apagado emitió %s" % [tag, cell, _events])
		_events.clear()
		await _tap(ui.point_for(&"cell", 1))
		_check(_events == [[&"cell", 1]], "%s: bloquear con TOP emitió %s" % [tag, _events])
		ui.set_rows(DuelUI.Rows.BOTTOM)
		_events.clear()
		await _tap(ui.point_for(&"cell", 4))
		_check(_events == [[&"cell", 4]], "%s: atacar con BOTTOM emitió %s" % [tag, _events])
		# mark no rompe nada.
		ui.mark(&"cell", 4)
		ui.mark(&"end", 0)
		# Sin back/end: no hay centro ni franja y el HUD no extiende la base.
		ui.show_grid(DuelUI.Rows.BOTH, false, false)
		await _wait(0.4)
		_check(arc.entry_count() == 6, "%s: sin back/end debería haber 6 entradas (%d)" % [tag, arc.entry_count()])
		_check(not ui.player_hud().strip, "%s: la base no debería extenderse sin franja" % tag)
		_events.clear()
		await _tap(pivot + Vector2(-60.0 if not left else 60.0, -60.0))
		_check(_events.is_empty(), "%s: el centro sin Volver emitió %s" % [tag, _events])
		ui.show_grid(DuelUI.Rows.BOTH, true, false)
		await _wait(0.4)
		_check(arc.entry_count() == 7, "%s: solo back debería dar 7 entradas (%d)" % [tag, arc.entry_count()])
		ui.set_back_visible(false)
		_check(arc.entry_count() == 6, "%s: set_back_visible(false) no quitó el centro" % tag)
		# Volver al menú restaura el arco normal y el HUD sin franja.
		ui.show_menu("fácil")
		await _wait(0.3)
		_check(arc.entry_count() == 5 and ui.player_hud().strip, "%s: show_menu no restauró el arco" % tag)
		_events.clear()
		await _tap(ui.point_for(&"menu", 1))
		_check(_events == [[&"menu", 1]], "%s: point_for(menu) emitió %s" % [tag, _events])


## El HUD del jugador: siempre completo (pivote del arco) en todas las pantallas.
func _check_hud(ui: DuelUI, host: Control) -> void:
	var spells: Array = [
		{"name": "Trueno", "cost": 4}, {"name": "Egida", "cost": 3}, {"name": "Cura", "cost": 5},
		{"name": "Rayo", "cost": 6}, {"name": "Hielo", "cost": 2}]
	var items: Array = [
		{"name": "Pocion", "desc": "Cura 30", "count": 2}, {"name": "Ether", "desc": "+4 PM", "count": 1},
		{"name": "Humo", "desc": "Huir", "count": 0}, {"name": "Piedra", "desc": "Lanza", "count": 3}]
	ui.set_stats(80, 100, 3, 9, 5, 12)
	for left: bool in [false, true]:
		ui.left_handed = left
		ui.apply_hand()
		var tag: String = "zurdo" if left else "diestro"
		var hud: PlayerHud = ui.player_hud()
		for state: String in ["menu", "grid", "grid_util", "neutral", "spells", "items"]:
			match state:
				"menu": ui.show_menu("fácil")
				"grid": ui.show_grid(DuelUI.Rows.BOTH, false, false)
				"grid_util": ui.show_grid(DuelUI.Rows.BOTH, true, true)
				"neutral": ui.show_grid(DuelUI.Rows.BOTH, false, false, true)
				"spells": ui.show_spells(spells, 20)
				"items": ui.show_items(items)
			await _wait(0.4)
			var where: String = "%s/%s" % [tag, state]
			_check(hud.is_visible_in_tree(), "%s: el HUD no se ve" % where)
			_check(hud.get_global_rect().encloses(Rect2(Vector2.ZERO, host.size)), "%s: el HUD no cubre la pantalla" % where)
			var arc: ArcMenu = ui.arc_menu()
			var arc_pivot: Vector2 = arc.get_global_transform() * arc.pivot()
			var hp: Vector2 = hud.get_global_transform() * hud.pivot()
			_check(arc.visible, "%s: el arco no se ve" % where)
			_check(hp.is_equal_approx(arc_pivot), "%s: el pivote del HUD %s no coincide con el del arco %s" % [where, hp, arc_pivot])
			var want_r: float = 506.0 if state in ["grid_util", "menu"] else 462.0
			_check(is_equal_approx(hud.dial_radius(), want_r), "%s: radio del HUD %s" % [where, hud.dial_radius()])
	# 9 PA máximos con 3 llenos: 9 pips, 3 encendidos.
	ui.left_handed = false
	ui.apply_hand()
	ui.set_stats(60, 100, 3, 9, 7, 12)
	_check(ui.player_hud().pip_count(&"pa") == 9, "el HUD debería tener 9 pips de PA")
	_check(ui.player_hud().lit_count(&"pa") == 3, "el HUD debería tener 3 PA encendidos")
	_check(ui.player_hud().pip_count(&"pm") == 12 and ui.player_hud().lit_count(&"pm") == 7, "pips de PM mal")
	_check(ui.player_hud().hp_value() == 60, "el HUD no guardó los PV")
	ui.set_stats(40, 100, 1, 9, 7, 12)
	await _wait(0.8)  # la cascada, el destello y la estela terminan solos
	_check(ui.player_hud().lit_count(&"pa") == 1, "el HUD no bajó los PA")
	_check(not ui.player_hud().is_processing(), "el HUD sigue animando de más")


## La zona del rival: dial en la esquina de arriba contraria a la mano, vida,
## nombre ajustado al arco y globo de diálogo.
func _check_rival(ui: DuelUI, host: Control) -> void:
	for left: bool in [false, true]:
		ui.left_handed = left
		ui.apply_hand()
		var tag: String = "zurdo" if left else "diestro"
		var dial: RivalDial = ui.rival_dial()
		await _wait(0.1)
		var p: Vector2 = dial.get_global_transform() * dial.pivot()
		_check(is_equal_approx(p.x, host.size.x if left else 0.0), "%s: el dial del rival no está en la esquina contraria %s" % [tag, p])
		_check(p.y >= 0.0 and p.y <= 16.0, "%s: el dial del rival no está arriba %s" % [tag, p])
		_check(dial.get_global_rect().encloses(Rect2(Vector2.ZERO, host.size)), "%s: el dial no cubre la pantalla" % tag)
		var arc_pivot: Vector2 = ui.arc_menu().get_global_transform() * ui.arc_menu().pivot()
		_check(not is_equal_approx(p.x, arc_pivot.x), "%s: el dial del rival está del lado de la mano" % tag)
	ui.left_handed = false
	ui.apply_hand()
	var d: RivalDial = ui.rival_dial()
	ui.set_rival("Lobo", 30, 40)
	_check(d.hp_value() == 30 and d.max_hp_value() == 40, "set_rival no actualizó la vida")
	ui.set_rival("Lobo", 12, 40)
	_check(d.hp_value() == 12, "set_rival no bajó la vida")
	await _wait(0.8)
	_check(not d.is_processing(), "el dial sigue animando de más")
	# Nombre: corto = 1 renglón; largo = 2; absurdo = recortado con "…".
	_check(d.name_lines() == PackedStringArray(["LOBO"]), "nombre corto: %s" % d.name_lines())
	_check(d.name_font_size() == 24, "nombre corto debería ir a 24, va a %d" % d.name_font_size())
	ui.set_rival("Lobo de ceniza", 12, 40)
	_check(d.name_lines().size() == 1 and d.name_font_size() >= 16, "'Lobo de ceniza': %s a %d" % [d.name_lines(), d.name_font_size()])
	ui.set_rival("Penitente de hierro de la mina vieja", 12, 40)
	_check(d.name_lines().size() == 2, "nombre largo debería ir en 2 renglones: %s" % d.name_lines())
	_check(not d.name_lines()[0].ends_with("…") and not d.name_lines()[1].ends_with("…"), "nombre largo no debería recortarse: %s" % d.name_lines())
	var absurd: String = ""
	for i: int in 12:
		absurd += "Abcde "
	ui.set_rival(absurd.strip_edges().substr(0, 60), 12, 40)
	_check(d.name_lines().size() <= 2 and d.name_lines()[d.name_lines().size() - 1].ends_with("…"), "nombre absurdo debería recortarse: %s" % d.name_lines())
	ui.set_rival("Lobo de ceniza", 12, 40)
	# Habla `Nombre: "texto"`: globo sin prefijo ni comillas; la lectura va al dial.
	ui.say("Lobo: \"Hola\"\n◆ Piedra: fuerte.")
	_check(ui.speech_text() == "Hola", "el globo dice '%s'" % ui.speech_text())
	_check(ui.narration_text() == "", "no debería haber narración: '%s'" % ui.narration_text())
	_check(d.reading_text == "◆ Piedra: fuerte.", "la lectura del dial: '%s'" % d.reading_text)
	_check(ui._bubble.visible, "el globo debería verse")
	var box: Rect2 = ui._bubble.box_rect()
	_check(absf(box.get_center().x - host.size.x * 0.5) < 1.0, "el globo no está centrado %s" % box)
	_check(box.position.y >= d.dial_radius(), "el globo tapa el dial %s" % box)
	# La lectura va a la derecha de la base, centrada en el eje del dial.
	var rr: Rect2 = d.reading_rect()
	_check(rr.position.x >= 236.0 + 12.0 - 0.5 and rr.end.x <= host.size.x - 16.0 + 0.5, "lectura fuera de su zona %s" % rr)
	_check(absf(rr.get_center().y - d.axis_y()) < 1.0, "la lectura no está en el eje del dial %s vs %s" % [rr, d.axis_y()])
	# Narración: sin globo, mismo lugar.
	ui.say("El carroñero chilla.\n◆ Piedra: débil.")
	_check(ui.speech_text() == "", "la narración no debería ir al globo: '%s'" % ui.speech_text())
	_check(ui.narration_text() == "El carroñero chilla.", "narración: '%s'" % ui.narration_text())
	_check(d.reading_text == "◆ Piedra: débil.", "la lectura de la narración: '%s'" % d.reading_text)
	_check(ui._bubble.visible and ui._bubble.box_rect() == Rect2(), "narración sin caja de globo")
	var nr: Rect2 = ui._bubble.narration_rect()
	_check(absf(nr.get_center().x - host.size.x * 0.5) < 1.0 and nr.position.y >= d.dial_radius(), "la narración está mal puesta %s" % nr)
	ui.say("El gólem cruje: se prepara.")
	_check(ui.narration_text() == "El gólem cruje: se prepara." and ui.speech_text() == "", "una línea con ':' sin comillas es narración")
	ui.say("◆ Piedra: sola.")
	_check(ui.speech_text() == "" and ui.narration_text() == "" and not ui._bubble.visible, "una lectura sola no debería dejar globo ni narración")
	ui.say("Eco sin prefijo")
	_check(ui.speech_text() == "" and ui.narration_text() == "Eco sin prefijo", "sin forma de habla es narración")
	ui.say("")
	_check(not ui._bubble.visible and ui.speech_text() == "" and ui.narration_text() == "", "say('') debería ocultar todo")
	ui.status("Cargando…")
	_check(d.status_text == "Cargando…", "el estado no llegó al dial")
	ui.status("")
	await _check_prompt(ui, host)
	await _check_hp_number(ui, host)
	# Vida: lo vacío crece desde arriba (el relleno queda anclado abajo).
	ui.left_handed = false
	ui.apply_hand()


## El aviso: siempre encima del arco (y la canción encima del aviso). No cruza
## el globo ni la base del jugador.
func _check_prompt(ui: DuelUI, host: Control) -> void:
	ui.set_rival("Lobo", 30, 40)
	ui.say("Lobo: \"La última vez cubriste a la izquierda, ¿te acuerdas?\"")
	ui.prompt("Tu turno. Elige qué hacer con tu piedra y tu espada.")
	for left: bool in [false, true]:
		ui.left_handed = left
		ui.apply_hand()
		for state: String in ["menu", "grid_arc", "grid_arc_bare", "grid_song", "spells", "block"]:
			match state:
				"block": ui.show_grid(DuelUI.Rows.TOP, false, false)
				"menu": ui.show_menu("fácil")
				"grid_arc": ui.show_grid(DuelUI.Rows.BOTH, true, true)
				"grid_arc_bare": ui.show_grid(DuelUI.Rows.BOTH, false, false)
				"grid_song":
					ui.show_grid(DuelUI.Rows.BOTH, false, false, true)
					ui.show_song([5, 2, 0, 3], 1, true)
				"spells": ui.show_spells([{"name": "Fuego", "cost": 4}], 9)
			await _wait(0.3)
			var where: String = "%s/%s" % ["zurdo" if left else "diestro", state]
			var pl: Label = ui.prompt_label()
			var pr: Rect2 = pl.get_global_rect()
			_check(Rect2(Vector2.ZERO, host.size).encloses(pr), "%s: el aviso se sale de la pantalla %s" % [where, pr])
			_check(pr.size.x <= 440.0 + 0.5, "%s: el aviso es muy ancho %s" % [where, pr])
			_check(pl.get_theme_font_size("font_size") == 22, "%s: tamaño del aviso" % where)
			_check(pl.get_line_count() <= 3 and pl.max_lines_visible == 3, "%s: más de 3 renglones" % where)
			var bubble: SpeechBubble = ui.bubble()
			var bb: Rect2 = bubble.box_rect()
			bb = bb.grow_individual(0.0, 0.0, 0.0, SpeechBubble.TAIL_H)
			_check(not pr.intersects(bb), "%s: el aviso cruza el globo %s vs %s" % [where, pr, bb])
			var hand_side: bool = pr.get_center().x > host.size.x * 0.5
			_check(hand_side != left, "%s: el aviso no está del lado de la mano %s" % [where, pr])
			var hud: PlayerHud = ui.player_hud()
			var hp: Vector2 = hud.get_global_transform() * hud.pivot()
			var reach: float = 506.0 if state in ["grid_arc", "menu"] else (500.0 if state == "block" else 462.0)
			var top: float = hp.y - reach
			_check(absf(pr.end.y - (top - 12.0)) < 1.0, "%s: el aviso debería terminar 12 px sobre la base (%s vs %s)" % [where, pr.end.y, top - 12.0])
			# Su caja no toca el arco de la base en ningún punto.
			var far: Vector2 = Vector2(pr.position.x if not left else pr.end.x, pr.end.y)
			_check(far.distance_to(hp) > reach, "%s: el aviso toca la base %s" % [where, far])
			if state == "grid_song":
				var sr: Rect2 = ui._song.get_global_rect()
				_check(ui._song.visible and not sr.intersects(pr), "%s: la canción cruza el aviso %s vs %s" % [where, sr, pr])
				_check(not sr.intersects(bb), "%s: la canción cruza el globo %s vs %s" % [where, sr, bb])
				_check(Rect2(Vector2.ZERO, host.size).encloses(sr), "%s: la canción se sale %s" % [where, sr])
				_check(sr.end.y <= pr.position.y, "%s: la canción no está sobre el aviso" % where)
				ui.hide_song()
	# El texto de 2 o 3 renglones no se corta: la caja cabe en su contenido.
	var texts: Array[String] = [
		"¡Turno de Carroñero! Bloquea del lado de la flecha cuando el aro llegue al círculo.",
		"¡Carroñero está cargando Golpe fuerte! El próximo turno pega fuerte: córtalo con Trueno o usa Égida.",
		"Corto.",
		"Tu turno. Elige qué hacer con tu piedra y tu espada, rápido."]
	for left: bool in [false, true]:
		ui.left_handed = left
		ui.apply_hand()
		for state: String in ["block", "menu"]:
			if state == "block":
				ui.show_grid(DuelUI.Rows.TOP, false, false)
			else:
				ui.show_menu("fácil")
			for ti: int in texts.size():
				var t: String = texts[ti]
				ui.prompt(t)
				await _wait(0.1)
				var pl2: Label = ui.prompt_label()
				var pr2: Rect2 = pl2.get_global_rect()
				var n: int = pl2.get_line_count()
				var where2: String = "%s/%s/%d car." % ["zurdo" if left else "diestro", state, t.length()]
				_check(n == [3, 3, 1, 2][ti], "%s: %d renglones (se esperaban %d)" % [where2, n, [3, 3, 1, 2][ti]])
				_check(pl2.get_visible_line_count() == n, "%s: el aviso se corta (%d de %d renglones visibles)" % [where2, pl2.get_visible_line_count(), n])
				_check(pr2.size.y >= n * float(pl2.get_line_height()) , "%s: la caja no cabe en su contenido %s" % [where2, pr2])
				_check(Rect2(Vector2.ZERO, host.size).encloses(pr2), "%s: el aviso se sale %s" % [where2, pr2])
				var hp2: Vector2 = ui.player_hud().get_global_transform() * ui.player_hud().pivot()
				var reach2: float = 500.0 if state == "block" else 506.0
				_check(absf(pr2.end.y - (hp2.y - reach2 - 12.0)) < 1.0, "%s: el aviso no termina 12 px sobre el radio %f" % [where2, reach2])
				_check(Vector2(pr2.position.x if not left else pr2.end.x, pr2.end.y).distance_to(hp2) > reach2, "%s: el aviso toca el aro" % where2)
	ui.say("")


## Número de PV del jugador: recto, dentro de pantalla, sin tocar la barra.
func _check_hp_number(ui: DuelUI, host: Control) -> void:
	ui.set_stats(100, 100, 3, 9, 5, 12)
	for left: bool in [false, true]:
		ui.left_handed = left
		ui.apply_hand()
		ui.show_menu("fácil")
		await _wait(0.3)
		var hud: PlayerHud = ui.player_hud()
		var r: Rect2 = hud.get_global_transform() * hud.number_rect()
		var where: String = "zurdo" if left else "diestro"
		_check(Rect2(Vector2.ZERO, host.size).encloses(r), "%s: el número de PV se sale de la pantalla %s" % [where, r])
		var hp: Vector2 = hud.get_global_transform() * hud.pivot()
		# Los 4 vértices quedan entre el botón central (118) y la barra (184).
		for c: Vector2 in [r.position, Vector2(r.end.x, r.position.y), Vector2(r.position.x, r.end.y), r.end]:
			_check(c.distance_to(hp) < 184.0, "%s: el número de PV toca la barra %s" % [where, r])
			_check(c.distance_to(hp) > 118.0, "%s: el número de PV toca el botón central %s" % [where, r])
		_check(r.end.y <= hp.y + 12.0, "%s: el número de PV baja del margen %s" % [where, r])
		# En el mismo lugar con el arco de atacar/bloquear.
		ui.show_grid(DuelUI.Rows.BOTH, true, true)
		await _wait(0.2)
		var r2: Rect2 = hud.get_global_transform() * hud.number_rect()
		_check(r2.is_equal_approx(r), "%s: el número de PV saltó entre menú y cuadrícula" % where)


## Feedback de golpes y recursos: estelas, cascada de PA/PM, números flotantes,
## sacudida, viñeta y chispas del toque.
func _check_feedback(ui: DuelUI, host: Control) -> void:
	ui.left_handed = false
	ui.apply_hand()
	ui.show_menu("fácil")
	var st: ControlSettings = ControlSettings.new()
	st.haptics_enabled = false
	ui.settings = st
	var d: RivalDial = ui.rival_dial()
	var hud: PlayerHud = ui.player_hud()
	await _wait(0.8)
	# Rival: bajar la vida activa la estela, que termina en el valor nuevo.
	ui.set_rival("Lobo", 40, 40)
	await _wait(0.8)
	_check(is_equal_approx(d.trail_value(), 40.0), "sin golpe no debería haber estela (%s)" % d.trail_value())
	ui.set_rival("Lobo", 22, 40)
	_check(d.trail_value() > 22.0 and d.is_processing(), "bajar la vida del rival no activó la estela")
	_check(ui.is_shaking(), "pegarle al rival no sacudió la pantalla")
	await _wait(0.2)
	_check(is_equal_approx(d.trail_value(), 40.0), "la estela debería quedarse en blanco 0.35 s (%s)" % d.trail_value())
	await _wait(0.8)
	_check(is_equal_approx(d.trail_value(), 22.0), "la estela no terminó en el valor nuevo (%s)" % d.trail_value())
	_check(not d.is_processing(), "el dial sigue procesando")
	_check(not ui.is_shaking(), "la sacudida no terminó")
	# Curar no deja estela.
	ui.set_rival("Lobo", 30, 40)
	_check(is_equal_approx(d.trail_value(), 30.0), "curar no debería dejar estela")
	# Jugador: estela, viñeta y temblor del número.
	ui.set_stats(30, 30, 4, 4, 5, 8)
	await _wait(0.8)
	ui.set_stats(12, 30, 4, 4, 5, 8)
	_check(hud.trail_value() > 12.0 and hud.is_processing(), "te pegan: no se activó la estela de PV")
	_check(ui.vignette().visible, "te pegan: no apareció la viñeta")
	await _wait(0.25)
	_check(ui.vignette().alpha() > 0.05, "la viñeta debería verse a mitad (%s)" % ui.vignette().alpha())
	await _wait(0.9)
	_check(is_equal_approx(hud.trail_value(), 12.0), "la estela de PV no terminó (%s)" % hud.trail_value())
	_check(not ui.vignette().visible, "la viñeta no se apagó")
	_check(not hud.is_processing(), "el HUD sigue procesando tras el golpe")
	# PA: gastar apaga de último a primero; recuperar enciende de primero a último.
	ui.set_stats(12, 30, 4, 4, 5, 8)
	await _wait(0.5)
	ui.set_stats(12, 30, 1, 4, 5, 8)
	_check(hud.lit_count(&"pa") == 1 and hud.pips_busy(), "gastar PA: la cascada no empezó")
	await _wait(0.8)
	_check(hud.lit_count(&"pa") == 1 and not hud.pips_busy() and not hud.is_processing(), "gastar PA: no terminó bien la cascada")
	ui.set_stats(12, 30, 3, 4, 5, 8)
	_check(hud.lit_count(&"pa") == 3 and hud.pips_busy(), "recuperar PA: la cascada no empezó")
	await _wait(0.8)
	_check(hud.lit_count(&"pa") == 3 and not hud.pips_busy() and not hud.is_processing(), "recuperar PA: no terminó bien la cascada")
	# float_text: crea un nodo que desaparece solo.
	var before: int = ui.get_child_count()
	ui.float_text("Fuego -8", Color.WHITE, 0)
	ui.float_text("¡Lo resiste!", Color.WHITE, 2)
	_check(ui.get_child_count() == before + 2, "float_text no creó los nodos")
	await _wait(1.1)
	_check(ui.get_child_count() == before, "float_text no se limpió solo")
	# Sacudida: con screen_shake = false nada se mueve; con true, vuelve al sitio.
	var pos0: Vector2 = ui.position
	st.screen_shake = false
	ui.set_rival("Lobo", 20, 40)
	ui.set_stats(5, 30, 3, 4, 5, 8)
	await _wait(0.07)
	_check(not ui.is_shaking() and ui.position == pos0, "con screen_shake apagado la pantalla se movió")
	st.screen_shake = true
	ui.set_rival("Lobo", 10, 40)
	_check(ui.is_shaking(), "con screen_shake encendido debería sacudir")
	await _wait(0.07)
	_check(ui.position != pos0, "la sacudida no movió el canvas")
	await _wait(0.4)
	_check(ui.position == pos0 and not ui.is_shaking(), "la sacudida no volvió a su sitio %s" % ui.position)
	# Cámara 3D: se sacude y regresa a su offset.
	var cam: Camera3D = Camera3D.new()
	cam.h_offset = 0.25
	host.add_child(cam)
	cam.make_current()
	ui.set_rival("Lobo", 5, 40)
	await _wait(0.07)
	_check(cam.h_offset != 0.25 or cam.v_offset != 0.0, "la sacudida no movió la cámara")
	_check(ui.position == pos0, "con cámara no debería moverse el canvas")
	await _wait(0.4)
	_check(is_equal_approx(cam.h_offset, 0.25) and is_equal_approx(cam.v_offset, 0.0), "la cámara no volvió a su offset")
	st.screen_shake = false
	ui.set_rival("Lobo", 2, 40)
	await _wait(0.07)
	_check(is_equal_approx(cam.h_offset, 0.25) and is_equal_approx(cam.v_offset, 0.0), "screen_shake=false movió la cámara")
	cam.queue_free()
	# Chispas y hundimiento del sector tocado; no cambian el hit-test.
	var arc: ArcMenu = ui.arc_menu()
	ui.show_menu("fácil")
	await _wait(0.6)
	_events.clear()
	await _tap(ui.menu_point(0))
	_check(_events == [[&"menu", 0]], "tocar con efectos emitió %s" % [_events])
	_check(arc.spark_count() == ArcMenu.SPARK_COUNT, "el toque no soltó %d chispas (%d)" % [ArcMenu.SPARK_COUNT, arc.spark_count()])
	_check(is_equal_approx(ArcMenu.press_scale(0.0), 1.0) and ArcMenu.press_scale(ArcMenu.PRESS_TIME) < 0.95 and absf(ArcMenu.press_scale(1.0) - 1.0) < 0.001, "curva del hundimiento")
	await _wait(0.5)
	_check(not arc.fx_active() and arc.spark_count() == 0 and not arc.is_processing(), "las chispas no se apagaron solas")
	_check(arc.pulse_index() == -1, "no debería latir nada")
	# Todo en reposo.
	await _wait(0.3)
	for n: Node in [d, hud, arc]:
		_check(not n.is_processing(), "%s sigue procesando" % n.name)


## Franjas de turno y carteles del final.
## QTE de bloqueo: la carga del sector sube con el tiempo, el toque rechazado
## bloquea ~0.3 s y cada tipo de feedback crea su efecto y lo limpia.
func _check_block_qte(ui: DuelUI, host: Control) -> void:
	ui.left_handed = false
	ui.apply_hand()
	ui.show_grid(DuelUI.Rows.TOP, false, false)
	await _wait(0.4)
	_check(ui.block_charge() == 0.0 and ui.block_charge_side() == -1, "qte: sin telegraph ya hay carga")
	ui.block_telegraph(2, 1.0, 0.25)
	var c0: float = ui.block_charge()
	await _wait(0.3)
	var c1: float = ui.block_charge()
	await _wait(0.3)
	var c2: float = ui.block_charge()
	_check(c0 < c1 and c1 < c2 and c2 < 1.0, "qte: la carga no sube (%f %f %f)" % [c0, c1, c2])
	_check(ui.block_charge_side() == 2, "qte: lado de la carga")
	ui.retarget(0)
	_check(ui.block_charge_side() == 0 and ui.block_charge() >= c2, "qte: retarget perdió el progreso")
	ui.block_press(0, true)
	_check(not ui.block_locked(0), "qte: un toque aceptado no debe bloquear")
	ui.block_press(1, false)
	_check(ui.block_locked(1) and not ui.block_locked(0), "qte: el toque rechazado no bloquea")
	await _wait(0.15)
	_check(ui.block_locked(1), "qte: el candado se soltó antes de tiempo")
	await _wait(0.25)
	_check(not ui.block_locked(1), "qte: el candado no se liberó a los 0.3 s")
	ui.clear_telegraph()
	_check(ui.block_charge() == 0.0 and ui.block_charge_side() == -1, "qte: clear_telegraph no detuvo la carga")
	for kind: StringName in [&"perfect", &"normal", &"fail"]:
		ui.block_telegraph(1, 1.0, 0.25)
		Engine.time_scale = 0.05  # el efecto debe verse aunque Duel congele el tiempo
		ui.block_feedback(1, kind)
		_check(ui.block_charge_side() == -1, "qte: %s no terminó la carga" % kind)
		_check(ui.block_fx_active(), "qte: %s no creó su efecto" % kind)
		_check((ui.block_fx_label() != null) == (kind == &"perfect"), "qte: %s texto ¡PERFECTO! incorrecto" % kind)
		await get_tree().create_timer(0.1, true, false, true).timeout
		Engine.time_scale = 1.0
		await _wait(0.75)
		_check(not ui.block_fx_active(), "qte: %s no limpió su efecto" % kind)
		_check(ui.arc_menu().position == Vector2.ZERO, "qte: %s dejó el arco movido" % kind)
	ui.show_menu("difícil")


## Turno del rival: los 3 sectores de bloqueo van en el aro de afuera (r 374-500,
## ~1.6 veces el grosor de 80), los 3 de ataque siguen en el aro de adentro
## (r 220-340) oscurecidos y sin respuesta, y la línea de PA/PM (r 344-366) queda
## libre entre los dos. Con las dos filas a la vez el arco queda normal.
func _check_block_layout(ui: DuelUI, host: Control) -> void:
	_check(is_equal_approx(ArcMenu.RING_IN[4], 374.0) and is_equal_approx(ArcMenu.RING_OUT[4], 500.0), "bloqueo: el aro no es r 374-500")
	var thick: float = (ArcMenu.RING_OUT[4] - ArcMenu.RING_IN[4]) / (ArcMenu.RING_OUT[1] - ArcMenu.RING_IN[1])
	_check(thick > 1.5 and thick < 1.7, "bloqueo: el grosor no es ~1.6 veces (%f)" % thick)
	for left: bool in [false, true]:
		ui.left_handed = left
		ui.apply_hand()
		var tag: String = "zurdo" if left else "diestro"
		var arc: ArcMenu = ui.arc_menu()
		ui.show_grid(DuelUI.Rows.TOP, false, false)
		await _wait(0.5)
		var pivot: Vector2 = arc.get_global_transform() * arc.pivot()
		_check(arc.entry_count() == 6, "%s: bloqueo: %d sectores (3 de bloqueo + 3 de ataque)" % [tag, arc.entry_count()])
		# Las barritas de PA/PM no se solapan con el aro de bloqueo ni con el de ataque.
		var seg: Vector2 = ui.player_hud()._geo().seg
		_check(seg.y < ArcMenu.RING_IN[4] and seg.x > ArcMenu.RING_OUT[0], "%s: bloqueo: las barritas (r %s) se solapan con los aros" % [tag, seg])
		for kind: StringName in [&"pa", &"pm"]:
			for i: int in ui.player_hud().pip_count(kind):
				var sr: Rect2 = ui.player_hud().segment_rect_global(kind, i)
				for c: Vector2 in [sr.position, sr.end, Vector2(sr.position.x, sr.end.y), Vector2(sr.end.x, sr.position.y)]:
					_check(c.distance_to(pivot) < 500.0, "%s: bloqueo: la barrita %s %d se sale %s" % [tag, kind, i, sr])
		var xs: Array[float] = []
		for side: int in 3:
			var idx: int = ui._block_index(side)
			_check(idx >= 0 and int(arc._entries[idx].ring) == 4, "%s: bloqueo: el lado %d no usa el aro 4" % [tag, side])
			var pt: Vector2 = ui.point_for(&"cell", side)
			xs.append(pt.x)
			var r: float = pt.distance_to(pivot)
			_check(is_equal_approx(r, 437.0), "%s: bloqueo: point_for(cell,%d) no apunta al centro del sector (r=%f)" % [tag, side, r])
			_events.clear()
			await _tap(pt)
			_check(_events == [[&"cell", side]], "%s: bloqueo: tocar el lado %d emitió %s" % [tag, side, _events])
			var dir: Vector2 = (pt - pivot).normalized()
			for rr: float in [385.0, 490.0]:
				_events.clear()
				await _tap(pivot + dir * rr)
				_check(_events == [[&"cell", side]], "%s: bloqueo: tocar el lado %d a r=%f emitió %s" % [tag, side, rr, _events])
			# Entre los dos aros (donde van las barritas) no hay toque.
			_events.clear()
			await _tap(pivot + dir * 357.0)
			_check(_events.is_empty(), "%s: bloqueo: tocar la línea de PA/PM emitió %s" % [tag, _events])
		_check(xs[0] < xs[1] and xs[1] < xs[2], "%s: bloqueo: orden izq/centro/der %s" % [tag, xs])
		# Celdas de ataque: están en el aro de adentro, apagadas, y no emiten.
		for cell: int in [3, 4, 5]:
			var idx: int = ui._arc_map.find([&"cell", cell])
			_check(idx >= 0 and int(arc._entries[idx].ring) == 0 and bool(arc._entries[idx].disabled), "%s: bloqueo: la celda de ataque %d no está apagada en el aro de adentro" % [tag, cell])
			var pt: Vector2 = ui.point_for(&"cell", cell)
			var r: float = pt.distance_to(pivot)
			_check(r > 220.0 and r < 340.0 and Rect2(Vector2.ZERO, host.size).has_point(pt), "%s: bloqueo: la celda de ataque %d cae en r=%f" % [tag, cell, r])
			_events.clear()
			await _tap(pt)
			_check(_events.is_empty(), "%s: bloqueo: la celda de ataque %d emitió %s" % [tag, cell, _events])
		# Sin franja "Terminar turno" (r 458-500) que choque con el aro.
		_check(not ui.player_hud().strip, "%s: bloqueo: hay franja en el turno del rival" % tag)
		for e: Dictionary in arc._entries:
			_check(int(e.ring) != 3, "%s: bloqueo: hay una franja de Terminar turno" % tag)
		# La carga y la ventana perfecta se dibujan sobre el sector nuevo.
		ui.block_telegraph(1, 1.0, 0.25)
		await _wait(0.2)
		var cidx: int = ui._block_index(1)
		_check(cidx >= 0 and int(arc._entries[cidx].ring) == 4, "%s: bloqueo: la carga no usa el sector de bloqueo" % tag)
		ui.clear_telegraph()
		# Las barritas de PA/PM siguen en una capa encima del arco.
		var bars: Control = ui.player_hud().overlay()
		_check(bars.get_parent() == ui and bars.get_index() > arc.get_index(), "%s: las barras de PA/PM no van encima del arco" % tag)
		# Con la franja de terminar turno el bloqueo no se agranda (chocaría con r 458-500).
		ui.show_grid(DuelUI.Rows.TOP, false, true)
		_check(int(arc._entries[ui._arc_map.find([&"cell", 0])].ring) == 1, "%s: con franja el bloqueo debería quedar en el aro 1" % tag)
		# Con las dos filas: el arco normal de 6 celdas, bloqueo en el aro 1.
		ui.show_grid(DuelUI.Rows.BOTH, false, false)
		_check(arc.entry_count() == 6, "%s: BOTH debería dejar 6 celdas, hay %d" % [tag, arc.entry_count()])
		_check(int(arc._entries[ui._arc_map.find([&"cell", 0])].ring) == 1, "%s: BOTH: el bloqueo debería quedar en el aro 1" % tag)
		ui.show_grid(DuelUI.Rows.BOTTOM, false, false)
		_check(arc.entry_count() == 6, "%s: BOTTOM debería dejar 6 celdas, hay %d" % [tag, arc.entry_count()])
		# set_rows cambia de aro sin volver a mostrar la cuadrícula.
		ui.show_grid(DuelUI.Rows.BOTH, false, false)
		ui.set_rows(DuelUI.Rows.TOP)
		_check(arc.entry_count() == 6 and int(arc._entries[ui._arc_map.find([&"cell", 0])].ring) == 4, "%s: set_rows(TOP) no pasó al aro de bloqueo" % tag)
		ui.set_rows(DuelUI.Rows.BOTTOM)
		_check(arc.entry_count() == 6 and int(arc._entries[ui._arc_map.find([&"cell", 0])].ring) == 1, "%s: set_rows(BOTTOM) no volvió al aro 1" % tag)
		# Las canciones (neutral) en TOP no son bloqueo.
		ui.show_grid(DuelUI.Rows.TOP, false, false, true)
		_check(arc.entry_count() == 6 and int(arc._entries[0].ring) in [0, 1], "%s: la canción cambió de layout" % tag)
	ui.show_menu("difícil")


## Fila de casillas del aviso: preview crea la fila, telegraph marca la actual,
## retarget cambia la flecha, un golpe suelto es una sola casilla y la fila se
## oculta al terminar (sin desaparecer entre golpes de un combo).
func _check_telegraph(ui: DuelUI) -> void:
	var tv: TelegraphView = ui.telegraph_view()
	ui.show_grid(DuelUI.Rows.TOP, false, false)
	await _wait(0.3)
	_check(tv.arrow_side() == -1 and tv.cell_count() == 0 and not tv.row_visible(), "fila: hay casillas antes del aviso")
	# Ya no hay flecha grande flotante: ni constantes ni dibujo fuera de la fila.
	var consts: Dictionary = (tv.get_script() as GDScript).get_script_constant_map()
	_check(not consts.has("ARROW_Y"), "fila: sigue la flecha grande flotante (ARROW_Y)")
	for prop: Dictionary in tv.get_property_list():
		_check(not String(prop.name) in ["_elapsed", "_windup", "_perfect"], "fila: el telegrafiado todavía marca tiempo (%s)" % prop.name)
	# Combo de 2 golpes.
	var sides: Array[int] = [2, 0]
	ui.preview(sides)
	_check(tv.cell_count() == 2 and tv.preview_sides() == sides, "fila: preview de 2 lados no creó 2 casillas (%d)" % tv.cell_count())
	_check(tv.combo_text() == "COMBO x2" and tv.current_index() == -1, "fila: texto de combo o casilla actual tras el preview")
	await _wait(0.3)
	var host_h: float = ui.size.y
	var row: Rect2 = tv.row_rect()
	var t0: Rect2 = tv.tile_rect(0)
	var t1: Rect2 = tv.tile_rect(1)
	_check(is_equal_approx(t0.size.x, 100.0) and is_equal_approx(t0.size.y, 100.0), "fila: la casilla no mide 100 px %s" % t0)
	_check(absf((t0.get_center().y) / host_h - 0.32) < 0.02, "fila: el alto de la fila no está en ~32%% (%f)" % (t0.get_center().y / host_h))
	_check(absf((t0.position.x + t1.end.x) * 0.5 - ui.size.x * 0.5) < 1.0, "fila: no está centrada")
	_check(t0.end.x < t1.position.x, "fila: las casillas se tocan")
	_check(ui.get_rect().encloses(row), "fila: se sale de la pantalla %s" % row)
	# Golpe 1: su casilla es la actual; la 2 se atenúa.
	ui.telegraph(2, 1.0, 0.25, false)
	_check(tv.current_index() == 0 and tv.arrow_side() == 2 and not tv.is_feint(), "fila: telegraph no marcó la casilla 1")
	_check(tv.cell_side(0) == 2 and tv.cell_side(1) == 0 and not tv.cell_resolved(0), "fila: lados de las casillas")
	await _wait(0.3)
	_check(tv.arrow_side() == 2 and tv.row_visible(), "fila: cambió sola")
	# Impacto: la casilla 1 queda resuelta y la fila sigue (hay golpes por venir).
	ui.clear_telegraph()
	ui.block_feedback(2, &"normal")
	_check(tv.cell_resolved(0) and tv.cell_result(0) == &"normal" and tv.current_index() == -1, "fila: el golpe 1 no quedó resuelto")
	await _wait(1.2)
	_check(tv.row_visible() and tv.cell_count() == 2, "fila: desapareció entre golpes del combo")
	# Golpe 2 con finta: casilla 2 actual, "?" mientras dure; retarget cambia la flecha.
	ui.telegraph(0, 1.0, 0.25, true)
	_check(tv.current_index() == 1 and tv.is_feint(), "fila: la finta no se marcó en la casilla 2")
	ui.retarget(1)
	_check(tv.cell_side(1) == 1 and tv.arrow_side() == 1 and not tv.is_feint(), "fila: retarget no cambió la flecha")
	ui.clear_telegraph()
	_check(tv.cell_resolved(1) and tv.cell_resolved(0), "fila: el golpe 2 no quedó resuelto")
	await _wait(0.4)
	_check(tv.row_visible(), "fila: se ocultó antes de HIDE_DELAY")
	await _wait(1.0)
	_check(not tv.row_visible() and tv.cell_count() == 0 and not tv.is_processing(), "fila: no se ocultó al terminar el combo")
	# Golpe suelto: una sola casilla, sin texto de combo; finta con "?".
	ui.telegraph(1, 1.0, 0.25, true)
	_check(tv.cell_count() == 1 and tv.combo_text().is_empty() and tv.current_index() == 0, "fila: el golpe suelto no creó 1 casilla sin combo")
	_check(tv.is_feint() and tv.arrow_side() == 1, "fila: la finta suelta no se marcó")
	_check(tv.preview_sides().is_empty(), "fila: un golpe suelto tiene preview")
	await _wait(0.3)
	_check(absf(tv.tile_rect(0).get_center().x - ui.size.x * 0.5) < 1.0, "fila: la casilla suelta no está centrada")
	ui.clear_telegraph()
	await _wait(1.2)
	_check(not tv.row_visible() and tv.cell_count() == 0, "fila: el golpe suelto no ocultó la fila")
	# Un golpe extra tras un combo (sin preview) arma una fila nueva de una casilla.
	ui.preview([0, 1] as Array[int])
	ui.telegraph(0, 1.0, 0.25)
	ui.clear_telegraph()
	ui.telegraph(1, 1.0, 0.25)
	ui.clear_telegraph()
	await _wait(0.2)
	ui.telegraph(2, 1.0, 0.25)
	_check(tv.cell_count() == 1 and tv.current_index() == 0 and tv.combo_text().is_empty(), "fila: el golpe extra no armó una casilla nueva")
	# Sin golpe en curso, clear_telegraph (inicio o fin del duelo) oculta la fila.
	ui.clear_telegraph()
	ui.clear_telegraph()
	await _wait(0.5)
	_check(not tv.row_visible(), "fila: clear_telegraph sin golpe no la ocultó")
	# El seguro: un preview que nunca recibe golpes se funde solo.
	ui.preview([1, 2] as Array[int])
	await _wait(TelegraphView.IDLE_HIDE + 0.6)
	_check(not tv.row_visible(), "fila: el preview sin golpes no se fundió")
	# Cambiar de menú oculta la fila; el cartel final también.
	ui.preview([1, 2] as Array[int])
	ui.show_menu("difícil")
	await _wait(0.5)
	_check(not tv.row_visible(), "fila: show_menu no la ocultó")
	ui.telegraph(1, 1.0, 0.25)
	ui.banner("¡VICTORIA!")
	_check(not tv.row_visible(), "fila: el cartel final no la ocultó")
	ui.banner("")
	# La fila queda entre los carteles (bajo ellos) y sobre el HUD.
	_check(tv.get_index() > ui.player_hud().overlay().get_index() and tv.get_index() < ui.end_banner().get_index() and tv.get_index() < ui.turn_banner().get_index(), "fila: orden de capas incorrecto")
	ui.clear_telegraph()


## Cartel final a pantalla completa: HUD fuera, velo de borde a borde y notas dentro.
func _check_end_screen(host: Control) -> void:
	# Dentro de un contenedor con márgenes (como SafeArea): el velo no debe heredarlos.
	var margin: MarginContainer = MarginContainer.new()
	margin.size = host.size
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 60)
	host.add_child(margin)
	var ui: DuelUI = DuelUI.new()
	margin.add_child(ui)
	ui.show()
	ui.set_stats(20, 30, 3, 4, 5, 8)
	ui.set_rival("El carroñero", 0, 40)
	ui.show_menu()
	await _wait(0.3)
	var eb: Control = ui.end_banner()
	var vr: Rect2 = get_viewport().get_visible_rect()
	_check(not ui.get_global_rect().encloses(vr), "fin: el padre ya cubre la pantalla (la prueba no sirve)")
	for text: String in ["¡VICTORIA!", "Caíste...", "Huiste"]:
		ui.banner(text)
		ui.say("El carroñero se deshace en harapos.")
		ui.prompt("Botín: Poción.")
		await _wait(0.7)
		_check(ui.hud_alpha() < 0.01, "fin %s: el HUD sigue visible (alfa %f)" % [text, ui.hud_alpha()])
		_check(ui.rival_dial().modulate.a < 0.01, "fin %s: el dial del rival sigue visible" % text)
		_check(ui.bubble().modulate.a < 0.01 and ui.prompt_label().modulate.a < 0.01, "fin %s: el globo o el aviso siguen visibles" % text)
		_check(not ui.arc_menu().visible, "fin %s: el arco sigue visible" % text)
		_check(eb.call("veil_rect").encloses(vr), "fin %s: el velo %s no cubre la pantalla %s" % [text, eb.call("veil_rect"), vr])
		_check(eb.get_global_rect().encloses(vr), "fin %s: el cartel %s no cubre la pantalla" % [text, eb.get_global_rect()])
		_check(eb.call("notes_visible") and eb.call("notes_text") == "El carroñero se deshace en harapos.\nBotín: Poción.", "fin %s: notas '%s'" % [text, eb.call("notes_text")])
		_check(ui.speech_text().is_empty() and ui.narration_text().is_empty(), "fin %s: la narración sigue en su sitio normal" % text)
		ui.banner("")
		_check(ui.hud_alpha() == 1.0 and ui.rival_dial().modulate.a == 1.0 and ui.prompt_label().modulate.a == 1.0, "fin %s: no se restauró el HUD" % text)
		_check(not eb.call("notes_visible"), "fin %s: las notas siguen tras quitar el cartel" % text)
	# Viñeta, destello y franja de turno: también de borde a borde.
	ui.banner("")
	ui.vignette().call("pulse")
	ui.flash(Color.WHITE, 0.3)
	ui.show_menu()
	await _wait(0.05)
	_check(ui.vignette().get_global_rect().encloses(vr), "fx: la viñeta %s no cubre la pantalla %s" % [ui.vignette().get_global_rect(), vr])
	_check(ui.flash_rect().get_global_rect().encloses(vr), "fx: el destello %s no cubre la pantalla" % ui.flash_rect().get_global_rect())
	_check(ui.turn_banner().get_global_rect().encloses(vr), "fx: la franja de turno %s no cubre la pantalla" % ui.turn_banner().get_global_rect())
	for fx: Control in [ui.vignette(), ui.flash_rect(), ui.turn_banner()]:
		_check(fx.mouse_filter == Control.MOUSE_FILTER_IGNORE, "fx: %s captura toques" % fx.name)
	# Ocultar el DuelUI también restaura (el HUD se reutiliza en el siguiente duelo).
	ui.banner("Huiste")
	await _wait(0.5)
	ui.hide()
	_check(ui.hud_alpha() == 1.0 and ui.rival_dial().modulate.a == 1.0, "fin: hide() no restauró el HUD")
	margin.queue_free()


func _check_banners(host: Control) -> void:
	var ui: DuelUI = DuelUI.new()
	host.add_child(ui)
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.show()
	_events.clear()
	ui.event.connect(func(kind: StringName, value: int) -> void: _events.append([kind, value]))
	ui.set_stats(20, 30, 3, 4, 5, 8)
	ui.set_rival("Lobo", 30, 40)
	await _wait(0.1)
	var tb: Control = ui.turn_banner()
	var eb: Control = ui.end_banner()
	_check(ui.turn_owner() == &"" and not tb.visible and not eb.visible, "banners: no deberían verse al inicio")
	ui.show_menu()
	_check(ui.turn_owner() == &"player" and tb.visible, "banners: show_menu no lanzó el banner del jugador")
	_check(tb.call("text") == "TU TURNO" and tb.call("sub_text") == "3 PA · 5 PM", "banners: texto del jugador %s / %s" % [tb.call("text"), tb.call("sub_text")])
	_check(tb.mouse_filter == Control.MOUSE_FILTER_IGNORE, "banners: el banner captura toques")
	# El arco responde durante el banner.
	await _wait(0.25)
	_check(tb.visible, "banners: el banner del jugador no sigue a los 0.25 s")
	_events.clear()
	await _tap(ui.menu_point(0))
	_check(_events == [[&"menu", 0]], "banners: tocar con el banner activo emitió %s" % [_events])
	# Segundo show_menu del mismo turno: no relanza.
	await _wait(0.8)
	_check(not tb.visible and not tb.call("running") and not tb.is_processing(), "banners: el banner del jugador no se apagó")
	ui.show_menu()
	_check(not tb.visible, "banners: un segundo show_menu relanzó el banner")
	# Turno del rival.
	ui.show_grid(DuelUI.Rows.TOP, false, false)
	_check(ui.turn_owner() == &"rival" and tb.visible and tb.call("kind") == &"rival", "banners: no salió el banner del rival")
	_check(tb.call("text") == "TURNO DE LOBO" and tb.call("sub_text") == "", "banners: texto del rival '%s'" % tb.call("text"))
	_events.clear()
	await _tap(ui.point_for(&"cell", 1))
	_check(_events.size() == 1, "banners: tocar con el banner del rival emitió %s" % [_events])
	await _wait(0.8)
	_check(not tb.visible, "banners: el banner del rival no se apagó")
	ui.show_grid(DuelUI.Rows.TOP, false, false)
	_check(not tb.visible, "banners: la cuadrícula del rival se relanzó")
	ui.set_rival("El carroñero", 30, 40)
	ui.show_menu()
	await _wait(0.1)
	ui.show_grid(DuelUI.Rows.TOP, false, false)
	_check(tb.call("text") == "TURNO DEL CARROÑERO", "banners: artículo El '%s'" % tb.call("text"))
	ui.set_rival("La bruja", 30, 40)
	ui.show_menu()
	ui.show_grid(DuelUI.Rows.TOP, false, false)
	_check(tb.call("text") == "TURNO DE LA BRUJA", "banners: artículo La '%s'" % tb.call("text"))
	# Una banda nueva reemplaza a la vieja.
	ui.show_menu()
	_check(tb.call("kind") == &"player" and tb.call("text") == "TU TURNO", "banners: la nueva no reemplazó")
	# Carteles del final.
	await _wait(0.9)
	ui.banner("¡VICTORIA!")
	_check(eb.visible and eb.call("kind") == &"win" and eb.call("title") == "¡VICTORIA!", "banners: cartel de victoria")
	_check(not tb.visible, "banners: el cartel final no quitó la franja")
	await _wait(0.5)
	_check(not ui.arc_menu().visible, "banners: el arco sigue visible con el cartel")
	ui.banner("")
	_check(not eb.visible and eb.call("title") == "", "banners: banner('') no quitó el cartel")
	ui.banner("Caíste...")
	_check(eb.call("kind") == &"lose" and eb.call("title") == "CAÍSTE", "banners: cartel de derrota")
	ui.banner("Huiste")
	_check(eb.call("kind") == &"flee" and eb.call("title") == "HUISTE", "banners: cartel de huida")
	await _wait(0.6)
	ui.banner("¡VICTORIA!")
	ui.banner("")
	await _wait(0.5)
	_check(not eb.call("running") and not eb.is_processing() and not tb.is_processing(), "banners: siguen animando")
	ui.banner("Huiste")
	await _wait(0.8)
	_check(not eb.call("running"), "banners: el cartel de huida sigue animando")
	ui.hide()
	_check(not eb.visible and not tb.visible, "banners: hide() no limpió")
	ui.show()
	_check(ui.turn_owner() == &"", "banners: show() no reinició el dueño del turno")
	ui.queue_free()


## Toca un punto global (como el pulgar): ScreenTouch abajo y arriba.
## La ronda del rival: layout BOTH (escudos afuera, espadas activas adentro), fila
## de casillas por beat_index, carga naranja de las aperturas, tachas de colores,
## cartel del resultado y qué pasa si el jugador muere (no llega round_result).
func _check_round(ui: DuelUI, host: Control) -> void:
	var arc: ArcMenu = ui.arc_menu()
	var tv: TelegraphView = ui.telegraph_view()
	var kinds: Array[StringName] = [&"strike", &"opening", &"strike", &"opening", &"strike"]
	ui.set_rival("Carroñero", 30, 40)
	for left: bool in [false, true]:
		ui.left_handed = left
		ui.apply_hand()
		var tag: String = "ronda %s" % ("zurdo" if left else "diestro")
		ui.show_menu("fácil")
		await _wait(0.2)
		ui.show_grid(DuelUI.Rows.BOTH, false, false)
		_check(int(arc._entries[ui._arc_map.find([&"cell", 0])].ring) == 1, "%s: sin round_start BOTH no es de ronda" % tag)
		ui.round_start(kinds)
		await _wait(0.4)
		_check(ui.turn_owner() == &"rival" and ui.turn_banner().visible, "%s: round_start no lanzó la franja del rival" % tag)
		_check(tv.cell_count() == 5 and tv.current_index() == -1, "%s: la fila debería tener 5 casillas sin actual (%d)" % [tag, tv.cell_count()])
		for i: int in 5:
			_check(tv.cell_kind(i) == kinds[i], "%s: casilla %d es %s" % [tag, i, tv.cell_kind(i)])
		_check(tv.label_text().is_empty() and tv.combo_text().is_empty(), "%s: texto de la ronda %s" % [tag, tv.label_text()])
		_check_round_layout(ui, arc, tag)
		# El orden inverso (round_start antes de show_grid) da el mismo layout.
		ui.show_grid(DuelUI.Rows.BOTH, false, false)
		_check_round_layout(ui, arc, tag + " (show_grid después)")
		_check(tv.cell_count() == 5, "%s: show_grid(BOTH) borró la fila de la ronda" % tag)
		# Beat 0: golpe (escudo). El aviso llega antes que block_telegraph.
		ui.telegraph(2, 0.7, 0.2, false)
		ui.block_telegraph(2, 0.7, 0.2, 0)
		_check(tv.current_index() == 0 and tv.arrow_side() == 2, "%s: beat 0 no marcó la casilla 0 (%d)" % [tag, tv.current_index()])
		_check(not ui.charge_is_opening() and arc.charge_index() == ui._arc_map.find([&"cell", 2]), "%s: la carga del golpe no va en el escudo del lado" % tag)
		ui.clear_telegraph()
		ui.block_feedback(2, &"perfect")
		_check(tv.cell_resolved(0) and tv.cell_result(0) == &"perfect" and tv.current_index() == -1, "%s: beat 0 debería quedar perfecto" % tag)
		_check(tv.row_visible(), "%s: la fila se ocultó entre beats" % tag)
		# Beat 1: apertura de la izquierda (celda 3).
		ui.opening_telegraph(0, 0.7, 0.35, 1)
		await _wait(0.3)
		_check(tv.current_index() == 1 and tv.arrow_side() == 0, "%s: beat 1 no marcó la casilla 1 (%d)" % [tag, tv.current_index()])
		_check(ui.charge_is_opening() and arc.charge_index() == ui._arc_map.find([&"cell", 3]), "%s: la carga no va en el sector de espada del lado" % tag)
		_check(arc.charge_color() == CombatStyle.MELEE, "%s: la carga de la apertura no es naranja" % tag)
		_check(ui.block_charge() > 0.2 and ui.block_charge() < 1.0, "%s: la carga no avanza (%f)" % [tag, ui.block_charge()])
		ui.opening_press(0, false)
		_check(ui.block_locked(0), "%s: opening_press rechazado no bloqueó el sector" % tag)
		await _wait(0.45)
		ui.opening_feedback(0, true)
		_check(tv.cell_resolved(1) and tv.cell_result(1) == &"hit", "%s: la apertura acertada no quedó en verde" % tag)
		_check(arc.charge_index() == -1 and arc.spark_count() > 0, "%s: el acierto no soltó chispas / no apagó la carga" % tag)
		_check(ui.block_fx_active(), "%s: el acierto no destella" % tag)
		# Beat 2: golpe con finta que cambia de lado.
		ui.telegraph(0, 0.7, 0.2, true)
		ui.block_telegraph(0, 0.7, 0.2, 2)
		_check(tv.current_index() == 2 and tv.is_feint(), "%s: beat 2 debería ser una finta en la casilla 2" % tag)
		ui.retarget(2)
		_check(tv.arrow_side() == 2 and not tv.is_feint(), "%s: retarget no cambió la flecha" % tag)
		ui.clear_telegraph()
		ui.block_feedback(2, &"fail")
		_check(tv.cell_result(2) == &"fail", "%s: el golpe recibido debería quedar en rojo" % tag)
		# Beat 3: apertura que se cierra sin toque: fallo gris, sin sacudida.
		ui.opening_telegraph(2, 0.7, 0.35, 3)
		_check(tv.current_index() == 3 and arc.charge_index() == ui._arc_map.find([&"cell", 5]), "%s: beat 3 no cargó la espada de la derecha" % tag)
		ui.opening_feedback(2, false)
		_check(tv.cell_result(3) == &"miss" and not ui.is_shaking(), "%s: la apertura fallada debería quedar en rojo sin sacudida" % tag)
		# Golpe fuera de la ronda (beat_index -1): no toca la fila.
		ui.telegraph(1, 0.3, 0.1, false)
		ui.block_telegraph(1, 0.3, 0.1, -1)
		_check(tv.cell_count() == 5 and tv.current_index() == -1, "%s: un golpe extra alteró la fila" % tag)
		ui.clear_telegraph()
		ui.block_feedback(1, &"normal")
		_check(tv.cell_result(2) == &"fail" and tv.cell_result(3) == &"miss", "%s: un golpe extra pisó la marca de otra casilla" % tag)
		# Beat 4 y fin.
		ui.telegraph(1, 0.3, 0.1, false)
		ui.block_telegraph(1, 0.3, 0.1, 4)
		ui.clear_telegraph()
		ui.block_feedback(1, &"normal")
		_check(tv.cell_result(4) == &"normal" and tv.label_text().is_empty(), "%s: beat 4 / sin texto de ronda al final (%s)" % [tag, tv.label_text()])
		_check(ui.round_result_node() == null, "%s: había cartel antes de round_result" % tag)
		ui.round_result(0.8, 1.5)
		await _wait(0.2)
		var fx: Control = ui.round_result_node()
		_check(fx != null, "%s: round_result no creó el cartel" % tag)
		if fx != null:
			var texts: Array[String] = []
			var colors: Dictionary = {}
			for l: Node in fx.find_children("*", "Label", true, false):
				texts.append((l as Label).text)
				colors[(l as Label).text] = (l as Label).get_theme_color("font_color")
			_check(texts == ["80%", "x1.5", "a tu siguiente ataque"], "%s: textos del cartel %s" % [tag, texts])
			_check(colors.get("x1.5") == DuelUI.PERFECT_GOLD, "%s: x1.5 debería ser dorado" % tag)
			_check(fx.get_global_rect().position.y >= tv.get_global_rect().position.y, "%s: el cartel está fuera de lugar" % tag)
		_check(tv.row_visible(), "%s: la fila tachada debería seguir viéndose con el cartel" % tag)
		_check(ui.prompt_label().modulate.a < 0.05, "%s: el aviso debería ocultarse durante el cartel" % tag)
		await _wait(1.3)
		_check(ui.round_result_node() == null, "%s: el cartel no se limpió" % tag)
		_check(not tv.row_visible(), "%s: la fila no se ocultó tras el resultado" % tag)
		ui.prompt("Tu turno")
		_check(ui.prompt_label().modulate.a > 0.99, "%s: un aviso nuevo debería volver a mostrarse" % tag)
		# Colores de x<1 y x1.
		for pair: Array in [[0.5, "x0.5", DuelUI.RESULT_RED], [1.0, "x1", Color.WHITE]]:
			ui.round_result(0.3, float(pair[0]))
			var node: Control = ui.round_result_node()
			var found: bool = false
			for l: Node in node.find_children("*", "Label", true, false):
				if (l as Label).text == pair[1]:
					found = true
					_check((l as Label).get_theme_color("font_color") == pair[2], "%s: color de %s" % [tag, pair[1]])
			_check(found, "%s: no salió %s" % [tag, pair[1]])
		await _wait(1.2)
		# Si el jugador muere no llega round_result: el cartel final oculta la fila.
		ui.show_grid(DuelUI.Rows.BOTH, false, false)
		ui.round_start(kinds)
		ui.telegraph(1, 0.7, 0.2, false)
		ui.block_telegraph(1, 0.7, 0.2, 0)
		ui.banner("CAÍSTE")
		_check(not tv.row_visible() and ui.round_result_node() == null, "%s: el cartel final no ocultó la fila" % tag)
		ui.banner("")
		# Y _reset_arc (otro menú) también la suelta.
		ui.show_grid(DuelUI.Rows.BOTH, false, false)
		ui.round_start(kinds)
		ui.show_menu("fácil")
		_check(not tv.row_visible() and not ui.round_active(), "%s: show_menu no cerró la ronda" % tag)
		await _wait(0.4)
	ui.show_menu("difícil")


## La fase de muestra de la ronda: casillas oscuras sin flecha, round_show una por
## una (con finta, marcador de carga y golpe cargado), el arco oscurecido que se
## puede tocar sin emitir, "¡AHORA!", el llenado de la casilla igual a la carga del
## sector y la compatibilidad con un Duel que no manda round_show ni round_go.
func _check_round_show(ui: DuelUI, host: Control) -> void:
	var arc: ArcMenu = ui.arc_menu()
	var tv: TelegraphView = ui.telegraph_view()
	var kinds: Array[StringName] = [&"strike", &"opening", &"charge", &"charged", &"strike"]
	ui.set_rival("Carroñero", 30, 40)
	for left: bool in [false, true]:
		ui.left_handed = left
		ui.apply_hand()
		var tag: String = "muestra %s" % ("zurdo" if left else "diestro")
		ui.show_menu("fácil")
		await _wait(0.2)
		ui.show_grid(DuelUI.Rows.BOTH, false, false)
		ui.round_start(kinds)
		await _wait(0.3)
		# round_start: todo oscuro, sin flechas, con el tipo a la vista y sin "RONDA".
		_check(tv.cell_count() == 5 and tv.is_dark() and tv.is_memorizing(), "%s: round_start no dejó la fila oscura" % tag)
		_check(tv.label_text().is_empty(), "%s: tras round_start no debería haber MEMORIZA (%s)" % [tag, tv.label_text()])
		for i: int in 5:
			_check(tv.cell_kind(i) == kinds[i], "%s: casilla %d es %s" % [tag, i, tv.cell_kind(i)])
			_check(not tv.cell_has_arrow(i) and not tv.cell_lit(i), "%s: la casilla %d no debería mostrar flecha ni brillo" % [tag, i])
		_check(ui.memo_active() and ui.arc_brightness() < 0.6, "%s: el arco debería ir oscurecido (%f)" % [tag, ui.arc_brightness()])
		# Muestra casilla por casilla.
		ui.round_show(0, &"strike", 2, false, 0.8)
		_check(tv.show_index() == 0 and tv.cell_lit(0) and tv.cell_has_arrow(0) and tv.cell_side(0) == 2, "%s: round_show(0) no marcó la casilla" % tag)
		_check(tv.label_text() == "MEMORIZA" and not tv.label_text().contains("RONDA"), "%s: tras round_show falta MEMORIZA (%s)" % [tag, tv.label_text()])
		_check(not tv.cell_has_arrow(1) and not tv.cell_lit(1), "%s: la casilla 1 no debería mostrarse aún" % tag)
		ui.round_show(1, &"opening", 0, true, 0.8)
		_check(tv.show_index() == 1 and tv.cell_lit(1) and not tv.cell_lit(0), "%s: la casilla 0 debería oscurecerse al mostrar la 1" % tag)
		_check(tv.cell_has_arrow(0) and tv.cell_side(0) == 2, "%s: la casilla 0 perdió su flecha" % tag)
		_check(tv.cell_has_arrow(1) and tv.cell_feint(1) and tv.cell_side(1) == 0 and not tv.cell_feint(0), "%s: la finta no lleva '?' del lado falso" % tag)
		_check(not tv.cell_has_arrow(2) and not tv.cell_has_arrow(3) and not tv.cell_has_arrow(4), "%s: las siguientes deberían seguir sin flecha" % tag)
		# El marcador de carga se marca sin flecha; el golpe cargado, con flecha.
		ui.round_show(2, &"charge", -1, false, 0.8)
		_check(tv.cell_lit(2) and not tv.cell_has_arrow(2) and tv.cell_kind(2) == &"charge", "%s: el marcador de carga debería marcarse sin flecha" % tag)
		ui.round_show(3, &"charged", 1, false, 0.8)
		_check(tv.cell_lit(3) and tv.cell_has_arrow(3) and tv.cell_kind(3) == &"charged" and tv.cell_side(3) == 1, "%s: el golpe cargado no se marcó con su flecha" % tag)
		_check(ui.arc_brightness() < 0.6 and tv.is_memorizing(), "%s: el arco debería seguir oscuro durante la muestra" % tag)
		# Durante la muestra el arco se toca: destello local y ningún evento.
		_events.clear()
		var cell: int = ui._arc_map.find([&"cell", 1])
		await _tap(ui.point_for(&"cell", 1))
		_check(_events.is_empty(), "%s: tocar durante la muestra emitió %s" % [tag, _events])
		_check(arc._marked == cell, "%s: el toque no destelló en su sector" % tag)
		ui.round_show(4, &"strike", 1, false, 0.8)
		# round_go: arco normal, "¡AHORA!" que se va, casillas oscuras con su flecha.
		ui.round_go(0.6)
		_check(not ui.memo_active() and ui.arc_brightness() > 0.99, "%s: round_go no devolvió el brillo al arco" % tag)
		_check(tv.label_text() == "¡AHORA!" and tv.go_active() and not tv.is_memorizing(), "%s: round_go no puso ¡AHORA! (%s)" % [tag, tv.label_text()])
		_check(tv.is_dark() and tv.cell_lit(0) == false and tv.cell_has_arrow(0) and tv.cell_has_arrow(4), "%s: tras round_go las casillas siguen oscuras con flecha" % tag)
		_events.clear()
		await _tap(ui.point_for(&"cell", 1))  # ya cuenta (con Duel real se ignora fuera de beats)
		_check(_events == [[&"cell", 1]], "%s: tras round_go el toque debería emitir (%s)" % [tag, _events])
		await _wait(0.6)
		_check(tv.label_text().is_empty() and not tv.go_active(), "%s: ¡AHORA! no se fue (%s)" % [tag, tv.label_text()])
		# Ejecución: la casilla se llena con la misma carga que el sector.
		ui.telegraph(2, 0.8, 0.25, false)
		ui.block_telegraph(2, 0.8, 0.25, 0)
		_check(not tv.is_dark() and tv.current_index() == 0 and tv.cell_lit(0), "%s: el beat 0 no iluminó la casilla" % tag)
		await _wait(0.35)
		var bidx: int = ui._arc_map.find([&"cell", 2])
		_check(arc.charge_index() == bidx and tv.fill_progress() > 0.2, "%s: la casilla no se llena (%f)" % [tag, tv.fill_progress()])
		_check(is_equal_approx(tv.fill_progress(), arc._charge) and is_equal_approx(tv.fill_window(), arc._charge_win),
				"%s: el llenado (%f) no coincide con la carga del sector (%f)" % [tag, tv.fill_progress(), arc._charge])
		_check(is_equal_approx(tv.fill_window(), 0.25 / 0.8), "%s: la franja dorada de la casilla es %f" % [tag, tv.fill_window()])
		ui.block_press(2, false)
		_check(tv.fill_locked(), "%s: la X de candado no se refleja en la casilla" % tag)
		ui.clear_telegraph()
		ui.block_feedback(2, &"perfect")
		_check(tv.fill_progress() == 0.0 and tv.cell_result(0) == &"perfect", "%s: al resolver, la casilla debe vaciarse" % tag)
		# Apertura: el llenado de la casilla también sigue a la carga naranja.
		ui.opening_telegraph(0, 0.8, 0.35, 1)
		await _wait(0.3)
		_check(is_equal_approx(tv.fill_progress(), arc._charge) and tv.fill_progress() > 0.2 and ui.charge_is_opening(),
				"%s: el llenado de la apertura no sigue a su carga" % tag)
		_check(tv.cell_feint(1) == tv.is_feint(), "%s: la finta mostrada y la actual no coinciden" % tag)
		ui.opening_feedback(0, true)
		ui.round_result(0.5, 1.0)
		await _wait(0.3)
		ui.show_menu("fácil")
		await _wait(0.3)
		_check(not ui.memo_active() and ui.arc_brightness() > 0.99, "%s: el menú nuevo dejó el arco oscuro" % tag)
	# Compatibilidad: un Duel viejo no manda round_show ni round_go.
	ui.show_menu("fácil")
	await _wait(0.2)
	ui.show_grid(DuelUI.Rows.BOTH, false, false)
	ui.round_start(kinds)
	await _wait(0.2)
	_check(tv.is_memorizing() and ui.memo_active(), "compat: tras round_start debería haber muestra")
	ui.telegraph(0, 0.8, 0.25, false)
	ui.block_telegraph(0, 0.8, 0.25, 0)
	await _wait(0.3)
	_check(not tv.is_memorizing() and not tv.is_dark() and tv.label_text().is_empty() and ui.arc_brightness() > 0.99,
			"compat: el primer telegraph debía cerrar la muestra y devolver el arco")
	_check(tv.current_index() == 0 and tv.cell_has_arrow(0) and tv.arrow_side() == 0 and not tv.cell_has_arrow(1), "compat: la casilla actual debería traer su flecha")
	_check(tv.fill_progress() > 0.1 and is_equal_approx(tv.fill_progress(), arc._charge), "compat: la casilla no se llena")
	ui.clear_telegraph()
	ui.block_feedback(0, &"normal")
	# round_show sueltos (fuera de una muestra) no rompen nada.
	ui.round_show(2, &"strike", 1, false, 0.8)
	_check(not tv.cell_has_arrow(2), "compat: un round_show fuera de la muestra no debería marcar")
	ui.round_go(0.6)
	_check(tv.label_text().is_empty(), "compat: un round_go fuera de la muestra no debería poner texto")
	ui.round_result(0.5, 1.0)
	await _wait(0.2)
	ui.show_menu("difícil")


## El layout de la ronda: escudos en el aro de afuera (r 374-500) y espadas ACTIVAS
## en el de adentro (r 220-340), en el naranja de CombatStyle.MELEE.
func _check_round_layout(ui: DuelUI, arc: ArcMenu, tag: String) -> void:
	_check(arc.entry_count() == 6, "%s: la ronda debería tener 6 celdas (%d)" % [tag, arc.entry_count()])
	for cell: int in 6:
		var e: Dictionary = arc._entries[ui._arc_map.find([&"cell", cell])]
		var ring: int = int(e.ring)
		_check(not bool(e.disabled), "%s: la celda %d debería estar activa" % [tag, cell])
		if cell < 3:
			_check(is_equal_approx(ArcMenu.RING_IN[ring], 374.0) and is_equal_approx(ArcMenu.RING_OUT[ring], 500.0),
					"%s: el escudo %d debería ir en r 374-500 (anillo %d)" % [tag, cell, ring])
		else:
			_check(is_equal_approx(ArcMenu.RING_IN[ring], 220.0) and is_equal_approx(ArcMenu.RING_OUT[ring], 340.0),
					"%s: la espada %d debería ir en r 220-340 (anillo %d)" % [tag, cell, ring])
			_check(Color(e.color) == CombatStyle.MELEE and e.icon == &"sword", "%s: la espada %d no es naranja" % [tag, cell])


## Insignias del multiplicador: aparecen con != 1.0, siguen al menú, y se ocultan con 1.0.
func _check_multiplier(ui: DuelUI, host: Control) -> void:
	var bounds: Rect2 = Rect2(Vector2.ZERO, host.size)
	var spells: Array = [{"name": "Fuego", "cost": 4}]
	var items: Array = [{"name": "Poción", "desc": "Cura 30", "count": 2}]
	for left: bool in [false, true]:
		ui.left_handed = left
		ui.apply_hand()
		var tag: String = "insignia %s" % ("zurdo" if left else "diestro")
		ui.set_multiplier(1.0)
		ui.show_menu("fácil")
		await _wait(0.3)
		_check(ui.visible_badges().is_empty(), "%s: con x1 no debería haber insignias" % tag)
		ui.set_multiplier(1.5)
		var badges: Array[MultBadge] = ui.visible_badges()
		_check(badges.size() == 2, "%s: el menú debería tener 2 insignias (%d)" % [tag, badges.size()])
		for i: int in badges.size():
			var b: MultBadge = badges[i]
			var c: Vector2 = b.get_global_rect().get_center()
			_check(bounds.encloses(b.get_global_rect()), "%s: la insignia %d se sale %s" % [tag, i, b.get_global_rect()])
			_check(c.distance_to(ui.menu_point(i)) < 150.0, "%s: la insignia %d no está pegada a su sector (%f)" % [tag, i, c.distance_to(ui.menu_point(i))])
			_check(is_equal_approx(b.mult, 1.5) and MultBadge.mult_text(b.mult) == "x1.5", "%s: texto %s" % [tag, MultBadge.mult_text(b.mult)])
		# Sigue al menú.
		ui.show_grid(DuelUI.Rows.BOTTOM, true, true)
		await _wait(0.2)
		_check(ui.visible_badges().size() == 1, "%s: en el ataque debería haber 1 insignia (%d)" % [tag, ui.visible_badges().size()])
		ui.show_spells(spells, 9)
		_check(ui.visible_badges().size() == 1, "%s: en hechizos debería haber 1 insignia" % tag)
		ui.show_items(items)
		_check(ui.visible_badges().is_empty(), "%s: en items no debería haber insignia" % tag)
		ui.show_grid(DuelUI.Rows.BOTH, false, false, true)
		_check(ui.visible_badges().is_empty(), "%s: en canción no debería haber insignia" % tag)
		ui.show_menu("fácil")
		_check(ui.visible_badges().size() == 2, "%s: al volver al menú deberían volver las insignias" % tag)
		# Menos de x1: rojo apagado.
		ui.set_multiplier(0.75)
		_check(ui.visible_badges().size() == 2 and ui.visible_badges()[0].accent() == MultBadge.MUTED_RED, "%s: x0.75 debería ir en rojo apagado" % tag)
		# En la ronda del rival no hay insignias.
		ui.show_grid(DuelUI.Rows.BOTH, false, false)
		ui.round_start([&"strike", &"opening"])
		_check(ui.visible_badges().is_empty(), "%s: en la ronda no debería haber insignias" % tag)
		ui.set_multiplier(1.0)
		ui.show_menu("fácil")
		_check(ui.visible_badges().is_empty(), "%s: con x1 se ocultan" % tag)
	ui.show_menu("difícil")


## Barra de postura del rival, guardia rota y placa del turno bonus.
func _check_posture(host: Control) -> void:
	var ui: DuelUI = DuelUI.new()
	host.add_child(ui)
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.show()
	ui.set_stats(20, 30, 3, 4, 5, 8)
	ui.set_rival("Carroñero", 30, 40)
	await _wait(0.1)
	var d: RivalDial = ui.rival_dial()
	_check(not d.posture_visible(), "postura: no debería verse antes de posture_changed")
	ui.posture_changed(55.0, 100.0)
	_check(d.posture_visible() and is_equal_approx(d.posture_value(), 55.0) and is_equal_approx(d.posture_max(), 100.0), "postura: posture_changed no actualizó (%s/%s)" % [d.posture_value(), d.posture_max()])
	ui.posture_changed(30.0, 100.0)
	_check(is_equal_approx(d.posture_value(), 30.0) and d.posture_trail() > 30.0, "postura: al bajar debería haber estela (%s)" % d.posture_trail())
	await _wait(0.9)
	_check(is_equal_approx(d.posture_trail(), 30.0), "postura: la estela no se encogió (%s)" % d.posture_trail())
	# La barra queda dentro de la pantalla y sin tapar el texto de piedra, en diestro y zurdo.
	var bounds: Rect2 = Rect2(Vector2.ZERO, host.size)
	for left: bool in [false, true]:
		ui.left_handed = left
		ui.apply_hand()
		ui.say("Carroñero: \"Grr\"\n◆ Piedra: Carroñero: más débil que tú (85). Débil a Fuego.")
		await _wait(0.05)
		var tag: String = "zurdo" if left else "diestro"
		var rr: Rect2 = d.reading_rect()
		_check(rr.size != Vector2.ZERO, "postura %s: no hay lectura" % tag)
		var outline: PackedVector2Array = d.posture_outline()
		var inside: bool = true
		var hits: bool = false
		for p: Vector2 in outline:
			if not bounds.grow(0.5).has_point(p):
				inside = false
			if rr.has_point(p):
				hits = true
		_check(inside, "postura %s: la barra se sale de la pantalla" % tag)
		_check(not hits, "postura %s: la barra tapa el texto de piedra %s" % [tag, rr])
		_check(d.bubble_top() > d.dial_radius() + 18.0, "postura %s: el globo no deja lugar a la barra" % tag)
	ui.left_handed = false
	ui.apply_hand()
	# Guardia rota: barra en pedazos, franja y sacudida del dial.
	ui.posture_break()
	_check(d.posture_broken() and d.shard_count() >= 8 and d.shard_count() <= 10, "postura: la barra no quedó rota (%d pedazos)" % d.shard_count())
	var gb: Control = ui.guard_banner()
	_check(gb.visible and gb.call("running") and gb.call("text") == "¡GUARDIA ROTA!" and gb.call("sub_text") == "pierde su ronda · 2 turnos para ti", "postura: no salió la franja de guardia rota")
	_check(gb.mouse_filter == Control.MOUSE_FILTER_IGNORE, "postura: la franja captura toques")
	await _wait(0.1)
	_check(ui.is_shaking() and d.position != Vector2.ZERO, "postura: no hubo sacudida")
	await _wait(0.5)
	_check(gb.get_global_rect().encloses(Rect2(Vector2.ZERO, host.size)), "postura: la franja no cubre la pantalla")
	await _wait(0.6)
	_check(not gb.visible, "postura: la franja no se fue a ~1 s")
	_check(d.posture_broken() and d.posture_spread() > 0.99 and d.position == Vector2.ZERO, "postura: la barra debe seguir rota tras la franja")
	# Con screen_shake apagado, la pantalla no se sacude (el dial sí).
	ui.settings = ControlSettings.new()
	ui.settings.screen_shake = false
	ui.posture_break()
	_check(not ui.is_shaking(), "postura: screen_shake apagado igual sacudió la pantalla")
	ui.settings = null
	# Turno bonus mientras la guardia sigue rota.
	ui.set_multiplier(2.25)
	ui.bonus_turn(1, 2)
	var bp: Control = ui.bonus_plate()
	_check(bp.visible and bp.call("is_shown") and bp.call("title_text") == "TURNO 1 DE 2" and bp.call("mult_text") == "ataque x2.25", "bonus: texto '%s' / '%s'" % [bp.call("title_text"), bp.call("mult_text")])
	_check(bp.mouse_filter == Control.MOUSE_FILTER_IGNORE, "bonus: la placa captura toques")
	await _wait(1.6)
	_check(bp.visible and is_equal_approx(float(bp.call("current_scale")), 0.62), "bonus: la placa no quedó pequeña y fija (%s)" % bp.call("current_scale"))
	ui.bonus_turn(2, 2)
	_check(bp.call("title_text") == "TURNO 2 DE 2", "bonus: segundo turno '%s'" % bp.call("title_text"))
	ui.set_multiplier(1.0)
	_check(bp.call("mult_text") == "", "bonus: con x1 no debe haber línea de ataque")
	ui.set_multiplier(3.0)
	_check(bp.call("mult_text") == "ataque x3", "bonus: x3 '%s'" % bp.call("mult_text"))
	# Se oculta al empezar la ronda del rival.
	ui.show_grid(DuelUI.Rows.BOTH, false, false)
	ui.round_start([&"strike", &"opening"])
	_check(not bp.visible and bp.call("title_text") == "", "bonus: la placa sigue tras round_start")
	# Si coincide con "TU TURNO", sale justo después.
	ui.set_multiplier(1.5)
	ui.show_menu()
	_check(ui.turn_banner().visible, "bonus: no hay franja TU TURNO")
	ui.bonus_turn(1, 2)
	_check(bp.call("title_text") == "TURNO 1 DE 2" and not bp.call("is_shown"), "bonus: debería esperar a la franja de turno")
	await _wait(0.9)
	_check(bp.call("is_shown"), "bonus: no salió tras la franja de turno")
	# El cartel final la quita.
	ui.banner("¡VICTORIA!")
	_check(not bp.visible, "bonus: la placa sigue con el cartel final")
	ui.banner("")
	# Recuperar restaura la barra.
	ui.posture_recover()
	_check(d.posture_recovering(), "postura: recover no empezó")
	await _wait(0.6)
	_check(not d.posture_broken() and not d.posture_recovering() and is_equal_approx(d.posture_value(), d.posture_max()) and is_equal_approx(d.posture_spread(), 0.0), "postura: recover no restauró la barra")
	ui.posture_changed(100.0, 100.0)
	_check(not d.posture_broken() and is_equal_approx(d.posture_value(), 100.0), "postura: posture_changed tras recuperar")
	ui.queue_free()


func _tap(pos: Vector2) -> void:
	await _wait(0.2)  # pasa el candado de SWAP_LOCK_MS
	var screen: Vector2 = get_viewport().get_screen_transform() * pos
	for pressed: bool in [true, false]:
		var e: InputEventScreenTouch = InputEventScreenTouch.new()
		e.position = screen
		e.pressed = pressed
		Input.parse_input_event(e)
		await get_tree().process_frame
		await get_tree().process_frame


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout
