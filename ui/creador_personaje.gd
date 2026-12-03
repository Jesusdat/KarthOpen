class_name CreadorPersonaje
extends CanvasLayer
## Crear personaje (estilo Skyrim): la cámara se pone frente a tu personaje en el mundo y a
## la derecha están los controles del catálogo (datos/apariencia.cfg): pestañas Cuerpo, Rostro
## y Colores, girar, "Al azar", "Volver" y "Aceptar". Cada cambio se ve al instante.
##
##   var c := CreadorPersonaje.abrir(padre, jugador, receta_inicial)
##   c.aceptado.connect(func(receta): ...)   ·   c.cancelado.connect(...)

signal aceptado(receta: Dictionary)
signal cancelado

const ANCHO := 400

var jugador: Jugador
var cuerpo: CuerpoHumano
var catalogo: Dictionary
var receta := {}
var _camara: Camera3D
var _camara_antes: Camera3D
var _pestanas: TabContainer
var _deslizadores := {}      # forma -> HSlider
var _muestras := {}          # canal -> Array[Button]
var _giro := 0.0
var _cerca := false


static func abrir(padre: Node, j: Jugador, receta_inicial := {}) -> CreadorPersonaje:
	var c := CreadorPersonaje.new()
	c.jugador = j
	c.receta = receta_inicial
	padre.add_child(c)
	return c


func _ready() -> void:
	layer = 50
	add_to_group("ventana_juego")     # mientras esté abierto, el ratón queda libre
	process_mode = Node.PROCESS_MODE_ALWAYS
	cuerpo = jugador.cuerpo
	if cuerpo and not CuerpoHumano.catalogo(Partida.bando).is_empty():
		cuerpo.bando = Partida.bando
	catalogo = CuerpoHumano.catalogo(cuerpo.bando if cuerpo else "colonos")
	receta = RecetaApariencia.validar(receta if not receta.is_empty() else (cuerpo.receta if cuerpo else {}), catalogo)
	_armar()
	_poner_camara()
	_aplicar()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _process(delta: float) -> void:
	if _camara == null:
		return
	var cerca := _pestanas.current_tab == 1      # Rostro: la cámara se acerca a la cara
	var frente := -jugador.modelo.global_basis.z
	frente.y = 0
	frente = frente.normalized().rotated(Vector3.UP, deg_to_rad(_giro))
	var alto := 1.0 * cuerpo.scale.y if cuerpo else 1.0
	var foco := jugador.global_position + Vector3.UP * (1.58 * alto if cerca else 1.0 * alto)
	var dist := 0.85 if cerca else 3.1
	# a la izquierda de la pantalla queda el personaje (los controles están a la derecha)
	var lado := frente.cross(Vector3.UP).normalized() * (0.18 if cerca else 0.75)
	var meta := foco + frente * dist + lado + Vector3.UP * (0.02 if cerca else 0.25)
	var k := 1.0 - exp(-8.0 * delta)
	_camara.global_position = _camara.global_position.lerp(meta, k)
	_camara.look_at(foco + lado, Vector3.UP)


func cerrar() -> void:
	remove_from_group("ventana_juego")
	if _camara:
		_camara.queue_free()
		if _camara_antes and is_instance_valid(_camara_antes):
			_camara_antes.current = true
	queue_free()


# ================================================================ cambios

## Cambia una forma (valor en su rango del catálogo).
func poner_forma(nombre: String, valor: float) -> void:
	receta["formas"][nombre] = valor
	_aplicar()


func poner_color(canal: String, indice: int) -> void:
	receta["colores"][canal] = indice
	_aplicar()
	_marcar_muestras()


func al_azar() -> void:
	receta = RecetaApariencia.aleatoria(catalogo, receta, 0.55)
	receta["formas"]["altura"] = clampf(1.0 + randf_range(-0.05, 0.05), 0.9, 1.1)
	_aplicar()
	_leer_controles()


func aceptar() -> void:
	aceptado.emit(receta.duplicate(true))
	cerrar()


func cancelar() -> void:
	cancelado.emit()
	cerrar()


func _aplicar() -> void:
	if cuerpo:
		cuerpo.aplicar(receta)


# ================================================================ interfaz

