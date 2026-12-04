extends Node
## Prueba automática del paso 15: las armas en la mano (modelos/armas/*.json).
##   godot --headless res://pruebas/prueba_paso15.tscn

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


func _correr() -> void:
	# --- cada arma del juego tiene modelo y se arma
	var cfg := DatosCfg.archivo("res://datos/objetos.cfg")
	var armas: Array = Array(cfg.get_sections()).filter(func(s): return String(cfg.get_value(s, "slot", "")) == "arma")
	var sin_modelo: Array = armas.filter(func(s): return not FileAccess.file_exists(String(cfg.get_value(s, "modelo", ""))))
	_ok(armas.size() >= 8 and sin_modelo.is_empty(), "las %d armas tienen modelo %s" % [armas.size(), "" if sin_modelo.is_empty() else str(sin_modelo)])

	Partida.borrar_guardado()
	escena = load("res://mundo/regiones/colonia/colonia.tscn").instantiate()
	add_child(escena)
	await _esperar(20)
	Partida.nueva("colonos")
	var jugador: Jugador = escena.get_node("Jugador")
	jugador.elegir_clase("soldado")
	Partida.usar_jugador(jugador)
	UIBuilder.cerrar_todo()
	await _esperar(5)

	var arma := jugador.cuerpo.arma()
	_ok(arma != null and String(jugador.ficha.equipo["arma"]) != "", "el Soldado lleva su %s en la mano" % jugador.ficha.equipo["arma"])
	_ok(arma != null and arma.get_parent() is BoneAttachment3D and (arma.get_parent() as BoneAttachment3D).bone_name == "hand_r", "pegada al hueso de la mano derecha")
	var mano := (arma.get_parent() as Node3D).global_position
	_ok(arma.global_position.distance_to(mano) < 0.2, "en el puño")

	# --- sigue a la mano al atacar
	var antes := arma.global_position
	jugador.estamina = jugador.estamina_max
	Input.action_press("atacar")
	await _esperar(2)
	Input.action_release("atacar")
	await _esperar(12)
	_ok(arma.global_position.distance_to(antes) > 0.15, "y se mueve con el golpe (%.2f m)" % arma.global_position.distance_to(antes))
	await _esperar(60)

	# --- al cambiar de arma cambia el modelo
	jugador.ficha.agregar("Lanza de resonancia", 1)
	var ok_equipar := jugador.ficha.equipar("Lanza de resonancia")
	await _esperar(3)
	var nueva := jugador.cuerpo.arma()
	_ok(ok_equipar and nueva != null and nueva != arma and nueva.name == "Arma", "equipar la Lanza cambia el arma de la mano")
	var alto := 0.0
	for mi in nueva.find_children("*", "MeshInstance3D", true, false):
		alto = maxf(alto, (mi as MeshInstance3D).get_aabb().size.y)
	_ok(alto > 1.5, "y la lanza es larga (%.1f m)" % alto)
	jugador.ficha.desequipar("arma")
	await _esperar(3)
	_ok(jugador.cuerpo.arma() == null, "sin arma, la mano queda vacía")

	# --- los enemigos humanos también van armados
	var m := Criatura.new()
	m.configurar("miliciano", jugador.global_position)
	escena.add_child(m)
	await _esperar(5)
	_ok((m._modelo as ModeloHumanoCriatura).cuerpo.arma() != null, "el Miliciano lleva su rifle")

	Partida.borrar_guardado()
	print("RESULTADO: %s (%d fallos)" % ["TODO BIEN" if fallos == 0 else "HAY FALLOS", fallos])
	get_tree().quit(1 if fallos else 0)
