extends Node
## Prueba automática del paso 11: el bando de los Antiguos (El Santuario Velado).
##   godot --headless res://pruebas/prueba_paso11.tscn

const COLONIA := "res://mundo/regiones/colonia/colonia.tscn"
const SANTUARIO := "res://mundo/regiones/santuario/santuario.tscn"
const RUINAS := "res://mundo/regiones/ruinas/ruinas.tscn"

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

	# --- nueva partida de los Antiguos desde el menú de la Colonia
	var bandos: Array = []
	UIBuilder.obtener(Interfaz.MENU).accion.emit("nueva", {})
	await _esperar(2)
	bandos = UIBuilder.estado.leer("bandos.lista")
	_ok(not bandos[2].cerrado and bandos[2].nombre == "Los Antiguos", "los Antiguos ya se pueden elegir")
	UIBuilder.obtener(Interfaz.ELEGIR_BANDO).accion.emit("bando", {"id": "antiguos"})
	await _esperar(25)
	_ok(escena.name == "Santuario" and Partida.region_nombre == "El Santuario Velado", "los Antiguos empiezan en el Santuario Velado")
	_ok(UIBuilder.obtener(Interfaz.ELEGIR_CLASE) != null, "y allá se elige la clase")
	var clases: Array = UIBuilder.estado.leer("clases.lista")
	_ok(clases.map(func(c): return c.id) == ["vigilante", "tejedor", "errante"], "Vigilante, Tejedor y Errante")
	UIBuilder.obtener(Interfaz.ELEGIR_CLASE).accion.emit("clase", {"id": "vigilante"})
	await _esperar(3)
	var interfaz: Interfaz = escena.get_node("Interfaz")
	var jugador: Jugador = escena.get_node("Jugador")
	var creador: CreadorPersonaje = null
	for c in interfaz.get_children():
		if c is CreadorPersonaje:
			creador = c
	_ok(creador != null and String(creador.catalogo.get("nombre", "")) == "Antiguos", "el creador usa el catálogo de los Antiguos")
	creador.poner_color("piel", 2)
	creador.aceptar()
	await _esperar(3)
	_ok(jugador.cuerpo.color_de("piel").is_equal_approx(CuerpoHumano.catalogo("antiguos")["colores"]["piel"][2]), "con su piel pálida")
	_ok(jugador.ficha.equipo["arma"] == "Vara de luz", "empieza con la Vara de luz")
	_ok(UIBuilder.estado.leer("voz.quien") == "CUSTODIA", "le habla Custodia")
	_ok(Partida.nombre_sincronia() == "Vínculo" and Partida.nombre_umbral() == "Ajeno", "su Sincronía se llama Vínculo")

	# --- habilidades del Vigilante
	var c := Criatura.new()
	c.configurar("blindado", jugador.global_position)
	escena.add_child(c)
	c.global_position = jugador.global_position + (-(jugador.camara.base_plana().z)) * 2.5
	c.vida_max = 999.0
	c.vida = 999.0
	c.set_physics_process(false)
	await _esperar(5)
	jugador.energia = jugador.energia_max
	var r := jugador.usar_habilidad(0)        # Golpe de égida
	await _esperar(2)
	_ok(r.get("ok", false) and c.vida < 999.0, "Golpe de égida le pega al Blindado")
	r = jugador.usar_habilidad(3)            # Bastión
	_ok(r.get("ok", false) and jugador.escudo > 0.0, "Bastión da escudo")

	# --- los milicianos son humanos de MPFB2
	_ok(c._modelo is ModeloHumanoCriatura and c.nombre == "Blindado", "el Blindado es un humano de MPFB2")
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
	var faltan := ["nidal", "corredor", "vigia", "excavador", "ascua", "guardian", "miliciano", "francotirador", "capitan", "blindado", "comandante"].filter(func(x): return not tipos.has(x))
	_ok(faltan.is_empty(), "en el Santuario están todas sus criaturas %s" % ("" if faltan.is_empty() else str(faltan)))

	# --- misiones de los Antiguos con el Altar de Custodia
	var senor: NPC = escena.get_node("NPCs/AltarCustodia")
	interfaz.abrir_dialogo(senor)
	_ok(_opcion("Orden nueva: Despertar"), "el Altar de Custodia da \"Despertar\"")
	_opcion("Acepto")
	for i in 5:
		var m := Criatura.new()
		m.configurar("nidal", jugador.global_position)
		escena.add_child(m)
		m.global_position = jugador.global_position + Vector3(40, 0, 0)
		m.recibir_golpe({"dano": 9999.0, "origen": jugador})
	await _esperar(3)
	_ok(String(UIBuilder.estado.leer("mision.texto")).contains("vuelve con Custodia"), "el HUD dice a quién volver")
	interfaz.dialogo.abrir(senor)
	_ok(_opcion("Entregar") and Partida.misiones.indice == 1, "entregar la misión")
	var disponibles := 0
	for i in range(Partida.misiones.lista.size()):
		if Partida.misiones.disponible(Partida.misiones.lista[i]):
			disponibles += 1
	_ok(disponibles >= 14, "%d misiones de los Antiguos se pueden hacer" % disponibles)

	# --- NPC de la colmena con nombres de Karth
	var nombres := []
	for n in get_tree().get_nodes_in_group("npcs"):
		nombres.append((n as NPC).nombre)
	_ok(nombres.has("Tejedora Ilen") and nombres.has("Forjador Aurel") and nombres.has("Nodo del Santuario"), "la Tejedora cura, el Forjador compra y hay un Nodo")

	# --- el arco baja a las Ruinas profundas, y desde allá se vuelve
	var arco: Portal = escena.get_node("PortalRuinas")
	arco.interactuar(jugador)
	await _esperar(25)
	_ok(escena.name == "Ruinas", "el arco del noroeste baja a las Ruinas profundas")
	var vuelta: Portal = escena.get_node("PortalSantuario")
	_ok((escena.get_node("Jugador") as Jugador).global_position.distance_to(vuelta.global_position) < 15.0, "llegas junto al arco del Santuario")
	vuelta.interactuar(escena.get_node("Jugador"))
	await _esperar(25)
	_ok(escena.name == "Santuario" and Vector2((escena.get_node("Jugador") as Jugador).global_position.x, (escena.get_node("Jugador") as Jugador).global_position.z).distance_to(Vector2(90, 84)) < 25.0, "y vuelves al Santuario junto a su arco")
	jugador = escena.get_node("Jugador")

	# --- guardar y continuar en el Santuario
	jugador.global_position = Vector3(256, 30, 300)
	Partida.guardar()
	_cambiar(COLONIA)
	await _esperar(20)
	Partida.usar_jugador(escena.get_node("Jugador"))
	Partida.cargar()
	await _esperar(25)
	_ok(escena.name == "Santuario" and Partida.bando == "antiguos" and (escena.get_node("Jugador") as Jugador).ficha.clase == "vigilante", "Continuar vuelve al Santuario con tu Vigilante")
	_ok((escena.get_node("Jugador") as Jugador).cuerpo.color_de("piel").is_equal_approx(CuerpoHumano.catalogo("antiguos")["colores"]["piel"][2]), "y con su apariencia de los Antiguos")
	Partida.borrar_guardado()

	print("RESULTADO: %s (%d fallos)" % ["TODO BIEN" if fallos == 0 else "HAY FALLOS", fallos])
	get_tree().quit(1 if fallos else 0)
