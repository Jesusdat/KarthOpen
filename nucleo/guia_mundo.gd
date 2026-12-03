class_name GuiaMundo
extends RefCounted
## Indica hacia dónde ir para la misión o el contrato que llevas: la guarida más cercana de la
## criatura que buscas (o de las que sueltan el objeto), quien te la dio cuando ya terminaste, o el
## arco que lleva a la región donde está, si no está en esta. Devuelve un texto corto con la
## distancia y una flecha relativa a la cámara ("↗ 120 m").

const REGIONES := "res://mundo/regiones/"
const FLECHAS := ["↑", "↗", "→", "↘", "↓", "↙", "←", "↖"]

static var _mapa := {}            # ruta de región → {"tipos": {...}, "destinos": [...]}


## objetivo: {"tipo": "kill"/"collect", "target": ..., "listo": bool, "entregar": "intendente"/"tablon"}
static func indicacion(arbol: SceneTree, jugador: Node3D, camara_base: Basis, objetivo: Dictionary) -> String:
	if objetivo.is_empty() or jugador == null:
		return ""
	var region := Partida.region_escena
	if bool(objetivo.get("listo", false)):
		var quien := _npc_de_rol(arbol, String(objetivo.get("entregar", "intendente")))
		if quien:
			return "%s %s" % [String(quien.get("nombre")), _rumbo(jugador, quien.global_position, camara_base)]
		var rol := String(objetivo.get("entregar", "intendente"))
		return _hacia_region(arbol, jugador, camara_base, region, func(r: String) -> bool:
			return _region(r)["npcs"].has(rol + "@" + (Partida.bando if rol != "tablon" else "")))
	var tipos := _tipos_que_sirven(objetivo)
	var mejor: Node3D = null
	for g in arbol.get_nodes_in_group("guaridas_prueba"):
		if g is Guarida and tipos.has((g as Guarida).tipo):
			if mejor == null or jugador.global_position.distance_to(g.global_position) < jugador.global_position.distance_to(mejor.global_position):
				mejor = g
	if mejor:
		var nombre := String(DatosCfg.valor("res://datos/monstruos.cfg", (mejor as Guarida).tipo, "name", (mejor as Guarida).tipo))
		return "%s %s" % [nombre, _rumbo(jugador, mejor.global_position, camara_base)]
	return _hacia_region(arbol, jugador, camara_base, region, func(r: String) -> bool:
		for t in _region(r)["tipos"]:
			if tipos.has(t):
				return true
		return false)


## Qué criaturas sirven: la misma (kill) o las que sueltan el objeto (collect).
static func _tipos_que_sirven(objetivo: Dictionary) -> Dictionary:
	var target := String(objetivo.get("target", ""))
	if String(objetivo.get("tipo", "kill")) == "kill":
		return {target: true}
	var tipos := {}
	var cfg := DatosCfg.archivo("res://datos/criaturas.cfg")
	for s in cfg.get_sections():
		for par in cfg.get_value(s, "botin", []):
			if String(par[0]) == target:
				tipos[s] = true
	return tipos


static func _npc_de_rol(arbol: SceneTree, rol: String) -> Node3D:
	for n in arbol.get_nodes_in_group("npcs"):
		if String(n.get("rol")) != rol:
			continue
		var b := String((n.get("datos") as Dictionary).get("bando", "colonos"))
		if rol == "tablon" or b == Partida.bando:
			return n
	return null


## El arco de esta región que lleva (por el camino más corto) a una región que cumple "meta".
static func _hacia_region(arbol: SceneTree, jugador: Node3D, camara_base: Basis, desde: String, meta: Callable) -> String:
	if desde == "":
		return ""
	var previo := {desde: ""}
	var cola := [desde]
	var llegada := ""
	while not cola.is_empty():
		var r: String = cola.pop_front()
		if r != desde and meta.call(r):
			llegada = r
			break
		for d in _region(r)["destinos"]:
			if not previo.has(d) and ResourceLoader.exists(d):
				previo[d] = r
				cola.append(d)
	if llegada == "":
		return ""
	var paso := llegada
	while previo[paso] != desde:
		paso = previo[paso]
	for p in arbol.get_nodes_in_group("interactuables"):
		if p is Portal and (p as Portal).destino == paso:
			return "Arco: %s %s" % [(p as Portal).texto, _rumbo(jugador, p.global_position, camara_base)]
	return ""


## Lo que tiene una región (sin abrirla): tipos de sus guaridas y destinos de sus arcos.
static func _region(ruta: String) -> Dictionary:
	if _mapa.has(ruta):
		return _mapa[ruta]
	var info := {"tipos": {}, "destinos": [], "npcs": {}}
	var escena := load(ruta) as PackedScene
	if escena:
		var estado := escena.get_state()
		for i in estado.get_node_count():
			var props := {}
			for k in estado.get_node_property_count(i):
				props[estado.get_node_property_name(i, k)] = estado.get_node_property_value(i, k)
			var script = props.get("script")
			if script == null:
				continue
			if script.resource_path.ends_with("guarida.gd"):
				info["tipos"][String(props.get("tipo", "nidal"))] = true
			elif script.resource_path.ends_with("portal.gd"):
				info["destinos"].append(String(props.get("destino", "")))
			elif script.resource_path.ends_with("npc.gd"):
				var id := String(props.get("id", "intendente"))
				var rol := String(DatosCfg.valor("res://datos/npcs.cfg", id, "rol", ""))
				var bando := String(DatosCfg.valor("res://datos/npcs.cfg", id, "bando", "colonos"))
				info["npcs"][rol + "@" + ("" if rol == "tablon" else bando)] = true
	_mapa[ruta] = info
	return info


## "↗ 120 m": flecha según hacia dónde mira la cámara.
static func _rumbo(jugador: Node3D, punto: Vector3, camara_base: Basis) -> String:
	var d := punto - jugador.global_position
	d.y = 0
	var metros := d.length()
	if metros < 6.0:
		return "(aquí)"
	var frente := -camara_base.z
	frente.y = 0
	frente = frente.normalized() if frente.length() > 0.01 else Vector3.FORWARD
	var derecha := frente.cross(Vector3.UP)
	var angulo := atan2(d.dot(derecha), d.dot(frente))       # 0 = adelante, + = a la derecha
	var i := int(round(angulo / (TAU / 8.0))) % 8
	if i < 0:
		i += 8
	return "%s %d m" % [FLECHAS[i], int(round(metros / 5.0) * 5)]
