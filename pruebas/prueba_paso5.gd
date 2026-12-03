extends Node
## Prueba automática del paso 5: menú, bando, misiones, NPC, Ecos/Sincronía, nuevas
## criaturas y guardado.   godot --headless res://pruebas/prueba_paso5.tscn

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


func _segundos(s: float) -> void:
	await _esperar(int(s * 60.0))


func _ready() -> void:
	_correr.call_deferred()


func _npc(id: String) -> NPC:
	for n in get_tree().get_nodes_in_group("npcs"):
		if (n as NPC).id == id:
			return n
	return null


## Pulsa la opción del diálogo cuyo texto empieza con `inicio`. Devuelve si la encontró.
func _opcion(inicio: String) -> bool:
	for o in UIBuilder.estado.leer("dialogo.opciones"):
		if String(o.texto).begins_with(inicio):
			UIBuilder.obtener(DialogoUI.RUTA).accion.emit("opcion", {"id": o.id})
			return true
	return false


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

	# --- menú principal → bando → clase
	_ok(UIBuilder.obtener(Interfaz.MENU) != null and UIBuilder.estado.leer("menu.hay_partida") == false, "menú principal sin partida guardada")
	UIBuilder.obtener(Interfaz.MENU).accion.emit("nueva", {})
	await _esperar(2)
	_ok(UIBuilder.obtener(Interfaz.ELEGIR_BANDO) != null, "Nueva partida pide el bando")
	var bandos: Array = UIBuilder.estado.leer("bandos.lista")
	_ok(bandos.size() == 3 and not bandos[0].cerrado and not bandos[1].cerrado and bandos[2].cerrado, "Colonos y Progenie disponibles; Antiguos próximamente")
	UIBuilder.obtener(Interfaz.ELEGIR_BANDO).accion.emit("bando", {"id": "colonos"})
	await _esperar(2)
	UIBuilder.obtener(Interfaz.ELEGIR_CLASE).accion.emit("clase", {"id": "soldado"})
	await _esperar(3)
	var creador: CreadorPersonaje = null
	for c in interfaz.get_children():
		if c is CreadorPersonaje:
			creador = c
	_ok(creador != null, "después de la clase sale el creador de personaje")
	creador.aceptar()
	await _esperar(2)
	_ok(jugador.ficha.clase == "soldado" and Partida.bando == "colonos" and Partida.creditos == 20, "partida nueva: Soldado de los Colonos con 20 créditos")
	_ok(Partida.misiones.lista.size() >= 6, "carga la cadena de misiones de los Colonos (%d)" % Partida.misiones.lista.size())

	# --- NPC en la colonia
	_ok(get_tree().get_nodes_in_group("npcs").size() == 5, "hay 5 NPC en la colonia (con el tablón)")
	var intendente := _npc("intendente")
	jugador.global_position = intendente.global_position + Vector3(1.2, 0.5, 0)
	await _esperar(5)
	_ok(String(UIBuilder.estado.leer("interaccion.texto")).contains("Intendente"), "acercarse muestra \"[E] Hablar con Intendente\"")
	Input.action_press("interactuar")
	await _esperar(2)
	Input.action_release("interactuar")
	await _esperar(2)
	_ok(interfaz.dialogo.abierto(), "E abre el diálogo")

	# --- misión 000: matar 5 Nidales
	_ok(_opcion("Orden nueva: Plaga en las llanuras"), "el Intendente ofrece \"Plaga en las llanuras\"")
	_ok(_opcion("Acepto"), "aceptar la misión")
	_ok(Partida.misiones.aceptada, "la misión queda aceptada")
	interfaz.dialogo.cerrar()
	for i in 5:
		_matar("nidal")
	await _esperar(3)
	_ok(Partida.misiones.avance(jugador.ficha) == 5, "las 5 bajas cuentan")
	_ok(String(UIBuilder.estado.leer("mision.texto")).contains("5/5"), "el HUD muestra 5/5")
	_ok(Partida.ecos > 0 and Partida.creditos > 20, "matar da Ecos (%d) y créditos" % Partida.ecos)
	var ecos0 := Partida.ecos
	var cr0 := Partida.creditos
	interfaz.abrir_dialogo(intendente)
	_ok(_opcion("Entregar"), "entregar la misión")
	_ok(Partida.misiones.indice == 1 and Partida.creditos == cr0 + 40 and Partida.ecos == ecos0 + 120, "premio: +40 cr y 120 Ecos (60 XP × 2)")
	_ok(Partida.hay_guardado(), "al entregar se guarda la partida")

	# --- misión 001 (Corredores) y 002 (recolectar)
	_ok(_opcion("Orden nueva: Corredores"), "sigue la de los Corredores")
	_opcion("Acepto")
	for i in 4:
		_matar("corredor")
	await _esperar(2)
	interfaz.dialogo.abrir(intendente)
	_opcion("Entregar")
	_ok(Partida.misiones.indice == 2, "Corredores entregada")
	_opcion("Orden nueva")
	_opcion("Acepto")
	jugador.ficha.agregar("Fragmento de cristal", 3)
	interfaz.abrir_dialogo(intendente)
	var item_premio := jugador.ficha.cantidad("Chaleco reforzado")
	_ok(_opcion("Entregar"), "entregar los 3 Fragmentos")
	_ok(jugador.ficha.cantidad("Fragmento de cristal") == 0 and jugador.ficha.cantidad("Chaleco reforzado") == item_premio + 1, "se llevan los fragmentos y dan el Chaleco reforzado")
	_ok(UIBuilder.estado.leer("voz.visible") == true, "Custodia habla al terminar (texto \"ai\" de Karth)")

	# --- tienda
	_ok(_opcion("Tienda"), "el Intendente tiene tienda")
	var kits := jugador.ficha.cantidad("Kit médico")
	var cr := Partida.creditos
	_ok(_opcion("Comprar Kit médico —") and jugador.ficha.cantidad("Kit médico") == kits + 1 and Partida.creditos == cr - 25, "comprar un Kit médico (25 cr)")
	interfaz.dialogo.cerrar()

	# --- médica
	jugador.vida = 40.0
	interfaz.abrir_dialogo(_npc("medico"))
	var costo := interfaz.dialogo.costo_curar()
	cr = Partida.creditos
	_ok(_opcion("Curarme (") and jugador.vida == jugador.vida_max and Partida.creditos == cr - costo, "la Médica cura cobrando %d cr" % costo)

	# --- herrero
	jugador.ficha.agregar("Glándula de Nidal", 4)
	interfaz.abrir_dialogo(_npc("herrero"))
	_opcion("Vender lo que me sobra")
	cr = Partida.creditos
	_ok(_opcion("Vender todos los materiales") and jugador.ficha.cantidad("Glándula de Nidal") == 0 and Partida.creditos > cr, "el Herrero compra los materiales")
	interfaz.dialogo.cerrar()

	# --- Nodo de Custodia: implantes, Sincronía
	Partida.ganar_ecos(600)
	var nivel := Partida.nivel()
	_ok(nivel >= 3, "los Ecos suben el nivel de Eco (%d)" % nivel)
	_ok(jugador.ficha.nivel == nivel, "y el nivel del personaje")
	interfaz.abrir_dialogo(_npc("nodo"))
	var vida_max0 := jugador.vida_max
	var dano0 := jugador.ficha.dano_extra()
	var sinc0 := Partida.sincronia
	_ok(_opcion("Implantar Bucle de sutura"), "el Nodo ofrece implantes de Karth")
	_ok(Partida.implantes.has("bucle_sutura") and Partida.sincronia > sinc0, "implantar sube la Sincronía (%d)" % Partida.sincronia)
	_ok(jugador.ficha.regen_vida() >= 3.0, "el Bucle de sutura da +3 vida/s")
	Partida.ecos += 500
	interfaz.dialogo.abrir(_npc("nodo"))
	_opcion("Implantar")
	_ok(jugador.ficha.dano_extra() > dano0 or jugador.vida_max > vida_max0, "otro implante mejora al personaje")
	var n_impl := Partida.implantes.size()
	cr = Partida.creditos
	Partida.ganar_creditos(200)
	interfaz.dialogo.abrir(_npc("nodo"))
	_ok(_opcion("Purgar Bucle de sutura") and Partida.implantes.size() == n_impl - 1, "purgar quita un implante")
	interfaz.dialogo.cerrar()
	Partida.cambiar_sincronia(30)
	_ok(Partida.umbral() >= 1, "la Sincronía sube de umbral (%s)" % SincroniaKarth.nombre_umbral(Partida.umbral()))

	# --- escupidor: charco ácido donde estabas
	await _segundos(0.5)
	jugador.vida = jugador.vida_max
	jugador._inv_golpe = 0.0
	jugador.global_position = Vector3(300, 0, 320)
	jugador.global_position.y = (escena.get_node("Terreno") as TerrenoKarth).altura_en(300, 320) + 0.2
	jugador.velocity = Vector3.ZERO
	var esc := Criatura.new()
	esc.configurar("escupidor", jugador.global_position)
	escena.add_child(esc)
	esc.global_position = jugador.global_position + Vector3(8, 0.5, 0)
	var v0 := jugador.vida
	var t := 0.0
	var vio_marca := false
	while t < 6.0 and jugador.vida == v0:
		await get_tree().physics_frame
		t += 1.0 / 60.0
		if esc._marca_area:
			vio_marca = true
		jugador._inv_golpe = 0.0
	_ok(vio_marca, "el Escupidor marca un círculo rojo antes de escupir")
	_ok(jugador.vida < v0, "si no te mueves, el charco ácido te quema (%.1f s)" % t)
	esc.queue_free()

	# --- guardián: invoca Nidales
	var g := Criatura.new()
	g.configurar("guardian", jugador.global_position)
	escena.add_child(g)
	g.global_position = jugador.global_position + Vector3(10, 0.5, 0)
	g._ataque = {"nombre": "guardian_invocar", "datos": DatosCfg.seccion("res://datos/criaturas.cfg", "guardian_invocar")}
	g._ataque_especial("invocar", g._ataque["datos"])
	await _esperar(3)
	var invocados := get_tree().get_nodes_in_group("criaturas").filter(func(c): return c.get("invocador") == g).size()
	_ok(invocados == 3, "el Guardián invoca 3 Nidales")
	_ok(g.es_jefe and g.vida_max >= 500, "el Guardián es jefe con mucha vida")
	for c in get_tree().get_nodes_in_group("criaturas"):
		c.queue_free()
	await _esperar(3)

	# --- pausa
	interfaz.pausar()
	_ok(get_tree().paused and UIBuilder.obtener(Interfaz.PAUSA) != null, "Esc pausa el juego")
	interfaz.reanudar()
	_ok(not get_tree().paused, "Continuar lo reanuda")

	# --- guardar y cargar
	jugador.global_position = Vector3(200, 30, 200)
	var guardado := {"cr": Partida.creditos, "ecos": Partida.ecos, "sinc": Partida.sincronia,
			"impl": Partida.implantes.duplicate(), "mis": Partida.misiones.indice, "inv": jugador.ficha.inventario.duplicate(),
			"arma": jugador.ficha.equipo["arma"]}
	_ok(Partida.guardar() == OK, "guardar partida")
	Partida.creditos = 0
	Partida.ecos = 0
	Partida.implantes.clear()
	Partida.misiones.indice = 0
	jugador.ficha.inventario.clear()
	jugador.global_position = Vector3(300, 30, 300)
	_ok(Partida.cargar(), "cargar partida")
	_ok(Partida.creditos == guardado.cr and Partida.ecos == guardado.ecos and Partida.sincronia == guardado.sinc, "vuelven créditos, Ecos y Sincronía")
	_ok(Partida.implantes == guardado.impl and Partida.misiones.indice == guardado.mis, "vuelven implantes y misiones")
	_ok(jugador.ficha.inventario == guardado.inv and jugador.ficha.equipo["arma"] == guardado.arma, "vuelven inventario y equipo")
	_ok(jugador.global_position.distance_to(Vector3(200, 30, 200)) < 1.0, "y el lugar donde estabas")
	interfaz.mostrar_menu()
	_ok(UIBuilder.estado.leer("menu.hay_partida") == true, "el menú ofrece Continuar")
	Partida.borrar_guardado()

	print("RESULTADO: %s (%d fallos)" % ["TODO BIEN" if fallos == 0 else "HAY FALLOS", fallos])
	get_tree().quit(1 if fallos else 0)
