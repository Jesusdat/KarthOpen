extends Node
## Prueba automática del paso 9: el bando de la Progenie (La Colmena).
##   godot --headless res://pruebas/prueba_paso9.tscn

const COLONIA := "res://mundo/regiones/colonia/colonia.tscn"
const COLMENA := "res://mundo/regiones/colmena/colmena.tscn"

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


func _opcion(inicio: String) -> bool:
	for o in UIBuilder.estado.leer("dialogo.opciones"):
		if String(o.texto).begins_with(inicio):
			UIBuilder.obtener(DialogoUI.RUTA).accion.emit("opcion", {"id": o.id})
			return true
	return false


func _correr() -> void:
	Partida.borrar_guardado()
	Partida.cambiar_escena = _cambiar
	_cambiar(COLONIA)
	await _esperar(20)

	# --- nueva partida de la Progenie desde el menú de la Colonia
	var bandos: Array = []
	UIBuilder.obtener(Interfaz.MENU).accion.emit("nueva", {})
	await _esperar(2)
	bandos = UIBuilder.estado.leer("bandos.lista")
	_ok(not bandos[1].cerrado and bandos[1].nombre == "La Progenie", "la Progenie ya se puede elegir")
	UIBuilder.obtener(Interfaz.ELEGIR_BANDO).accion.emit("bando", {"id": "enjambre"})
	await _esperar(25)
	_ok(escena.name == "Colmena" and Partida.region_nombre == "La Colmena", "la Progenie empieza en La Colmena")
	_ok(UIBuilder.obtener(Interfaz.ELEGIR_CLASE) != null, "y allá se elige la clase")
	var clases: Array = UIBuilder.estado.leer("clases.lista")
	_ok(clases.map(func(c): return c.id) == ["bruto", "lanzador", "acechador"], "Bruto, Lanzador y Acechador")
	UIBuilder.obtener(Interfaz.ELEGIR_CLASE).accion.emit("clase", {"id": "acechador"})
	await _esperar(3)
	var interfaz: Interfaz = escena.get_node("Interfaz")
	var jugador: Jugador = escena.get_node("Jugador")
	var creador: CreadorPersonaje = null
	for c in interfaz.get_children():
		if c is CreadorPersonaje:
			creador = c
	_ok(creador != null and String(creador.catalogo.get("nombre", "")) == "Progenie", "el creador usa el catálogo de la Progenie")
	creador.poner_color("piel", 2)
	creador.aceptar()
	await _esperar(3)
	_ok(jugador.cuerpo.color_de("piel").is_equal_approx(CuerpoHumano.catalogo("enjambre")["colores"]["piel"][2]), "con su carne verdosa")
	_ok(jugador.ficha.equipo["arma"] == "Espolón injertado", "empieza con el Espolón injertado")
	_ok(UIBuilder.estado.leer("voz.quien") == "LA REINA", "le habla la Reina, no Custodia")
	_ok(Partida.nombre_sincronia() == "Contaminación" and Partida.nombre_umbral() == "Pura", "su Sincronía se llama Contaminación")

	# --- habilidades del Acechador
	var c := Criatura.new()
	c.configurar("miliciano", jugador.global_position)
	escena.add_child(c)
	c.global_position = jugador.global_position + (-(jugador.camara.base_plana().z)) * 5.0
	c.vida_max = 999.0
	c.vida = 999.0
	c.set_physics_process(false)
	await _esperar(5)
	jugador.energia = jugador.energia_max
	var r := jugador.usar_habilidad(1)        # Salto a la presa
	await _esperar(2)
	_ok(r.get("ok", false) and c.vida < 999.0 and jugador.global_position.distance_to(c.global_position) < 2.5, "Salto a la presa te deja junto al miliciano y le pega")

	# --- los milicianos son humanos de MPFB2
	_ok(c._modelo is ModeloHumanoCriatura and c.nombre == "Miliciano", "el Miliciano es un humano de MPFB2")
	c.set_physics_process(true)
	jugador.vida = jugador.vida_max
	jugador._inv_golpe = 0.0
	var v0 := jugador.vida
	var t := 0.0
	while t < 6.0 and jugador.vida == v0:
		await get_tree().physics_frame
		t += 1.0 / 60.0
		jugador._inv_golpe = 0.0
	_ok(jugador.vida < v0, "y pelea (%.1f s)" % t)
	c.queue_free()
	await _esperar(5)
	var tipos := {}
	for x in get_tree().get_nodes_in_group("criaturas"):
		tipos[x.tipo] = true
	_ok(tipos.has("miliciano") and tipos.has("francotirador") and tipos.has("guardia") and tipos.has("capitan"), "en La Colmena hay milicianos, francotiradores, guardias y el Capitán")

	# --- misiones de la Progenie con el Señor de la Prole
	var senor: NPC = escena.get_node("NPCs/SenorProle")
	interfaz.abrir_dialogo(senor)
	_ok(_opcion("Orden nueva: Primer bocado"), "el Señor de la Prole da \"Primer bocado\"")
	_opcion("Acepto")
	for i in 5:
		var m := Criatura.new()
		m.configurar("miliciano", jugador.global_position)
		escena.add_child(m)
		m.global_position = jugador.global_position + Vector3(40, 0, 0)
		m.recibir_golpe({"dano": 9999.0, "origen": jugador})
	await _esperar(3)
	_ok(String(UIBuilder.estado.leer("mision.texto")).contains("vuelve con el Señor de la Prole"), "el HUD dice a quién volver")
	interfaz.dialogo.abrir(senor)
	_ok(_opcion("Entregar") and Partida.misiones.indice == 1, "entregar la misión")
	var disponibles := 0
	for i in range(Partida.misiones.lista.size()):
		if Partida.misiones.disponible(Partida.misiones.lista[i]):
			disponibles += 1
	_ok(disponibles >= 4, "%d misiones de la Progenie se pueden hacer en La Colmena" % disponibles)

	# --- NPC de la colmena con nombres de Karth
	var nombres := []
	for n in get_tree().get_nodes_in_group("npcs"):
		nombres.append((n as NPC).nombre)
	_ok(nombres.has("Simbionte") and nombres.has("Moldeador"), "el Simbionte cura y el Moldeador compra")

	# --- guardar y continuar en La Colmena
	jugador.global_position = Vector3(256, 30, 300)
	Partida.guardar()
	_cambiar(COLONIA)
	await _esperar(20)
	Partida.usar_jugador(escena.get_node("Jugador"))
	Partida.cargar()
	await _esperar(25)
	_ok(escena.name == "Colmena" and Partida.bando == "enjambre" and (escena.get_node("Jugador") as Jugador).ficha.clase == "acechador", "Continuar vuelve a La Colmena con tu Acechador")
	_ok((escena.get_node("Jugador") as Jugador).cuerpo.color_de("piel").is_equal_approx(CuerpoHumano.catalogo("enjambre")["colores"]["piel"][2]), "y con su apariencia de la Progenie")
	Partida.borrar_guardado()

	print("RESULTADO: %s (%d fallos)" % ["TODO BIEN" if fallos == 0 else "HAY FALLOS", fallos])
	get_tree().quit(1 if fallos else 0)
