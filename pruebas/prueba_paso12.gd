extends Node
## Prueba automática del paso 12: el mundo conectado (Colmena ↔ Colonia ↔ Ruinas ↔ Santuario)
## y que cada misión de cada bando se puede hacer en alguna región a la que se llega.
##   godot --headless res://pruebas/prueba_paso12.tscn

const REGIONES := ["colonia", "ruinas", "colmena", "santuario"]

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


func _ruta(r: String) -> String:
	return "res://mundo/regiones/%s/%s.tscn" % [r, r]


## Lee una región sin abrirla: qué criaturas tiene (guaridas) y a dónde llevan sus arcos.
func _leer(r: String) -> Dictionary:
	var estado := (load(_ruta(r)) as PackedScene).get_state()
	var tipos := {}
	var destinos := []
	for i in estado.get_node_count():
		var props := {}
		for k in estado.get_node_property_count(i):
			props[estado.get_node_property_name(i, k)] = estado.get_node_property_value(i, k)
		var script = props.get("script")
		if script == null:
			continue
		if script.resource_path.ends_with("guarida.gd"):
			tipos[String(props.get("tipo", "nidal"))] = true
		elif script.resource_path.ends_with("portal.gd"):
			destinos.append(String(props.get("destino", "")))
	return {"tipos": tipos, "destinos": destinos}


func _correr() -> void:
	Partida.borrar_guardado()
	Partida.cambiar_escena = _cambiar

	# --- el mapa del mundo
	var mundo := {}
	for r in REGIONES:
		mundo[_ruta(r)] = _leer(r)
	for r in mundo:
		for d in mundo[r]["destinos"]:
			_ok(mundo.has(d) and mundo[d]["destinos"].has(r), "%s ↔ %s" % [r.get_file().get_basename(), d.get_file().get_basename()])

	# --- desde el inicio de cada bando se llega a todas las regiones y a todas sus misiones
	var botin := {}
	var cfg := DatosCfg.archivo("res://datos/criaturas.cfg")
	for s in cfg.get_sections():
		for par in cfg.get_value(s, "botin", []):
			botin[String(par[0])] = botin.get(String(par[0]), []) + [s]
	for bando in ["colonos", "enjambre", "antiguos"]:
		var inicio := String(DatosCfg.valor("res://datos/bandos.cfg", bando, "region", ""))
		var vistos := {inicio: true}
		var cola := [inicio]
		while not cola.is_empty():
			var r: String = cola.pop_front()
			for d in mundo[r]["destinos"]:
				if not vistos.has(d):
					vistos[d] = true
					cola.append(d)
		_ok(vistos.size() == REGIONES.size(), "%s: desde su inicio se llega a las %d regiones" % [bando, vistos.size()])
		var tipos := {}
		for r in vistos:
			tipos.merge(mundo[r]["tipos"])
		var lista := DatosCfg.archivo("res://datos/misiones_%s.cfg" % bando)
		var faltan := []
		for m in lista.get_sections():
			var objetivo := String(lista.get_value(m, "target", ""))
			if String(lista.get_value(m, "type", "")) == "kill":
				if not tipos.has(objetivo):
					faltan.append("%s (%s)" % [m, objetivo])
			elif not botin.get(objetivo, []).any(func(c): return tipos.has(c)):
				faltan.append("%s (%s)" % [m, objetivo])
		_ok(faltan.is_empty(), "%s: sus %d misiones se pueden hacer %s" % [bando, lista.get_sections().size(), "" if faltan.is_empty() else str(faltan)])

	# --- los enemigos nuevos pelean
	_cambiar(_ruta("colmena"))
	await _esperar(20)
	var jugador: Jugador = escena.get_node("Jugador")
	jugador.elegir_clase("bruto")
	UIBuilder.cerrar_todo()
	for tipo in ["dron", "granadero", "heraldo"]:
		var c := Criatura.new()
		c.configurar(tipo, jugador.global_position)
		escena.add_child(c)
		c.global_position = jugador.global_position + Vector3(6, 0, 0)
		jugador.vida = jugador.vida_max
		var v0 := jugador.vida
		var t := 0.0
		while t < 8.0 and jugador.vida == v0:
			await get_tree().physics_frame
			t += 1.0 / 60.0
			jugador._inv_golpe = 0.0
			jugador.global_position = c.global_position + Vector3(4, 0, 0) if tipo != "dron" else jugador.global_position
		_ok(jugador.vida < v0, "el %s ataca (%.1f s)" % [c.nombre, t])
		c.recibir_golpe({"dano": 99999.0, "origen": jugador})
		await _esperar(5)

	# --- de la Colmena a la Colonia y de vuelta
	(escena.get_node("PortalColonia") as Portal).interactuar(jugador)
	await _esperar(25)
	_ok(escena.name == "Colonia", "el arco del norte de la Colmena lleva a la Colonia")
	var arco: Portal = escena.get_node("PortalColmena")
	var j2: Jugador = escena.get_node("Jugador")
	_ok(Vector2(j2.global_position.x, j2.global_position.z).distance_to(Vector2(arco.global_position.x, arco.global_position.z)) < 20.0, "llegas junto al arco de la Colmena")
	arco.interactuar(j2)
	await _esperar(25)
	_ok(escena.name == "Colmena", "y ese arco te regresa a la Colmena")

	Partida.borrar_guardado()
	print("RESULTADO: %s (%d fallos)" % ["TODO BIEN" if fallos == 0 else "HAY FALLOS", fallos])
	get_tree().quit(1 if fallos else 0)
