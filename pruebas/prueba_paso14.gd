extends Node
## Prueba automática del paso 14: el mapa de la región (M).
##   godot --headless res://pruebas/prueba_paso14.tscn

var fallos := 0
var escena: Node


func _ok(cond: bool, texto: String) -> void:
	print(("  OK   " if cond else "  FALLA ") + texto)
	if not cond:
		fallos += 1


func _esperar(cuadros: int) -> void:
	for i in cuadros:
		await get_tree().physics_frame


func _ready() -> void:
	_correr.call_deferred()


func _tecla(accion: String) -> void:
	var e := InputEventAction.new()
	e.action = accion
	e.pressed = true
	Input.parse_input_event(e)
	await _esperar(2)
	e = InputEventAction.new()
	e.action = accion
	e.pressed = false
	Input.parse_input_event(e)
	await _esperar(2)


func _mapa() -> MapaRegion:
	var v := UIBuilder.obtener(Interfaz.MAPA)
	if v == null:
		return null
	var hallados := v.find_children("*", "Control", true, false).filter(func(n): return n is MapaRegion)
	return hallados[0] if hallados.size() > 0 else null


func _correr() -> void:
	Partida.borrar_guardado()
	escena = load("res://mundo/regiones/colonia/colonia.tscn").instantiate()
	add_child(escena)
	await _esperar(20)
	Partida.nueva("colonos")
	var jugador: Jugador = escena.get_node("Jugador")
	jugador.elegir_clase("soldado")
	Partida.usar_jugador(jugador)
	UIBuilder.cerrar_todo()
	await _esperar(3)

	await _tecla("mapa")
	var mapa := _mapa()
	_ok(mapa != null, "M abre el mapa")
	_ok(UIBuilder.estado.leer("mapa.region") == "COLONIA", "con el nombre de la región")
	var terreno: TerrenoKarth = escena.get_node("Terreno")
	var tex := MapaRegion.imagen(terreno)
	_ok(tex != null and tex.get_width() == terreno.lado / MapaRegion.PASO, "dibuja el terreno desde arriba (%dx%d)" % [tex.get_width(), tex.get_height()])
	var img := tex.get_image()
	var distintos := {}
	for i in 40:
		distintos[img.get_pixel(i * 6, 128).to_html()] = true
	_ok(distintos.size() > 10, "con colores y relieve (%d tonos en una línea)" % distintos.size())
	_ok(MapaRegion.imagen(terreno) == tex, "la imagen se hace una sola vez por región")
	_ok(mapa._a_mapa(Vector3(256, 0, 256), terreno.lado).distance_to(mapa.size / 2) < 1.0, "el centro de la región queda en el centro del mapa")
	_ok(Interfaz.ventana_abierta(get_tree()), "con el mapa abierto el ratón queda libre")

	# --- a dónde ir: la misión se marca en el mapa
	Partida.misiones.aceptar()
	var d := GuiaMundo.destino(get_tree(), jugador, GuiaMundo.objetivos_actuales(jugador.ficha)[0])
	_ok(not d.is_empty() and d["nodo"] is Guarida, "la misión marca la guarida de Nidales más cercana")
	await _esperar(5)

	await _tecla("mapa")
	_ok(UIBuilder.obtener(Interfaz.MAPA) == null, "M otra vez lo cierra")

	# --- en el diario, el nombre de quien da las misiones según el bando
	Partida.misiones.aceptada = false
	jugador.get_node("../Interfaz").abrir_diario()
	_ok(String(UIBuilder.estado.leer("diario.mision_texto")).contains("Intendente"), "el diario dice con quién hablar")

	Partida.borrar_guardado()
	print("RESULTADO: %s (%d fallos)" % ["TODO BIEN" if fallos == 0 else "HAY FALLOS", fallos])
	get_tree().quit(1 if fallos else 0)
