@tool
extends EditorPlugin
## Editor de terreno de Karth Open. Con un TerrenoKarth seleccionado, la vista 3D se
## vuelve un lienzo: el panel "Terreno" (dock derecho) elige la herramienta y el pincel.
## Cada trazo se puede deshacer con Ctrl+Z (solo guarda la zona tocada).

const PanelTerreno := preload("res://addons/editor_terreno/panel.gd")

var panel: PanelTerreno
var terreno: TerrenoKarth
var _cursor: MeshInstance3D
var _trazando := false
var _antes: DatosRegion            # copia al empezar el trazo
var _zona_trazo := Rect2i()
var _ultimo_punto := Vector3.INF
var _altura_aplanar := 0.0
var _invertido := false
var _sin_guardar := false


func _enter_tree() -> void:
	panel = PanelTerreno.new()
	panel.pedir_guardar.connect(_guardar)
	panel.pedir_rellenar.connect(_rellenar)
	panel.pedir_quitar_props.connect(_quitar_todo)
	add_control_to_dock(DOCK_SLOT_RIGHT_UL, panel)


func _exit_tree() -> void:
	_quitar_cursor()
	if panel:
		remove_control_from_docks(panel)
		panel.queue_free()


func _handles(objeto: Object) -> bool:
	return objeto is TerrenoKarth


func _edit(objeto: Object) -> void:
	_quitar_cursor()
	terreno = objeto as TerrenoKarth
	panel.terreno = terreno


func _make_visible(visible: bool) -> void:
	if not visible:
		_quitar_cursor()
		terreno = null
		panel.terreno = null


## Al guardar la escena (Ctrl+S) también se guarda la región si cambió.
func _save_external_data() -> void:
	if _sin_guardar and terreno and is_instance_valid(terreno):
		_guardar()


func _forward_3d_gui_input(camara: Camera3D, evento: InputEvent) -> int:
	if terreno == null or not is_instance_valid(terreno) or panel.herramienta == "ninguna":
		_quitar_cursor()
		return AFTER_GUI_INPUT_PASS

	if evento is InputEventMouseButton:
		var b := evento as InputEventMouseButton
		if b.shift_pressed and b.pressed and b.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			panel.cambiar_radio(1.0 if b.button_index == MOUSE_BUTTON_WHEEL_UP else -1.0)
			_mover_cursor(camara, b.position)
			return AFTER_GUI_INPUT_STOP
		if b.button_index == MOUSE_BUTTON_LEFT:
			if b.pressed:
				var punto: Variant = _punto(camara, b.position)
				if punto == null:
					return AFTER_GUI_INPUT_PASS
				_empezar_trazo(punto, b.ctrl_pressed)
				_aplicar(punto)
			else:
				_terminar_trazo()
			return AFTER_GUI_INPUT_STOP

	if evento is InputEventMouseMotion:
		var m := evento as InputEventMouseMotion
		_mover_cursor(camara, m.position)
		if _trazando:
			var punto: Variant = _punto(camara, m.position)
			if punto != null and (punto as Vector3).distance_to(_ultimo_punto) >= _espaciado():
				_aplicar(punto)
			return AFTER_GUI_INPUT_STOP
	return AFTER_GUI_INPUT_PASS


# ================================================================ trazos

func _empezar_trazo(punto: Vector3, invertido: bool) -> void:
	_trazando = true
	_invertido = invertido
	_antes = terreno.instantanea()
	_zona_trazo = Rect2i()
	_altura_aplanar = punto.y
	_ultimo_punto = Vector3.INF


func _aplicar(punto: Vector3) -> void:
	_ultimo_punto = punto
	var h := panel.herramienta
	var zona := Rect2i()
	match h:
		"subir", "bajar":
			var tipo := h
			if _invertido:
				tipo = "bajar" if h == "subir" else "subir"
			zona = terreno.esculpir(tipo, punto, panel.radio, panel.fuerza * 0.25, {"dureza": panel.dureza}, true)
		"aplanar", "suavizar":
			zona = terreno.esculpir(h, punto, panel.radio, panel.fuerza * 0.3, {"dureza": panel.dureza, "altura": _altura_aplanar}, true)
		"ruido":
			zona = terreno.esculpir("ruido", punto, panel.radio, panel.fuerza * 0.3 * (-1.0 if _invertido else 1.0), {"dureza": panel.dureza}, true)
		"pintar":
			zona = terreno.pintar(-1 if _invertido else panel.capa, punto, panel.radio, panel.fuerza * 0.25, panel.dureza)
		"props":
			if _invertido:
				terreno.quitar_props(punto, panel.radio)
			elif terreno.props_en(punto, panel.radio) < panel.densidad * 2:
				terreno.rellenar_props({"modelos": panel.modelos(), "cantidad": panel.densidad, "centro": punto,
						"radio": panel.radio, "semilla": randi(), "margen": 2.0, "pendiente_maxima": 1.5})
			zona = terreno._zona(punto, panel.radio)
		"quitar_props":
			terreno.quitar_props(punto, panel.radio)
			zona = terreno._zona(punto, panel.radio)
	if zona.size != Vector2i.ZERO:
		_zona_trazo = zona if _zona_trazo.size == Vector2i.ZERO else _zona_trazo.merge(zona)


