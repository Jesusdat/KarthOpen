extends Node
## Prueba automática del paso 13: la guía del HUD (hacia dónde ir para la misión o el contrato).
##   godot --headless res://pruebas/prueba_paso13.tscn

const COLONIA := "res://mundo/regiones/colonia/colonia.tscn"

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


func _cambiar(ruta: String) -> void:
	if escena:
		remove_child(escena)
		escena.queue_free()
	UIBuilder.cerrar_todo()
	escena = (load(ruta) as PackedScene).instantiate()
	add_child(escena)


func _texto() -> String:
	return String(UIBuilder.estado.leer("mision.texto"))


func _correr() -> void:
	Partida.borrar_guardado()
	Partida.cambiar_escena = _cambiar
	_cambiar(COLONIA)
	await _esperar(20)
	Partida.nueva("colonos")
	var jugador: Jugador = escena.get_node("Jugador")
	jugador.elegir_clase("soldado")
	Partida.usar_jugador(jugador)
	UIBuilder.cerrar_todo()
	for g in get_tree().get_nodes_in_group("guaridas_prueba"):
		for c in (g as Guarida).vivas:
			c.set_physics_process(false)

	# --- misión 000 (Nidales): señala la guarida de Nidales más cercana
	Partida.misiones.aceptar()
	await _esperar(40)
	var t := _texto()
	_ok(t.contains("» Nidal") and t.contains(" m"), "la misión señala a los Nidales: «%s»" % t.get_slice("\n", 2))
	var flechas := GuiaMundo.FLECHAS.filter(func(f): return t.contains(f))
	_ok(flechas.size() == 1, "con una flecha")
	jugador.camara.giro += PI
	await _esperar(40)
	var t2 := _texto()
	var f2 := GuiaMundo.FLECHAS.filter(func(f): return t2.contains(f))
	_ok(f2.size() == 1 and GuiaMundo.FLECHAS.find(f2[0]) == (GuiaMundo.FLECHAS.find(flechas[0]) + 4) % 8, "que gira con la cámara (%s → %s)" % [flechas[0], f2[0]])

	# --- terminada: señala a quien la dio
	Partida.misiones.progreso = 99
	await _esperar(40)
	_ok(_texto().contains("» Intendente"), "terminada, señala al Intendente")

	# --- misión 006 (Zánganos, solo en las Ruinas): señala el arco
	Partida.misiones.indice = 6
	Partida.misiones.aceptada = true
	Partida.misiones.progreso = 0
	await _esperar(40)
	_ok(_texto().contains("» Arco: Descender") or _texto().contains("» Arco:"), "si no hay Zánganos aquí, señala el arco: «%s»" % _texto().get_slice("\n", 2))
	_ok(_texto().contains("Ruinas"), "el de las Ruinas")

	# --- misión 012 (Vigías, en el Santuario, a dos arcos): también el arco a las Ruinas
	Partida.misiones.indice = 12
	await _esperar(40)
	_ok(_texto().contains("Ruinas"), "para los Vigías del Santuario, primero el arco a las Ruinas")

	# --- un contrato también lleva su guía, y al terminarlo señala el tablón
	Partida.misiones.aceptada = false
	var ids := Partida.contratos.disponibles(Partida.misiones)
	Partida.contratos.tomar(String(ids[0]["id"]) if ids[0] is Dictionary else String(ids[0]))
	await _esperar(40)
	_ok(_texto().begins_with("Contrato:") and _texto().contains("» "), "el contrato también dice a dónde ir")
	Partida.contratos.progreso = 99
	await _esperar(40)
	_ok(_texto().contains("» Tablón"), "y al terminarlo, al tablón")

	Partida.borrar_guardado()
	print("RESULTADO: %s (%d fallos)" % ["TODO BIEN" if fallos == 0 else "HAY FALLOS", fallos])
	get_tree().quit(1 if fallos else 0)
