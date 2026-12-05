extends Node
## Prueba automática del paso 16: armas de dos manos y de fuego (posturas, estocada, disparos).
##   godot --headless res://pruebas/prueba_paso16.tscn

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


func _actual() -> String:
	return jugador.cuerpo.animacion().current_animation


func _equipar(item: String) -> void:
	jugador.ficha.agregar(item, 1, false)
	jugador.ficha.equipar(item)
	await _esperar(3)


func _blanco(distancia: float, lado := 0.0) -> Criatura:
	var c := Criatura.new()
	c.configurar("nidal", jugador.global_position)
	escena.add_child(c)
	var f := -jugador.camara.base_plana().z
	var d := jugador.camara.base_plana().x
	c.global_position = jugador.global_position + f * distancia + d * lado
	c.vida_max = 999.0
	c.vida = 999.0
	c.set_physics_process(false)
	return c


func _atacar(mantener := 2) -> void:
	jugador.estamina = jugador.estamina_max
	Input.action_press("atacar")
	await _esperar(mantener)
	Input.action_release("atacar")
	await _esperar(3)


func _correr() -> void:
	escena = load("res://mundo/regiones/colonia/colonia.tscn").instantiate()
	add_child(escena)
	await _esperar(20)
	jugador = escena.get_node("Jugador")
	jugador.elegir_clase("soldado")
	UIBuilder.cerrar_todo()
	for g in get_tree().get_nodes_in_group("guaridas_prueba"):
		for c in (g as Guarida).vivas:
			c.queue_free()
		g.queue_free()
	await _esperar(20)
	jugador.modelo.rotation.y = jugador.camara.giro

	var ap := jugador.cuerpo.animacion()
	var faltan := ["quieto_dos", "golpe_dos", "disparar", "quieto_rifle", "disparar_rifle"].filter(func(n): return not ap.has_animation(n))
	_ok(faltan.is_empty(), "el humano trae las animaciones de armas %s" % ("" if faltan.is_empty() else str(faltan)))

	# --- dos manos
	await _equipar("Lanza de resonancia")
	_ok(jugador.agarre == "dos_manos", "la Lanza se agarra con las dos manos")
	await _esperar(20)
	_ok(_actual() == "quieto_dos", "y se espera en guardia con ella")
	var c := _blanco(2.6)
	await _atacar()
	_ok(_actual() == "golpe_dos", "el ataque ligero es una estocada")
	await _esperar(20)
	_ok(c.vida < 999.0, "que llega más lejos que un puñetazo (2.6 m)")
	c.queue_free()
	await _esperar(40)

	# --- pistola
	await _equipar("Pistola de pulsos")
	_ok(jugador.agarre == "pistola", "la Pistola es arma de fuego")
	c = _blanco(12.0)
	var lejos := _blanco(30.0)
	var de_lado := _blanco(8.0, 6.0)
	await _atacar()
	_ok(_actual() == "disparar", "el ataque ligero dispara")
	await _esperar(10)
	_ok(c.vida < 999.0, "y le da al de enfrente a 12 m")
	_ok(lejos.vida == 999.0 and de_lado.vida == 999.0, "pero no al que está fuera de alcance ni al de un lado")
	await _esperar(40)

	# --- disparo cargado: atraviesa
	c.vida = 999.0
	var detras := _blanco(16.0)
	await _atacar(30)
	await _esperar(30)
	_ok(c.vida < 999.0 and detras.vida < 999.0, "el disparo cargado atraviesa a dos en línea")
	_ok(999.0 - c.vida > 20.0, "y pega más fuerte (%.0f)" % (999.0 - c.vida))
	for x in [c, lejos, de_lado, detras]:
		x.queue_free()
	await _esperar(40)

	# --- rifle
	await _equipar("Rifle de pulsos")
	await _esperar(20)
	_ok(jugador.agarre == "rifle" and _actual() == "quieto_rifle", "con el Rifle, se espera con él cruzado")
	c = _blanco(28.0)
	await _atacar()
	_ok(_actual() == "disparar_rifle", "y dispara al hombro")
	await _esperar(10)
	_ok(c.vida < 999.0, "con más alcance que la pistola (28 m)")
	c.queue_free()

	# --- los milicianos disparan su rifle
	var m := Criatura.new()
	m.configurar("miliciano", jugador.global_position)
	escena.add_child(m)
	m.global_position = jugador.global_position + Vector3(9, 0, 0)
	await _esperar(10)
	var mh := m._modelo as ModeloHumanoCriatura
	_ok(mh.agarre == "rifle", "el Miliciano lleva el rifle como rifle")
	var disparo := false
	jugador.invulnerable = true
	for i in 360:
		await get_tree().physics_frame
		if mh._actual == "disparar_rifle":
			disparo = true
			break
	_ok(disparo, "y te dispara con él")
	jugador.invulnerable = false

	print("RESULTADO: %s (%d fallos)" % ["TODO BIEN" if fallos == 0 else "HAY FALLOS", fallos])
	get_tree().quit(1 if fallos else 0)