func _terminar_trazo() -> void:
	if not _trazando:
		return
	_trazando = false
	if _zona_trazo.size == Vector2i.ZERO:
		return
	var antes := TerrenoKarth.extraer_zona(_antes, _antes.alturas, _zona_trazo)
	var despues := terreno.zona_actual(_zona_trazo)
	_antes = null
	var ur := get_undo_redo()
	ur.create_action("Terreno: " + panel.herramienta, UndoRedo.MERGE_DISABLE, terreno)
	ur.add_do_method(terreno, "aplicar_zona", despues)
	ur.add_undo_method(terreno, "aplicar_zona", antes)
	ur.commit_action(false)
	_sin_guardar = true
	panel.terreno = terreno     # refresca el texto (número de props)


func _espaciado() -> float:
	return maxf(panel.radio * 0.25, 0.5)


func _punto(camara: Camera3D, pos: Vector2) -> Variant:
	return terreno.rayo(camara.project_ray_origin(pos), camara.project_ray_normal(pos))


# ================================================================ acciones del panel

func _guardar() -> void:
	if terreno == null:
		return
	if terreno.archivo_region == "":
		var escena := EditorInterface.get_edited_scene_root()
		var base := escena.scene_file_path.get_basename() if escena and escena.scene_file_path != "" else "res://mundo/regiones/nueva"
		terreno.archivo_region = base.get_base_dir().path_join("regiones/%s/terreno.res" % base.get_file())
	var err := terreno.guardar()
	if err == OK:
		_sin_guardar = false
		EditorInterface.get_resource_filesystem().update_file(terreno.archivo_region)
		panel.avisar("Guardado en %s" % terreno.archivo_region)
	else:
		panel.avisar("No se pudo guardar (error %d)" % err)


func _rellenar() -> void:
	if terreno == null:
		return
	var antes := terreno.zona_actual(Rect2i(0, 0, 1, 1))
	var puestos := terreno.rellenar_props({"modelos": panel.modelos(), "cantidad": 300, "semilla": randi(),
			"libre_centro": terreno.centro(), "radio_libre": 14.0})
	_accion_props("Terreno: rellenar props", antes)
	panel.avisar("Se pusieron %d props" % puestos)


func _quitar_todo() -> void:
	if terreno == null:
		return
	var antes := terreno.zona_actual(Rect2i(0, 0, 1, 1))
	terreno.quitar_props(terreno.centro(), terreno.lado * 2.0)
	_accion_props("Terreno: quitar todos los props", antes)


func _accion_props(nombre: String, antes: Dictionary) -> void:
	var despues := terreno.zona_actual(Rect2i(0, 0, 1, 1))
	var ur := get_undo_redo()
	ur.create_action(nombre, UndoRedo.MERGE_DISABLE, terreno)
	ur.add_do_method(terreno, "aplicar_zona", despues)
	ur.add_undo_method(terreno, "aplicar_zona", antes)
	ur.commit_action(false)
	_sin_guardar = true
	panel.terreno = terreno


# ================================================================ cursor

func _mover_cursor(camara: Camera3D, pos: Vector2) -> void:
	var punto: Variant = _punto(camara, pos)
	if punto == null:
		if _cursor:
			_cursor.visible = false
		return
	if _cursor == null or not is_instance_valid(_cursor):
		_cursor = MeshInstance3D.new()
		_cursor.mesh = ImmediateMesh.new()
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.no_depth_test = true
		mat.albedo_color = Color(1.0, 0.6, 0.2)
		mat.vertex_color_use_as_albedo = true
		_cursor.material_override = mat
		_cursor.top_level = true
		terreno.add_child(_cursor)
	_cursor.visible = true
	var im := _cursor.mesh as ImmediateMesh
	im.clear_surfaces()
	var c: Vector3 = punto
	var color := Color(1.0, 0.35, 0.3) if Input.is_key_pressed(KEY_CTRL) else Color(1.0, 0.65, 0.2)
	for anillo in [1.0, panel.dureza]:
		if anillo <= 0.05:
			continue
		im.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
		var r: float = panel.radio * anillo
		for i in 49:
			var a := TAU * i / 48.0
			var x := c.x + cos(a) * r
			var z := c.z + sin(a) * r
			im.surface_set_color(color if anillo == 1.0 else color.darkened(0.4))
			im.surface_add_vertex(Vector3(x, terreno.altura_en(x, z) + 0.15, z))
		im.surface_end()


func _quitar_cursor() -> void:
	if _cursor and is_instance_valid(_cursor):
		_cursor.queue_free()
	_cursor = null
