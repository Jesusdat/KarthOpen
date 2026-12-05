extends Node
## Prueba automática del paso 10: animaciones del humano (correr, esquivar, recibir, golpe pesado,
## saltar y morir) en el jugador y en los enemigos humanos.
##   godot --headless res://pruebas/prueba_paso10.tscn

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


func _correr() -> void:
	escena = load("res://mundo/regiones/colonia/colonia.tscn").instantiate()
	add_child(escena)
	await _esperar(20)
	jugador = escena.get_node("Jugador")
	jugador.elegir_clase("soldado")
	jugador.ficha.desequipar("arma")        # a mano limpia: los golpes de siempre (las armas, en la prueba 16)
	UIBuilder.cerrar_todo()
	for g in get_tree().get_nodes_in_group("guaridas_prueba"):
		for c in (g as Guarida).vivas:
			c.queue_free()
		g.queue_free()
	await _esperar(30)

	var ap := jugador.cuerpo.animacion()
	var faltan := ["quieto", "caminar", "correr", "esquivar", "recibir", "golpe", "golpe_pesado", "apuntar", "saltar", "morir"].filter(func(n): return not ap.has_animation(n))
	_ok(faltan.is_empty(), "el humano trae todas las animaciones %s" % ("" if faltan.is_empty() else str(faltan)))
	_ok(ap.get_animation("correr").loop_mode == Animation.LOOP_LINEAR and ap.get_animation("morir").loop_mode == Animation.LOOP_NONE, "correr se repite y morir no")

	# --- caminar y correr
	Input.action_press("adelante")
	await _esperar(30)
	_ok(_actual() == "caminar", "al caminar: caminar")
	var v_caminar := Vector2(jugador.velocity.x, jugador.velocity.z).length()
	Input.action_press("correr")
	await _esperar(40)
	_ok(_actual() == "correr", "con Shift: correr")
	var v_correr := Vector2(jugador.velocity.x, jugador.velocity.z).length()
	_ok(v_caminar >= 5.0 and v_correr >= 9.0, "camina a %.1f m/s y corre a %.1f m/s" % [v_caminar, v_correr])
	Input.action_release("correr")

	# --- esquivar
	Input.action_press("esquivar")
	await _esperar(2)
	Input.action_release("esquivar")
	_ok(_actual() == "esquivar", "C: esquivar")
	await _esperar(40)
	Input.action_release("adelante")
	await _esperar(20)
	_ok(_actual() == "quieto", "y vuelve a quieto")

	# --- saltar
	Input.action_press("saltar")
	await _esperar(2)
	Input.action_release("saltar")
	await _esperar(15)
	_ok(_actual() == "saltar", "en el aire: saltar")
	await _esperar(60)

	# --- golpe pesado (mantener atacar)
	jugador.estamina = jugador.estamina_max
	Input.action_press("atacar")
	await _esperar(30)
	Input.action_release("atacar")
	await _esperar(2)
	_ok(_actual() == "golpe_pesado", "mantener clic: golpe pesado con las dos manos")
	await _esperar(70)

	# --- recibir un golpe
	jugador._inv_golpe = 0.0
	jugador.recibir_golpe({"dano": 5.0, "punto": jugador.global_position + Vector3.UP, "empuje": 2.0})
	await _esperar(2)
	_ok(_actual() == "recibir", "al recibir daño: recibir")
	await _esperar(40)

	# --- morir
	jugador._inv_golpe = 0.0
	jugador.recibir_golpe({"dano": 99999.0, "punto": jugador.global_position + Vector3.UP})
	await _esperar(10)
	_ok(_actual() == "morir" and is_zero_approx(jugador.modelo.rotation.x), "al caer: morir (sin girar el modelo)")
	jugador.revivir()
	await _esperar(5)
	_ok(_actual() == "quieto", "al revivir: quieto")

	# --- enemigo humano: corre al perseguir y cae de espaldas
	var m := Criatura.new()
	m.configurar("miliciano", jugador.global_position)
	escena.add_child(m)
	m.global_position = jugador.global_position + Vector3(14, 0, 0)
	jugador.invulnerable = true
	var corrio := false
	for i in 120:
		await get_tree().physics_frame
		if (m._modelo as ModeloHumanoCriatura)._actual == "correr":
			corrio = true
	_ok(corrio, "el Miliciano corre para alcanzarte")
	m.recibir_golpe({"dano": 9999.0, "origen": jugador})
	await _esperar(10)
	_ok(is_instance_valid(m) and (m._modelo as ModeloHumanoCriatura)._actual == "morir", "y al morir cae de espaldas")
	jugador.invulnerable = false

	print("RESULTADO: %s (%d fallos)" % ["TODO BIEN" if fallos == 0 else "HAY FALLOS", fallos])
	get_tree().quit(1 if fallos else 0)
