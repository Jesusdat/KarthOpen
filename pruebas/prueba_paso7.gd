extends Node
## Prueba automática del paso 7: tablón de contratos y diario (J).
##   godot --headless res://pruebas/prueba_paso7.tscn

var fallos := 0
var escena: Node
var jugador: Jugador
var interfaz: Interfaz


func _ok(cond: bool, texto: String) -> void:
	print(("  OK   " if cond else "  FALLA ") + texto)
	if not cond:
		fallos += 1


func _esperar(cuadros: int) -> void:
	for i in cuadros:
		await get_tree().physics_frame


func _ready() -> void:
	_correr.call_deferred()


func _opcion(inicio: String) -> bool:
	for o in UIBuilder.estado.leer("dialogo.opciones"):
		if String(o.texto).begins_with(inicio):
			UIBuilder.obtener(DialogoUI.RUTA).accion.emit("opcion", {"id": o.id})
			return true
	return false


func _tecla(accion: String) -> void:
	var ev := InputEventAction.new()
	ev.action = accion
	ev.pressed = true
	Input.parse_input_event(ev)
	var suelta := InputEventAction.new()
	suelta.action = accion
	suelta.pressed = false
	Input.parse_input_event(suelta)


func _opciones() -> Array:
	return UIBuilder.estado.leer("dialogo.opciones").map(func(o): return String(o.texto))


func _matar(tipo: String) -> void:
	var c := Criatura.new()
	c.configurar(tipo, jugador.global_position + Vector3(30, 0, 0))
	escena.add_child(c)
	c.global_position = jugador.global_position + Vector3(30, 0, 0)
	c.recibir_golpe({"dano": 99999.0, "origen": jugador})


func _correr() -> void:
	Partida.borrar_guardado()
	escena = load("res://mundo/regiones/colonia/colonia.tscn").instantiate()
	add_child(escena)
	await _esperar(20)
	jugador = escena.get_node("Jugador")
	interfaz = escena.get_node("Interfaz")
	for g in get_tree().get_nodes_in_group("guaridas_prueba"):
		for c in (g as Guarida).vivas:
			c.queue_free()
		g.queue_free()
	UIBuilder.cerrar_todo()
	Partida.nueva("colonos")
	jugador.elegir_clase("soldado")
	Partida.usar_jugador(jugador)
	await _esperar(3)

	var tablon: NPC = null
	for n in get_tree().get_nodes_in_group("npcs"):
		if (n as NPC).id == "tablon":
			tablon = n
	_ok(tablon != null, "hay un tablón de contratos en la colonia")
	interfaz.abrir_dialogo(tablon)
	var ops := _opciones()
	_ok(ops.size() > 3, "ofrece contratos (%d)" % (ops.size() - 1))
	_ok(ops.any(func(t): return t.begins_with("Patrulla de las llanuras")), "incluye \"Patrulla de las llanuras\" (Nidales)")
	_ok(ops.any(func(t): return t.begins_with("Asalto al puesto")), "y \"Asalto al puesto\" ahora que existen los milicianos")

	# --- tomar, cumplir y cobrar un contrato de matar
	_opcion("Patrulla de las llanuras")
	_ok(_opcion("Tomar el contrato") and Partida.contratos.activo != "", "tomar el contrato")
	for i in 10:
		_matar("nidal")
	await _esperar(3)
	_ok(Partida.contratos.listo(jugador.ficha), "10 Nidales lo completan")
	_ok(String(UIBuilder.estado.leer("mision.texto")).contains("Contrato: Patrulla"), "el HUD muestra el contrato")
	var cr := Partida.creditos
	interfaz.dialogo.abrir(tablon)
	_ok(_opcion("Cobrar") and Partida.creditos == cr + 120 and Partida.contratos.activo == "", "cobrarlo paga 120 créditos")
	_ok(Partida.contratos.cumplidos == 1, "cuenta los contratos cumplidos")

	# --- se repite; uno de recolectar
	_ok(_opciones().any(func(t): return t.begins_with("Patrulla de las llanuras")), "el contrato se puede repetir")
	_opcion("Glándulas para el Médico")
	_opcion("Tomar el contrato")
	_ok(not _opciones().any(func(t): return t.begins_with("Patrulla")), "con un contrato activo no se toman otros")
	jugador.ficha.agregar("Glándula de Nidal", 6)
	interfaz.dialogo.abrir(tablon)
	_ok(_opcion("Cobrar") and jugador.ficha.cantidad("Glándula de Nidal") == 0, "cobrar uno de recolectar se lleva las glándulas")
	_opcion("Patrulla")
	_opcion("Tomar el contrato")
	interfaz.dialogo.abrir(tablon)
	_ok(_opcion("Abandonar") and Partida.contratos.activo == "", "abandonar un contrato")
	interfaz.dialogo.cerrar()

	# --- diario
	Partida.misiones.aceptar()
	for i in 5:
		_matar("nidal")
	await _esperar(2)
	Partida.entregar_mision()
	Partida.misiones.aceptar()
	Partida.voz.emit("Prueba de la voz de Custodia.")
	_tecla("diario")
	await _esperar(3)
	_ok(UIBuilder.obtener(Interfaz.DIARIO) != null, "J abre el diario")
	_ok(String(UIBuilder.estado.leer("diario.mision_titulo")) == "Corredores en el camino", "muestra la misión actual")
	var historia: Array = UIBuilder.estado.leer("diario.historia")
	_ok(historia.size() == 1 and historia[0].titulo == "Plaga en las llanuras", "la historia guarda las misiones cumplidas")
	var voces: Array = UIBuilder.estado.leer("diario.voces")
	_ok(voces.size() >= 1 and voces[0].texto == "Prueba de la voz de Custodia.", "y lo que dijo Custodia")
	_tecla("diario")
	await _esperar(3)
	_ok(UIBuilder.obtener(Interfaz.DIARIO) == null, "J lo cierra")

	# --- se guarda
	Partida.contratos.tomar("002")
	Partida.contratos.progreso = 4
	jugador.global_position = Vector3(256, 30, 256)
	Partida.guardar()
	Partida.contratos.abandonar()
	Partida.voces.clear()
	Partida.cargar()
	_ok(Partida.contratos.activo == "002" and Partida.contratos.progreso == 4 and Partida.contratos.cumplidos == 2, "el contrato se guarda con la partida")
	_ok(Partida.voces.size() >= 1, "y el registro de Custodia")
	Partida.borrar_guardado()

	print("RESULTADO: %s (%d fallos)" % ["TODO BIEN" if fallos == 0 else "HAY FALLOS", fallos])
	get_tree().quit(1 if fallos else 0)
