extends Node
## Prueba automática del paso 8: segunda región (Ruinas profundas) y viajes entre regiones.
##   godot --headless res://pruebas/prueba_paso8.tscn

const COLONIA := "res://mundo/regiones/colonia/colonia.tscn"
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


## En la prueba, "cambiar de escena" cambia el hijo de este nodo.
func _cambiar(ruta: String) -> void:
	if escena:
		remove_child(escena)
		escena.queue_free()
	UIBuilder.cerrar_todo()
	escena = (load(ruta) as PackedScene).instantiate()
	add_child(escena)


func _jugador() -> Jugador:
	return escena.get_node("Jugador")


func _correr() -> void:
	Partida.borrar_guardado()
	Partida.cambiar_escena = _cambiar
	_cambiar(COLONIA)
	await _esperar(20)
	UIBuilder.cerrar_todo()
	Partida.nueva("colonos")
	_jugador().elegir_clase("ingeniero")
	Partida.usar_jugador(_jugador())
	_jugador().aplicar_apariencia({"formas": {"genero": 0.7}})
	_jugador().ficha.agregar("Fragmento de cristal", 2)
	Partida.ganar_creditos(55)
	Partida.misiones.aceptar()
	Partida.misiones.progreso = 3
	await _esperar(3)
	_ok(Partida.region_nombre == "Colonia", "empieza en la Colonia")

	# --- el portal de la Colonia lleva a las Ruinas
	var portal: Portal = escena.get_node("PortalRuinas")
	_ok(portal.destino == RUINAS, "la Colonia tiene un portal a las Ruinas profundas")
	_jugador().global_position = portal.global_position + Vector3(0, 0.3, 1.2)
	await _esperar(5)
	_ok(String(UIBuilder.estado.leer("interaccion.texto")).contains("Ruinas"), "acercarse muestra \"[E] Descender a las Ruinas profundas\"")
	var cr := Partida.creditos
	portal.interactuar(_jugador())
	await _esperar(25)
	_ok(Partida.region_nombre == "Ruinas profundas" and escena.name == "Ruinas", "viajar carga las Ruinas profundas")
	var j := _jugador()
	var entrada: Node3D = escena.get_node("desde_colonia")
	_ok(Vector2(j.global_position.x - entrada.global_position.x, j.global_position.z - entrada.global_position.z).length() < 1.5, "apareces en la entrada que viene de la Colonia")
	_ok(j.ficha.clase == "ingeniero" and j.ficha.cantidad("Fragmento de cristal") == 2, "conservas clase e inventario")
	_ok(Partida.creditos == cr and Partida.misiones.progreso == 3, "y créditos y misiones")
	_ok(absf(j.cuerpo.forma("genero") - 0.7) < 0.01, "y tu apariencia")
	_ok(UIBuilder.obtener(Interfaz.MENU) == null, "sin volver al menú")

	# --- lo que hay en las Ruinas
	await _esperar(10)
	var tipos := {}
	for c in get_tree().get_nodes_in_group("criaturas"):
		tipos[c.tipo] = tipos.get(c.tipo, 0) + 1
	_ok(tipos.has("zangano") and tipos.has("centinela") and tipos.has("eco"), "hay Zánganos, Centinelas y el Eco de las Ruinas (%s)" % str(tipos))
	var eco: Criatura = null
	for c in get_tree().get_nodes_in_group("criaturas"):
		if c.tipo == "eco":
			eco = c
	_ok(eco and eco.es_jefe and eco.nombre == "Eco de las Ruinas", "el Eco es jefe, con su nombre de Karth")
	var nodo: NPC = escena.get_node("NPCs/NodoProfundo")
	Partida.ganar_ecos(3000)
	var ofertas := Partida.ofertas("nodo_ruinas")
	_ok(not ofertas.is_empty() and SincroniaKarth.nodo_de(ofertas[0]) == "nodo_ruinas", "el Nodo profundo ofrece los implantes de las ruinas (%s)" % ", ".join(ofertas))
	var interfaz: Interfaz = escena.get_node("Interfaz")
	interfaz.abrir_dialogo(nodo)
	_ok(String(UIBuilder.estado.leer("dialogo.texto")).contains(SincroniaKarth.SALUDO_PROFUNDO[Partida.umbral()].substr(0, 20)), "con su saludo propio")
	interfaz.dialogo.cerrar()

	# --- el centinela hace un barrido frente a él
	j.vida = j.vida_max
	j._inv_golpe = 0.0
	var cen := Criatura.new()
	cen.configurar("centinela", j.global_position)
	escena.add_child(cen)
	cen.global_position = j.global_position + Vector3(2.0, 0.5, 0)
	var v0 := j.vida
	var t := 0.0
	var vio := false
	while t < 6.0 and j.vida == v0:
		await get_tree().physics_frame
		t += 1.0 / 60.0
		vio = vio or cen._marca_area != null
		j._inv_golpe = 0.0
	_ok(j.vida < v0, "el Centinela pega (%.1f s)" % t)
	cen.queue_free()

	# --- misiones 006-009 ya se pueden hacer
	for i in 6:
		Partida.misiones.indice = i
		Partida.misiones.completadas.clear()
	Partida.misiones.indice = 6
	_ok(Partida.misiones.disponible(Partida.misiones.actual()), "la misión 006 (Zánganos en las Cuevas) ya se puede hacer")
	Partida.misiones.indice = 9
	_ok(Partida.misiones.disponible(Partida.misiones.actual()), "y la 009 (el Eco de las Ruinas)")
	Partida.misiones.indice = 0

	# --- guardar en las Ruinas y continuar desde la Colonia
	j.global_position = Vector3(300, 40, 300)
	Partida.guardar()
	_ok(String(Partida.leer_guardado().get("escena", "")) == RUINAS, "el guardado recuerda la región")
	_cambiar(COLONIA)
	await _esperar(20)
	Partida.usar_jugador(_jugador())
	_ok(Partida.cargar(), "Continuar")
	await _esperar(25)
	_ok(escena.name == "Ruinas" and _jugador().global_position.distance_to(Vector3(300, 40, 300)) < 1.5, "Continuar te lleva a la región y al lugar donde guardaste")
	_ok(_jugador().ficha.clase == "ingeniero", "con tu personaje")

	# --- y de regreso a la Colonia
	var vuelta: Portal = escena.get_node("PortalColonia")
	vuelta.interactuar(_jugador())
	await _esperar(25)
	_ok(escena.name == "Colonia", "el portal de las Ruinas regresa a la Colonia")
	var marca: Node3D = escena.get_node("desde_ruinas")
	_ok(Vector2(_jugador().global_position.x - marca.global_position.x, _jugador().global_position.z - marca.global_position.z).length() < 1.5, "junto al portal de las Ruinas")
	Partida.borrar_guardado()

	print("RESULTADO: %s (%d fallos)" % ["TODO BIEN" if fallos == 0 else "HAY FALLOS", fallos])
	get_tree().quit(1 if fallos else 0)
