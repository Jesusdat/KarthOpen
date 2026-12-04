class_name MapaRegion
extends Control
## El mapa de la región (M): el terreno visto desde arriba (colores de las capas y relieve), con
## el jugador, las guaridas, los NPC, los arcos y a dónde ir para la misión y el contrato.
## Se registra como componente "mapa_region" de UIBuilder (ver ui/mapa.json). El norte (−Z) arriba.

const COLOR_BASE := Color("#5a5650")
const PASO := 2                          # metros por píxel de la imagen

static var _imagenes := {}                # archivo de la región → ImageTexture

var _t := 0.0


func _ready() -> void:
	custom_minimum_size = Vector2(560, 560)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


## La imagen del terreno (se hace una vez por región).
static func imagen(terreno: TerrenoKarth) -> ImageTexture:
	if terreno == null or terreno.datos == null:
		return null
	var clave := terreno.archivo_region
	if _imagenes.has(clave):
		return _imagenes[clave]
	var lado := terreno.lado
	var n := lado / PASO
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	var colores: Array[Color] = []
	for c in DatosCfg.valor("res://datos/terreno.cfg", "capas", "colores", []):
		colores.append(Color(String(c)))
	var pintura := terreno.datos.pintura
	var minimo := INF
	var maximo := -INF
	for h in terreno.alturas:
		minimo = minf(minimo, h)
		maximo = maxf(maximo, h)
	var luz := Vector3(-1, 1.6, -1).normalized()
	for j in n:
		for i in n:
			var x := i * PASO
			var z := j * PASO
			var h := terreno.alturas[z * (lado + 1) + x]
			var c := COLOR_BASE.lerp(COLOR_BASE.lightened(0.25), inverse_lerp(minimo, maxf(maximo, minimo + 1.0), h))
			if pintura:
				var p := pintura.get_pixel(x, z)
				var pesos := [p.r, p.g, p.b, p.a]
				for k in mini(colores.size(), 4):
					c = c.lerp(colores[k].lightened(0.15), clampf(pesos[k], 0.0, 1.0))
			# relieve: luz del noroeste
			var hx := terreno.alturas[z * (lado + 1) + mini(x + PASO, lado)] - h
			var hz := terreno.alturas[mini(z + PASO, lado) * (lado + 1) + x] - h
			var normal := Vector3(-hx, PASO, -hz).normalized()
			c = c * clampf(0.55 + 0.6 * normal.dot(luz), 0.35, 1.3)
			img.set_pixel(i, j, Color(c.r, c.g, c.b))
	var tex := ImageTexture.create_from_image(img)
	_imagenes[clave] = tex
	return tex


func _a_mapa(p: Vector3, lado: float) -> Vector2:
	return Vector2(p.x, p.z) / lado * size


func _draw() -> void:
	var terreno := get_tree().get_first_node_in_group("terreno") as TerrenoKarth
	var jugador := get_tree().get_first_node_in_group("jugador") as Node3D
	if terreno == null:
		return
	var lado := float(terreno.lado)
	var tex := imagen(terreno)
	if tex:
		draw_texture_rect(tex, Rect2(Vector2.ZERO, size), false)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.6), false, 2.0)
	var fuente := get_theme_default_font()
	# guaridas
	for g in get_tree().get_nodes_in_group("guaridas_prueba"):
		if not g is Guarida:
			continue
		var jefe := bool(DatosCfg.valor("res://datos/criaturas.cfg", (g as Guarida).tipo, "jefe", false))
		var q := _a_mapa(g.global_position, lado)
		draw_circle(q, 7.0 if jefe else 4.0, Color("#c0392b") if jefe else Color("#e06040", 0.85))
		if jefe:
			_texto(fuente, q + Vector2(9, 4), String(DatosCfg.valor("res://datos/monstruos.cfg", (g as Guarida).tipo, "name", "")), Color("#ff8a70"))
	# NPC y arcos
	for n in get_tree().get_nodes_in_group("interactuables"):
		if not n is Node3D or not is_instance_valid(n):
			continue
		var q := _a_mapa(n.global_position, lado)
		if n is Portal:
			var c := (n as Portal).color
			draw_colored_polygon(PackedVector2Array([q + Vector2(0, -8), q + Vector2(7, 0), q + Vector2(0, 8), q + Vector2(-7, 0)]), c)
			_texto(fuente, q + Vector2(10, 4), (n as Portal).texto, c.lightened(0.3))
		elif n is NPC:
			draw_circle(q, 4.5, Color("#f0c040"))
			_texto(fuente, q + Vector2(7, -5), (n as NPC).nombre, Color("#f5dc90"), 11)
	# a dónde ir
	if jugador is Jugador:
		for o in GuiaMundo.objetivos_actuales((jugador as Jugador).ficha):
			var d := GuiaMundo.destino(get_tree(), jugador, o)
			if d.is_empty():
				continue
			var q := _a_mapa((d["nodo"] as Node3D).global_position, lado)
			var r := 12.0 + 4.0 * sin(_t * 4.0)
			var c := Color("#5fd3ff") if o["de"] == "mision" else Color("#7dff8a")
			draw_arc(q, r, 0, TAU, 32, c, 2.5)
			_texto(fuente, q + Vector2(-20, -r - 6), "Misión" if o["de"] == "mision" else "Contrato", c)
	# el jugador: una flecha hacia donde mira
	if jugador:
		var q := _a_mapa(jugador.global_position, lado)
		var frente := Vector3.FORWARD
		if jugador is Jugador and (jugador as Jugador).modelo:
			frente = -(jugador as Jugador).modelo.global_basis.z      # el modelo mira hacia −Z
		var f := Vector2(frente.x, frente.z).normalized()
		if f == Vector2.ZERO:
			f = Vector2(0, -1)
		var lado_f := Vector2(-f.y, f.x)
		draw_colored_polygon(PackedVector2Array([q + f * 11, q - f * 6 + lado_f * 7, q - f * 3, q - f * 6 - lado_f * 7]), Color.WHITE)
		draw_polyline(PackedVector2Array([q + f * 11, q - f * 6 + lado_f * 7, q - f * 3, q - f * 6 - lado_f * 7, q + f * 11]), Color.BLACK, 1.5)
	_texto(fuente, Vector2(size.x / 2 - 4, 16), "N", Color.WHITE, 15)


func _texto(fuente: Font, p: Vector2, t: String, c: Color, tam := 12) -> void:
	draw_string_outline(fuente, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, tam, 4, Color(0, 0, 0, 0.8))
	draw_string(fuente, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, tam, c)
