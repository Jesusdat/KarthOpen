@tool
extends VBoxContainer
## Panel del editor de terreno (va en el dock derecho). Guarda la herramienta y los
## ajustes del pincel; el plugin los lee al pintar en la vista 3D.

signal pedir_guardar
signal pedir_rellenar
signal pedir_quitar_props

const HERRAMIENTAS := [
	["ninguna", "Seleccionar"], ["subir", "Subir"], ["bajar", "Bajar"], ["aplanar", "Aplanar"],
	["suavizar", "Suavizar"], ["ruido", "Ruido"], ["pintar", "Pintar"], ["props", "Poner props"],
	["quitar_props", "Quitar props"],
]

var herramienta := "ninguna"
var radio := 8.0
var fuerza := 0.6
var dureza := 0.4
var capa := 0                 # -1 = borrar pintura
var bioma := "llanura"
var densidad := 3             # props por toque
var terreno: TerrenoKarth:
	set(v):
		terreno = v
		_actualizar_estado()

var _botones := {}
var _lbl_estado: Label
var _lista_modelos: ItemList
var _op_bioma: OptionButton
var _caja_capa: Control
var _caja_props: Control


func _ready() -> void:
	name = "Terreno"
	custom_minimum_size = Vector2(230, 0)
	var p := DatosCfg.seccion(TerrenoKarth.DATOS, "pinceles")
	radio = float(p.get("radio", radio))
	fuerza = float(p.get("fuerza", fuerza))
	dureza = float(p.get("dureza", dureza))

	var titulo := Label.new()
	titulo.text = "Terreno Karth"
	titulo.add_theme_font_size_override("font_size", 16)
	add_child(titulo)
	_lbl_estado = Label.new()
	_lbl_estado.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_lbl_estado)

	var rejilla := GridContainer.new()
	rejilla.columns = 3
	add_child(rejilla)
	var grupo := ButtonGroup.new()
	for h in HERRAMIENTAS:
		var b := Button.new()
		b.text = h[1]
		b.toggle_mode = true
		b.button_group = grupo
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.toggled.connect(func(on: bool) -> void:
			if on:
				herramienta = h[0]
				_actualizar_visibles())
		rejilla.add_child(b)
		_botones[h[0]] = b
	_botones["ninguna"].button_pressed = true

	_deslizador("Radio (m)", 1.0, 80.0, 0.5, radio, func(v): radio = v)
	_deslizador("Fuerza", 0.02, 4.0, 0.02, fuerza, func(v): fuerza = v)
	_deslizador("Dureza del borde", 0.0, 0.95, 0.05, dureza, func(v): dureza = v)

	# --- capa de pintura
	_caja_capa = VBoxContainer.new()
	add_child(_caja_capa)
	var lc := Label.new()
	lc.text = "Capa"
	_caja_capa.add_child(lc)
	var op_capa := OptionButton.new()
	var nombres := TerrenoKarth.nombres_capas()
	for i in nombres.size():
		op_capa.add_item(String(nombres[i]), i)
	op_capa.add_item("Borrar pintura", 99)
	op_capa.item_selected.connect(func(i: int) -> void:
		capa = -1 if op_capa.get_item_id(i) == 99 else op_capa.get_item_id(i))
	_caja_capa.add_child(op_capa)

	# --- props
	_caja_props = VBoxContainer.new()
	add_child(_caja_props)
	var lb := Label.new()
	lb.text = "Bioma de PropForge"
	_caja_props.add_child(lb)
	_op_bioma = OptionButton.new()
	for b in TerrenoKarth.biomas():
		_op_bioma.add_item(b)
	_op_bioma.item_selected.connect(func(i: int) -> void:
		bioma = _op_bioma.get_item_text(i)
		_llenar_modelos())
	_caja_props.add_child(_op_bioma)
	var lm := Label.new()
	lm.text = "Modelos (ninguno marcado = todos)"
	_caja_props.add_child(lm)
	_lista_modelos = ItemList.new()
	_lista_modelos.select_mode = ItemList.SELECT_MULTI
	_lista_modelos.custom_minimum_size = Vector2(0, 150)
	_caja_props.add_child(_lista_modelos)
	_deslizador("Props por toque", 1, 15, 1, densidad, func(v): densidad = int(v), _caja_props)
	var b_rellenar := Button.new()
	b_rellenar.text = "Rellenar todo el mapa al azar"
	b_rellenar.pressed.connect(func() -> void: pedir_rellenar.emit())
	_caja_props.add_child(b_rellenar)
	var b_quitar := Button.new()
	b_quitar.text = "Quitar todos los props"
	b_quitar.pressed.connect(func() -> void: pedir_quitar_props.emit())
	_caja_props.add_child(b_quitar)

	add_child(HSeparator.new())
	var b_guardar := Button.new()
	b_guardar.text = "Guardar región"
	b_guardar.pressed.connect(func() -> void: pedir_guardar.emit())
	add_child(b_guardar)
	var ayuda := Label.new()
	ayuda.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ayuda.add_theme_color_override("font_color", Color(0.65, 0.65, 0.65))
	ayuda.text = "Clic izq: aplicar · Ctrl+clic: al revés (bajar, borrar, quitar) · Shift+rueda: radio · Aplanar usa la altura donde empiezas el trazo. Al guardar la escena también se guarda la región."
	add_child(ayuda)

	var idx := TerrenoKarth.biomas().find(bioma)
	if idx >= 0:
		_op_bioma.select(idx)
	_llenar_modelos()
	_actualizar_visibles()
	_actualizar_estado()