func _armar() -> void:
	var raiz := Control.new()
	raiz.set_anchors_preset(Control.PRESET_FULL_RECT)
	raiz.mouse_filter = Control.MOUSE_FILTER_IGNORE
	raiz.theme = UIBuilder.tema
	add_child(raiz)
	var panel := PanelContainer.new()
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.anchor_top = 0.0
	panel.anchor_bottom = 1.0
	panel.offset_left = -ANCHO - 24
	panel.offset_right = -24
	panel.offset_top = 24
	panel.offset_bottom = -24
	raiz.add_child(panel)
	var caja := VBoxContainer.new()
	caja.add_theme_constant_override("separation", 8)
	panel.add_child(caja)

	var titulo := Label.new()
	titulo.text = "Crea tu personaje"
	titulo.add_theme_font_size_override("font_size", 24)
	titulo.add_theme_color_override("font_color", UIBuilder.paleta.get("acento", Color.ORANGE))
	caja.add_child(titulo)
	var sub := Label.new()
	sub.text = "%s · %s" % [jugador.ficha.nombre_clase(), String(catalogo.get("nombre", ""))]
	sub.add_theme_color_override("font_color", UIBuilder.paleta.get("texto_tenue", Color.GRAY))
	caja.add_child(sub)

	_pestanas = TabContainer.new()
	_pestanas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	caja.add_child(_pestanas)
	var grupos: Dictionary = catalogo.get("grupos", {})
	for g in [["cuerpo", "Cuerpo"], ["rostro", "Rostro"]]:
		_pestanas.add_child(_pagina_formas(g[1], grupos.get(g[0], [])))
	_pestanas.add_child(_pagina_colores())

	var girar := HBoxContainer.new()
	var lg := Label.new()
	lg.text = "Girar"
	lg.custom_minimum_size.x = 60
	girar.add_child(lg)
	var sg := HSlider.new()
	sg.min_value = -180
	sg.max_value = 180
	sg.value = 0
	sg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sg.value_changed.connect(func(v: float) -> void: _giro = v)
	girar.add_child(sg)
	caja.add_child(girar)

	var botones := HBoxContainer.new()
	botones.add_theme_constant_override("separation", 8)
	for b in [["Al azar", al_azar], ["Volver", cancelar], ["Aceptar", aceptar]]:
		var boton := Button.new()
		boton.text = b[0]
		boton.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		boton.custom_minimum_size.y = 38
		boton.pressed.connect(b[1])
		botones.add_child(boton)
	caja.add_child(botones)
	_leer_controles()


func _pagina_formas(titulo: String, nombres_formas: Array) -> Control:
	var scroll := ScrollContainer.new()
	scroll.name = titulo
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var lista := VBoxContainer.new()
	lista.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lista.add_theme_constant_override("separation", 6)
	scroll.add_child(lista)
	var formas: Dictionary = catalogo.get("formas", {})
	var nombres: Dictionary = catalogo.get("nombres", {})
	for f in nombres_formas:
		if not formas.has(f):
			continue
		var d: Dictionary = formas[f]
		var fila := HBoxContainer.new()
		var l := Label.new()
		l.text = String(nombres.get(f, f))
		l.custom_minimum_size.x = 150
		l.clip_text = true
		fila.add_child(l)
		var s := HSlider.new()
		s.min_value = float(d.get("min", 0.0))
		s.max_value = float(d.get("max", 1.0))
		s.step = 0.01
		s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var nombre := String(f)
		s.value_changed.connect(func(v: float) -> void: poner_forma(nombre, v))
		fila.add_child(s)
		lista.add_child(fila)
		_deslizadores[nombre] = s
	return scroll


func _pagina_colores() -> Control:
	var scroll := ScrollContainer.new()
	scroll.name = "Colores"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var lista := VBoxContainer.new()
	lista.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lista.add_theme_constant_override("separation", 10)
	scroll.add_child(lista)
	var colores: Dictionary = catalogo.get("colores", {})
	var nombres: Dictionary = catalogo.get("nombres", {})
	for canal in colores:
		var l := Label.new()
		l.text = String(nombres.get(canal, canal))
		lista.add_child(l)
		var fila := HFlowContainer.new()
		fila.add_theme_constant_override("h_separation", 6)
		var botones: Array[Button] = []
		for i in (colores[canal] as Array).size():
			var b := Button.new()
			b.custom_minimum_size = Vector2(34, 34)
			b.tooltip_text = "%s %d" % [l.text, i + 1]
			var idx := i
			var c := String(canal)
			b.pressed.connect(func() -> void: poner_color(c, idx))
			fila.add_child(b)
			botones.append(b)
		lista.add_child(fila)
		_muestras[String(canal)] = botones
	return scroll


## Pone los controles en los valores de la receta (sin disparar cambios).
func _leer_controles() -> void:
	for f in _deslizadores:
		(_deslizadores[f] as HSlider).set_value_no_signal(float(receta["formas"].get(f, 0.0)))
	_marcar_muestras()


func _marcar_muestras() -> void:
	var colores: Dictionary = catalogo.get("colores", {})
	for canal in _muestras:
		var sel := int(receta["colores"].get(canal, 0))
		var lista: Array = colores.get(canal, [])
		for i in (_muestras[canal] as Array).size():
			var b: Button = _muestras[canal][i]
			for estado in ["normal", "hover", "pressed", "focus"]:
				var caja := StyleBoxFlat.new()
				caja.bg_color = lista[i]
				caja.set_corner_radius_all(4)
				caja.set_border_width_all(3 if i == sel else 1)
				caja.border_color = Color.WHITE if i == sel else Color(0, 0, 0, 0.6)
				b.add_theme_stylebox_override(estado, caja)


func _poner_camara() -> void:
	_camara_antes = get_viewport().get_camera_3d()
	_camara = Camera3D.new()
	_camara.fov = 45.0
	_camara.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_camara.near = 0.05
	jugador.get_parent().add_child(_camara)
	var frente := -jugador.modelo.global_basis.z
	_camara.global_position = jugador.global_position + frente * 3.0 + Vector3.UP * 1.3
	_camara.current = true
