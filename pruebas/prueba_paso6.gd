extends Node
## Prueba automática del paso 6: creador de personajes con el humano de MPFB2.
##   godot --headless res://pruebas/prueba_paso6.tscn

var fallos := 0


func _ok(cond: bool, texto: String) -> void:
	print(("  OK   " if cond else "  FALLA ") + texto)
	if not cond:
		fallos += 1


func _esperar(cuadros: int) -> void:
	for i in cuadros:
		await get_tree().physics_frame


func _ready() -> void:
	_correr.call_deferred()


func _correr() -> void:
	Partida.borrar_guardado()
	var escena: Node = load("res://mundo/regiones/colonia/colonia.tscn").instantiate()
	add_child(escena)
	await _esperar(20)
	var jugador: Jugador = escena.get_node("Jugador")
	var interfaz: Interfaz = escena.get_node("Interfaz")

	# --- el modelo del jugador es el humano de MPFB2
	_ok(jugador.cuerpo != null, "el jugador usa el cuerpo humano de MPFB2")
	var ap := jugador.cuerpo.animacion()
	_ok(ap != null and ap.has_animation("caminar") and ap.has_animation("golpe") and ap.has_animation("apuntar") and ap.has_animation("quieto"),
			"con sus animaciones (quieto, caminar, golpe, apuntar)")
	var cat := CuerpoHumano.catalogo()
	_ok((cat.get("formas", {}) as Dictionary).size() >= 30, "el catálogo tiene %d formas" % (cat.get("formas", {}) as Dictionary).size())

	# --- flujo: nueva partida → bando → clase → creador
	UIBuilder.cerrar_todo()
	interfaz.nueva_partida("colonos")
	await _esperar(2)
	UIBuilder.obtener(Interfaz.ELEGIR_CLASE).accion.emit("clase", {"id": "explorador"})
	await _esperar(3)
	var creador: CreadorPersonaje = null
	for c in interfaz.get_children():
		if c is CreadorPersonaje:
			creador = c
	_ok(creador != null, "elegir la clase abre el creador")
	_ok(get_viewport().get_camera_3d() == creador._camara, "la cámara del creador mira al personaje")
	await _esperar(3)
	_ok(Interfaz.ventana_abierta(get_tree()) and not UIBuilder.hay_ventanas(), "el creador cuenta como ventana abierta (el ratón queda libre)")

	# --- formas
	creador.poner_forma("genero", 1.0)
	creador.poner_forma("nariz_tamano", -0.7)
	_ok(absf(jugador.cuerpo.forma("genero") - 1.0) < 0.01, "mover \"Masculino ↔ Femenino\" cambia la forma en la malla")
	_ok(absf(jugador.cuerpo.forma("nariz_tamano") + 0.7) < 0.01, "y la nariz")
	creador.poner_forma("altura", 1.08)
	_ok(absf(jugador.cuerpo.scale.y - 1.08) < 0.001, "la estatura escala el cuerpo")
	creador.poner_forma("genero", 5.0)
	_ok(jugador.cuerpo.forma("genero") <= 1.0, "los valores se quedan dentro del rango del catálogo")

	# --- colores
	var piel_antes := jugador.cuerpo.color_de("piel")
	creador.poner_color("piel", 5)
	var piel := jugador.cuerpo.color_de("piel")
	_ok(piel != piel_antes and piel.is_equal_approx(cat["colores"]["piel"][5]), "elegir un tono de piel pinta la piel")
	creador.poner_color("pelo", 4)
	_ok(jugador.cuerpo.color_de("pelo").is_equal_approx(jugador.cuerpo.color_de("pelo_cejas")), "el pelo y las cejas van del mismo color")
	creador.poner_color("ojos", 2)
	_ok(not jugador.cuerpo.color_de("esclerotica").is_equal_approx(jugador.cuerpo.color_de("ojos")), "el color de ojos no pinta lo blanco del ojo")

	# --- al azar
	var antes := creador.receta.duplicate(true)
	creador.al_azar()
	_ok(creador.receta != antes, "\"Al azar\" cambia la apariencia")
	var receta := creador.receta.duplicate(true)
	creador.aceptar()
	await _esperar(2)
	_ok(jugador.ficha.apariencia == receta, "\"Aceptar\" guarda la receta en la ficha")
	_ok(get_viewport().get_camera_3d() != null and get_viewport().get_camera_3d() != creador._camara if is_instance_valid(creador) else true, "y vuelve la cámara del juego")

	# --- guardar y cargar con la apariencia
	jugador.global_position = Vector3(256, 30, 256)
	Partida.guardar()
	jugador.aplicar_apariencia({})
	_ok(absf(jugador.cuerpo.forma("genero")) < 0.01, "(otra apariencia)")
	Partida.cargar()
	_ok(is_equal_approx(float(jugador.ficha.apariencia.get("formas", {}).get("genero", -9.0)), float(receta["formas"]["genero"])), "cargar la partida devuelve la apariencia")
	_ok(absf(jugador.cuerpo.forma("genero") - float(receta["formas"]["genero"])) < 0.01, "y el cuerpo vuelve a verse igual")
	Partida.borrar_guardado()

	# --- NPC: humanos distintos y siempre iguales
	await _esperar(3)
	var cuerpos := []
	for n in get_tree().get_nodes_in_group("npcs"):
		var c := (n as NPC)._modelo
		if c is CuerpoHumano:
			cuerpos.append(c)
	_ok(cuerpos.size() == 3, "Intendente, Médica y Herrero son humanos de MPFB2")
	_ok(cuerpos.size() == 3 and cuerpos[0].receta != cuerpos[1].receta, "cada uno se ve distinto")
	var medica: CuerpoHumano = null
	for n in get_tree().get_nodes_in_group("npcs"):
		if (n as NPC).id == "medico":
			medica = (n as NPC)._modelo
	_ok(medica and medica.forma("genero") > 0.8, "la Médica es mujer (apariencia fija en npcs.cfg)")
	var otra := RecetaApariencia.aleatoria(cat, {}, 0.5, _azar("medico"))
	_ok(otra["colores"] == medica.receta["colores"], "la apariencia de cada NPC es siempre la misma")

	print("RESULTADO: %s (%d fallos)" % ["TODO BIEN" if fallos == 0 else "HAY FALLOS", fallos])
	get_tree().quit(1 if fallos else 0)


func _azar(id: String) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash(id)
	return r