## Modelos marcados en la lista (o todos los del bioma).
func modelos() -> PackedStringArray:
	var todos := TerrenoKarth.modelos_bioma(bioma)
	var marcados := PackedStringArray()
	for i in _lista_modelos.get_selected_items():
		marcados.append(todos[i])
	return marcados if not marcados.is_empty() else todos


func avisar(texto: String) -> void:
	if _lbl_estado:
		_lbl_estado.text = texto


func _llenar_modelos() -> void:
	_lista_modelos.clear()
	for ruta in TerrenoKarth.modelos_bioma(bioma):
		_lista_modelos.add_item(ruta.get_file().get_basename().trim_prefix("obj_"))


func _actualizar_visibles() -> void:
	if _caja_capa:
		_caja_capa.visible = herramienta == "pintar"
		_caja_props.visible = herramienta in ["props", "quitar_props"]


func _actualizar_estado() -> void:
	if _lbl_estado == null:
		return
	if terreno == null:
		_lbl_estado.text = "Selecciona un nodo TerrenoKarth en la escena."
	else:
		var archivo := terreno.archivo_region if terreno.archivo_region != "" else "(sin archivo: se generó con ruido)"
		_lbl_estado.text = "%d × %d m · %d props\n%s" % [terreno.lado, terreno.lado, terreno.datos.props.size() if terreno.datos else 0, archivo]


func _deslizador(texto: String, minimo: float, maximo: float, paso: float, valor: float, al_cambiar: Callable, padre: Control = null) -> void:
	var caja := HBoxContainer.new()
	var l := Label.new()
	l.text = texto
	l.custom_minimum_size = Vector2(95, 0)
	caja.add_child(l)
	var s := HSlider.new()
	s.min_value = minimo
	s.max_value = maximo
	s.step = paso
	s.value = valor
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	caja.add_child(s)
	var v := Label.new()
	v.custom_minimum_size = Vector2(36, 0)
	v.text = str(snappedf(valor, paso))
	caja.add_child(v)
	s.value_changed.connect(func(x: float) -> void:
		v.text = str(snappedf(x, paso))
		al_cambiar.call(x))
	(padre if padre else self).add_child(caja)
	if texto.begins_with("Radio"):
		_deslizador_radio = s

var _deslizador_radio: HSlider


func cambiar_radio(delta: float) -> void:
	if _deslizador_radio:
		_deslizador_radio.value = clampf(radio + delta, _deslizador_radio.min_value, _deslizador_radio.max_value)
