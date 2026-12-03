extends Node
## Prueba automática del paso 3: clases, habilidades, objetos, mochila y botín.
##   godot --headless res://pruebas/prueba_paso3.tscn

var fallos := 0
var escena: Node
var jugador: Jugador


func _ok(cond: bool, texto: String) -> void:
	print(("  OK   " if cond else "  FALLA ") + texto)
	if not cond:
		fallos += 1


func _esperar(cuadros: int) -> void:
	for i in cuadros:
		await get_tree().physics_frame


func _ready() -> void:
	_correr.call_deferred()


func _mira() -> Vector3:
	return -(jugador.camara.base_plana().z)


func _nidal(pos: Vector3, vida := 500.0) -> Criatura:
	var c := Criatura.new()
	c.configurar("nidal", pos)
	escena.add_child(c)
	c.global_position = pos
	c.vida_max = vida
	c.vida = vida
	c.set_physics_process(false)
	return c


func _limpiar() -> void:
	for c in get_tree().get_nodes_in_group("criaturas"):
		c.queue_free()
	await _esperar(2)


func _correr() -> void:
	escena = load("res://mundo/regiones/colonia/colonia.tscn").instantiate()
	add_child(escena)
	await _esperar(20)
	jugador = escena.get_node("Jugador")
	var interfaz: Interfaz = escena.get_node("Interfaz")
	for g in get_tree().get_nodes_in_group("guaridas_prueba"):
		for c in (g as Guarida).vivas:
			c.queue_free()
		g.queue_free()

	# --- elegir clase (la ventana): menú principal → bando Colonos → clase
	_ok(UIBuilder.obtener(Interfaz.MENU) != null, "al empezar sale el menú principal")
	UIBuilder.cerrar_todo()
	interfaz.nueva_partida("colonos")
	await _esperar(2)
	_ok(UIBuilder.obtener(Interfaz.ELEGIR_CLASE) != null, "nueva partida pide elegir clase")
	var lista: Array = UIBuilder.estado.leer("clases.lista")
	_ok(lista.size() == 3, "hay 3 clases de los colonos (%d)" % lista.size())
	UIBuilder.obtener(Interfaz.ELEGIR_CLASE).accion.emit("clase", {"id": "soldado"})
	await _esperar(3)
	_ok(jugador.ficha.clase == "soldado" and UIBuilder.obtener(Interfaz.ELEGIR_CLASE) == null, "elegir Soldado cierra la ventana")
	for c in interfaz.get_children():
		if c is CreadorPersonaje:
			c.aceptar()
	await _esperar(2)
	_ok(jugador.habilidades.ids.size() == 4, "el Soldado tiene 4 habilidades")
	_ok(jugador.vida_max == 140.0, "vida del Soldado: 100 + 40 (%.0f)" % jugador.vida_max)
	_ok(jugador.ficha.equipo["arma"] == "Pistola de pulsos", "empieza con la Pistola de pulsos")
	_ok(jugador.ficha.cantidad("Kit médico") == 3, "y 3 Kits médicos")
	var e_max := jugador.energia_max
	_ok(e_max == 50.0 + 5.0 - 10.0 + 15.0, "energía: 50 + 5 − 10 (Soldado) + 15 (botas) = %.0f" % e_max)

	# --- otras clases
	jugador.elegir_clase("ingeniero")
	_ok(jugador.habilidades.nombre(0) == "Descarga de arco" and jugador.energia_max > e_max, "Ingeniero: más energía y sus habilidades")
	jugador.elegir_clase("explorador")
	_ok(jugador._mult_vel > 1.0, "Explorador: se mueve más rápido (×%.2f)" % jugador._mult_vel)
	jugador.elegir_clase("soldado")

	# --- Ráfaga (cursor, línea): pega a los que están en fila
	var p := jugador.global_position
	var a := _nidal(p + _mira() * 3.0)
	var b := _nidal(p + _mira() * 6.0)
	var lejos := _nidal(p + _mira() * 14.0)
	await _esperar(2)
	jugador.energia = jugador.energia_max
	var r := jugador.usar_habilidad(0)
	_ok(r.get("ok", false) and a.vida < 500 and b.vida < 500, "Ráfaga golpea a los dos en línea (%d golpeados)" % r.get("golpeados", 0))
	_ok(lejos.vida == 500, "pero no al que está fuera de alcance")
	_ok(jugador.energia < jugador.energia_max, "gasta energía")
	r = jugador.usar_habilidad(0)
	_ok(not r.get("ok", true) and r.get("motivo") == "recarga", "no se repite durante la recarga")
	await _limpiar()

	# --- Disparo cargado (objetivo): cargado pega más
	var c1 := _nidal(p + _mira() * 4.0)
	await _esperar(2)
	jugador.energia = jugador.energia_max
	jugador.usar_habilidad(1, 0.0)
	var sin_carga := 500.0 - c1.vida
	jugador.habilidades.recargas.clear()
	c1.vida = 500.0
	jugador.energia = jugador.energia_max
	jugador.usar_habilidad(1, 1.2)
	var con_carga := 500.0 - c1.vida
	_ok(sin_carga > 0.0 and con_carga > sin_carga * 1.3, "Disparo cargado: %.0f sin cargar, %.0f cargado" % [sin_carga, con_carga])
	await _limpiar()
	jugador.habilidades.recargas.clear()
	jugador.energia = jugador.energia_max
	r = jugador.usar_habilidad(1)
	_ok(r.get("motivo") == "objetivo", "sin enemigos no hay objetivo")

	# --- Pulso de choque (círculo alrededor + empuje)
	var cerca := _nidal(p + _mira() * 2.0)
	var atras := _nidal(p - _mira() * 2.5)
	cerca.set_physics_process(true)
	atras.set_physics_process(true)
	await _esperar(2)
	var d0 := cerca.global_position.distance_to(jugador.global_position)
	jugador.energia = jugador.energia_max
	r = jugador.usar_habilidad(2)
	await _esperar(10)
	_ok(r.get("golpeados", 0) == 2, "Pulso de choque pega alrededor (%d)" % r.get("golpeados", 0))
	_ok(cerca.global_position.distance_to(jugador.global_position) > d0 + 0.3, "y los empuja")
	await _limpiar()

	# --- Reparación (cura)
	jugador.vida = 50.0
	jugador.energia = jugador.energia_max
	jugador.usar_habilidad(3)
	_ok(jugador.vida > 50.0, "Reparación cura (%.0f)" % jugador.vida)

	# --- estados: Onda de sobrecarga del Ingeniero ralentiza
	jugador.elegir_clase("ingeniero")
	var lento := _nidal(p + _mira() * 2.0)
	await _esperar(2)
	jugador.energia = jugador.energia_max
	jugador.usar_habilidad(2)
	_ok(lento.tiene_estado("ralentizar"), "Onda de sobrecarga ralentiza")
	# escudo de campo
	jugador.energia = jugador.energia_max
	jugador.usar_habilidad(3)
	var con_escudo := jugador.escudo
	var v_antes := jugador.vida
	var golpe := {"dano": 10.0, "origen": lento}
	jugador._inv_golpe = 0.0
	jugador.recibir_golpe(golpe)
	_ok(con_escudo > 0.0 and jugador.vida == v_antes, "Escudo de campo absorbe el golpe (%.0f)" % con_escudo)
	await _limpiar()
	await _esperar(30)
	jugador.elegir_clase("soldado")

	# --- equipo e inventario
	var f := jugador.ficha
	var extra0 := f.dano_extra()
	f.agregar("Rifle de pulsos")
	_ok(f.equipar("Rifle de pulsos") and f.equipo["arma"] == "Rifle de pulsos", "equipa el Rifle de pulsos")
	_ok(f.cantidad("Pistola de pulsos") == 1, "la pistola vuelve a la mochila")
	_ok(f.dano_extra() > extra0, "el rifle sube el daño (+%.1f)" % (f.dano_extra() - extra0))
	f.agregar("Placa de blindaje")
	var vm := jugador.vida_max
	f.equipar("Placa de blindaje")
	_ok(jugador.vida_max == vm + 30.0, "la Placa de blindaje da +30 de vida")
	_ok(not f.equipar("Coraza de Centinela") , "no equipa lo que no tiene")
	f.agregar("Caparazón de muda")
	_ok(not f.equipar("Caparazón de muda"), "no equipa equipo de otro bando")
	f.desequipar("armadura")
	_ok(f.equipo["armadura"] == "" and f.cantidad("Placa de blindaje") == 1, "desequipar regresa a la mochila")
	jugador.vida = 40.0
	var kits := f.cantidad("Kit médico")
	_ok(jugador.usar_objeto("Kit médico") and jugador.vida > 40.0 and f.cantidad("Kit médico") == kits - 1, "el Kit médico cura y se gasta")
	f.capacidad = f.casillas_usadas()
	_ok(not f.agregar("Núcleo antiguo", 1, false), "con la mochila llena no cabe algo nuevo")
	_ok(f.agregar("Kit médico", 1, false), "pero sí se apila lo que ya tienes")
	f.capacidad = 30

	# --- mochila (UIBuilder)
	interfaz.mochila.alternar()
	await _esperar(2)
	_ok(interfaz.mochila.abierta(), "I abre la mochila")
	var todo: Array = UIBuilder.estado.leer("karth.mochila.todo")
	_ok(todo.size() == f.inventario.size(), "la mochila muestra el inventario (%d)" % todo.size())
	var placa: Dictionary = todo.filter(func(o): return o.item == "Placa de blindaje")[0]
	interfaz.mochila._al_accionar("equipar", {"objeto": placa})
	_ok(f.equipo["armadura"] == "Placa de blindaje", "arrastrar a la ranura equipa")
	_ok(UIBuilder.estado.leer("karth.equipo.armadura") != null, "y la ranura se actualiza")
	interfaz.mochila.alternar()
	await _esperar(2)
	_ok(not interfaz.mochila.abierta(), "I la cierra")

	# --- botín
	var presa := _nidal(p + _mira() * 2.0, 5.0)
	presa._d["botin"] = [["Fragmento de cristal", 1.0]]
	await _esperar(2)
	presa.recibir_golpe({"dano": 50.0, "origen": jugador})
	await _esperar(5)
	var botines := get_tree().get_nodes_in_group("interactuables").filter(func(n): return n is Botin)
	_ok(botines.size() == 1 and (botines[0] as Botin).item == "Fragmento de cristal", "el nidal suelta su botín")
	jugador.global_position = (botines[0] as Node3D).global_position + Vector3(0.8, 0.3, 0)
	await _esperar(5)
	_ok(UIBuilder.estado.leer("interaccion.visible") == true, "aparece \"[E] Recoger\"")
	Input.action_press("interactuar")
	await _esperar(2)
	Input.action_release("interactuar")
	await _esperar(3)
	_ok(f.cantidad("Fragmento de cristal") == 1, "E lo recoge a la mochila")

	print("RESULTADO: %s (%d fallos)" % ["TODO BIEN" if fallos == 0 else "HAY FALLOS", fallos])
	get_tree().quit(1 if fallos else 0)
