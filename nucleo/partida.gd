extends Node
## Autoload "Partida": lo que dura toda la partida además del personaje: bando, créditos,
## Ecos y Sincronía (el prototipo de Karth: los Ecos reemplazan a la XP y suben tu nivel
## de Eco; la Sincronía sube con cada implante de Custodia), implantes, misiones y el
## guardado en disco (user://).

signal cambio
signal voz(texto: String)          # Custodia (la IA de las ruinas) habla

const RUTA := "user://karth_open_partida.json"
const VERSION := 1

var jugador: Node                  # el Jugador de la región actual
var bando := "colonos"
var creditos := 0
var ecos := 0                      # para gastar en el Nodo de Custodia
var ecos_total := 0                # para el nivel de Eco (gastar no lo baja)
var sincronia := 0                 # 0..100
var implantes: Array[String] = []
var misiones := Misiones.new()
var contratos := Contratos.new()
var voces: Array[String] = []      # lo que ha dicho Custodia (para el diario)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	misiones.cambio.connect(func() -> void: cambio.emit())
	contratos.cambio.connect(func() -> void: cambio.emit())
	voz.connect(func(t: String) -> void:
		if t != "" and (voces.is_empty() or voces.back() != t):
			voces.append(t)
			if voces.size() > 40:
				voces.pop_front())


## Empieza una partida nueva de un bando (la clase la elige el jugador después).
func nueva(nuevo_bando: String) -> void:
	bando = nuevo_bando
	creditos = int(DatosCfg.valor("res://datos/progresion.cfg", "inicio_" + bando, "creditos", 20))
	ecos = 0
	ecos_total = 0
	sincronia = 0
	implantes.clear()
	voces.clear()
	misiones.cargar(bando)
	contratos.desde_diccionario({})
	_aplicar_ficha()
	cambio.emit()


func usar_jugador(j: Node) -> void:
	jugador = j
	_aplicar_ficha()


# ================================================================ Ecos, nivel y Sincronía

func nivel() -> int:
	return SincroniaKarth.nivel_eco(ecos_total)


func ganar_ecos(n: int) -> void:
	if n <= 0:
		return
	var antes := nivel()
	ecos += n
	ecos_total += n
	if nivel() > antes:
		_aplicar_ficha()
		UIBuilder.notificar("Nivel de Eco %d" % nivel(), {"color": SincroniaKarth.COLOR})
		if jugador:
			jugador.curar(jugador.vida_max)
	cambio.emit()


func ganar_creditos(n: int) -> void:
	creditos = maxi(creditos + n, 0)
	cambio.emit()


func umbral() -> int:
	return SincroniaKarth.umbral(sincronia)


## Cómo se llama y se siente la Sincronía en cada bando (SincroniaKarth.PERFILES):
## Colonos = Sincronía con Custodia, Progenie = Contaminación (la Reina), Antiguos = Vínculo.
func perfil() -> Dictionary:
	return SincroniaKarth.PERFILES.get(bando, SincroniaKarth.PERFILES["colonos"])


func nombre_sincronia() -> String:
	return String(perfil().get("nombre", "Sincronía"))


func nombre_umbral() -> String:
	return String(perfil().get("umbrales", SincroniaKarth.NOMBRES)[umbral()])


## Quién habla en la caja de voz ("CUSTODIA" o "LA REINA").
func nombre_voz() -> String:
	return "LA REINA" if String(perfil().get("voz", "custodia")) == "reina" else "CUSTODIA"


func dato_bando(clave: String, defecto: Variant = "") -> Variant:
	return DatosCfg.valor("res://datos/bandos.cfg", bando, clave, defecto)


func cambiar_sincronia(delta: int) -> void:
	var antes := umbral()
	sincronia = clampi(sincronia + delta, 0, 100)
	var ahora := umbral()
	if ahora != antes:
		var lista: Array = perfil().get("sube" if ahora > antes else "baja", [])
		var texto := String(lista[ahora]) if ahora < lista.size() else ""
		if texto != "":
			voz.emit(texto)
		UIBuilder.notificar("%s: %s" % [nombre_sincronia(), nombre_umbral()], {"color": perfil().get("color", SincroniaKarth.COLOR)})
	cambio.emit()


## Una criatura murió (la llama Criatura): Ecos, créditos y misión.
func registrar_baja(c: Node) -> void:
	var tipo := String(c.get("tipo"))
	var datos := DatosCfg.seccion("res://datos/criaturas.cfg", tipo)
	var base := String(datos.get("base", tipo))
	var xp := int(DatosCfg.valor("res://datos/monstruos.cfg", base, "xp", 10))
	ganar_ecos(int(ceil(xp * SincroniaKarth.ECOS_POR_XP)))
	ganar_creditos(int(datos.get("creditos", 0)))
	misiones.registrar_baja(tipo)
	contratos.registrar_baja(tipo)


# ================================================================ implantes (Nodo de Custodia)

func espacios() -> int:
	return SincroniaKarth.espacios(nivel())


## Implantes que ofrece un nodo ("nodo" en la colonia, "nodo_ruinas" en las ruinas).
func ofertas(nodo := "nodo") -> Array:
	var lista := []
	for id in SincroniaKarth.MEJORAS:
		if SincroniaKarth.nodo_de(id) == nodo and not implantes.has(id) and SincroniaKarth.nivel_pedido(id) <= nivel() + 1:
			lista.append(id)
	lista.sort_custom(func(a, b): return int(SincroniaKarth.MEJORAS[a]["ecos"]) < int(SincroniaKarth.MEJORAS[b]["ecos"]))
	return lista.slice(0, SincroniaKarth.ofertas_max(nivel()))


## Devuelve "" si se pudo, o por qué no.
func implantar(id: String) -> String:
	var m: Dictionary = SincroniaKarth.MEJORAS.get(id, {})
	if m.is_empty():
		return "No existe ese implante."
	if implantes.has(id):
		return "Ya lo llevas."
	if implantes.size() >= espacios():
		return "No te queda espacio (sube tu nivel de Eco)."
	if ecos < int(m["ecos"]):
		return "Te faltan Ecos."
	ecos -= int(m["ecos"])
	implantes.append(id)
	_aplicar_ficha()
	cambiar_sincronia(int(m.get("sinc", 5)))
	voz.emit(String(m.get("ia", "")))
	cambio.emit()
	return ""


func costo_purga() -> int:
	return 30 + 10 * nivel()


func purgar(id: String) -> String:
	if not implantes.has(id):
		return "No lo llevas."
	if creditos < costo_purga():
		return "Te faltan créditos."
	creditos -= costo_purga()
	implantes.erase(id)
	_aplicar_ficha()
	cambiar_sincronia(-int(int(SincroniaKarth.MEJORAS[id].get("sinc", 5)) / 2))
	cambio.emit()
	return ""


## ¿Algún implante dice que el Médico ya no te cura? ("sello_custodia", "ultima_memoria")
func medico_no_cura() -> bool:
	for id in implantes:
		if String(SincroniaKarth.MEJORAS[id].get("texto", "")).contains("el Médico ya no te cura"):
			return true
	return false


func _aplicar_ficha() -> void:
	if jugador == null or not is_instance_valid(jugador):
		return
	var f: Ficha = jugador.ficha
	f.implantes = implantes.duplicate()
	f.nivel = nivel()
	f.cambio.emit()


# ================================================================ misiones

## Entrega la misión actual: premios de Karth (créditos, XP → Ecos, objeto) y la voz de la IA.
func entregar_mision() -> Dictionary:
	var f: Ficha = jugador.ficha
	var m := misiones.entregar(f)
	if m.is_empty():
		return m
	ganar_creditos(int(m.get("reward_cr", 0)))
	ganar_ecos(int(ceil(int(m.get("reward_xp", 0)) * SincroniaKarth.ECOS_POR_XP)))
	if m.has("reward_item"):
		f.agregar(String(m["reward_item"]), 1)
	if m.has("ai"):
		voz.emit(String(m["ai"]))
	guardar()
	return m


## Cobra el contrato del tablón: créditos y Ecos (XP × 2, como las misiones).
func cobrar_contrato() -> Dictionary:
	var c := contratos.cobrar(jugador.ficha)
	if c.is_empty():
		return c
	ganar_creditos(int(c.get("reward_cr", 0)))
	ganar_ecos(int(ceil(int(c.get("reward_xp", 0)) * SincroniaKarth.ECOS_POR_XP)))
	guardar()
	return c


# ================================================================ guardado

func hay_guardado() -> bool:
	return FileAccess.file_exists(RUTA)


## Todo lo de la partida como diccionario (para guardar y para viajar entre regiones).
func instantanea() -> Dictionary:
	var p: Vector3 = jugador.global_position
	var escena := jugador.get_tree().current_scene.scene_file_path if jugador.get_tree().current_scene else ""
	if region_escena != "":
		escena = region_escena
	return {
		"version": VERSION, "bando": bando, "creditos": creditos, "ecos": ecos, "ecos_total": ecos_total,
		"sincronia": sincronia, "implantes": implantes.duplicate(), "misiones": misiones.a_diccionario(),
		"contratos": contratos.a_diccionario(), "voces": voces.duplicate(),
		"ficha": jugador.ficha.a_diccionario(), "escena": escena,
		"jugador": {"pos": [p.x, p.y, p.z], "vida": jugador.vida, "energia": jugador.energia},
		"fecha": Time.get_datetime_string_from_system(),
	}


func guardar() -> Error:
	if jugador == null or not is_instance_valid(jugador) or jugador.ficha.clase == "":
		return ERR_UNCONFIGURED
	var f := FileAccess.open(RUTA, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(JSON.stringify(instantanea(), "\t"))
	f.close()
	UIBuilder.notificar("Partida guardada")
	return OK


func leer_guardado() -> Dictionary:
	if not hay_guardado():
		return {}
	var d = JSON.parse_string(FileAccess.get_file_as_string(RUTA))
	return d if d is Dictionary else {}


## Carga la partida guardada. Si se guardó en otra región, viaja a ella primero.
## Devuelve false si no hay partida o está dañada.
func cargar() -> bool:
	var d := leer_guardado()
	if d.is_empty() or jugador == null:
		return false
	var escena := String(d.get("escena", ""))
	if escena != "" and escena != region_escena and ResourceLoader.exists(escena):
		_viaje = {"datos": d, "entrada": ""}
		cambiar_escena.call(escena)
		return true
	aplicar(d, true)
	return true


## Pone en el jugador actual una instantánea (de un guardado o de un viaje).
func aplicar(d: Dictionary, con_posicion: bool) -> void:
	bando = String(d.get("bando", "colonos"))
	creditos = int(d.get("creditos", 0))
	ecos = int(d.get("ecos", 0))
	ecos_total = int(d.get("ecos_total", 0))
	sincronia = int(d.get("sincronia", 0))
	implantes.assign(d.get("implantes", []))
	misiones.desde_diccionario(d.get("misiones", {}))
	contratos.desde_diccionario(d.get("contratos", {}))
	voces.assign(d.get("voces", []))
	var f: Ficha = jugador.ficha
	f.desde_diccionario(d.get("ficha", {}))
	jugador.habilidades.poner(f.habilidades())
	jugador.aplicar_apariencia(f.apariencia)
	_aplicar_ficha()
	var j: Dictionary = d.get("jugador", {})
	var pos: Array = j.get("pos", [])
	if con_posicion and pos.size() == 3:
		jugador.colocar(Vector3(pos[0], pos[1], pos[2]))
	jugador.vida = clampf(float(j.get("vida", jugador.vida_max)), 1.0, jugador.vida_max)
	jugador.energia = clampf(float(j.get("energia", 0.0)), 0.0, jugador.energia_max)
	cambio.emit()


# ================================================================ viajar entre regiones

## Cómo se cambia de escena (las pruebas lo reemplazan para no salir de su escena).
var cambiar_escena := func(ruta: String) -> void: get_tree().change_scene_to_file(ruta)
var region_escena := ""            # escena de la región actual (la pone la región al cargar)
var region_nombre := ""
var _viaje := {}
var _nueva_pendiente := ""         # bando de una partida nueva que empieza en otra región


## Partida nueva de un bando que empieza en otra región: cambia de escena y la Interfaz de
## allá pide la clase.
func nueva_en_region(nuevo_bando: String, escena: String) -> void:
	_nueva_pendiente = nuevo_bando
	cambiar_escena.call(escena)


func tomar_nueva_pendiente() -> String:
	var b := _nueva_pendiente
	_nueva_pendiente = ""
	return b


## Viaja a otra región: guarda todo en memoria, cambia de escena y aparece en `entrada`
## (un Marker3D del grupo "entradas" con ese nombre en la región nueva).
func viajar(escena: String, entrada: String) -> void:
	_viaje = {"datos": instantanea(), "entrada": entrada}
	cambiar_escena.call(escena)


func hay_viaje() -> bool:
	return not _viaje.is_empty()


## La región nueva llama esto al cargar: aplica la partida y coloca al jugador.
func terminar_viaje(j: Node) -> void:
	jugador = j
	var v := _viaje
	_viaje = {}
	var entrada := String(v.get("entrada", ""))
	aplicar(v.get("datos", {}), entrada == "")
	if entrada != "":
		for m in j.get_tree().get_nodes_in_group("entradas"):
			if m.name == entrada:
				var p: Vector3 = (m as Node3D).global_position
				var t := j.get_tree().get_first_node_in_group("terreno") as TerrenoKarth
				if t:
					p.y = t.altura_en(p.x, p.z) + 0.3
				j.colocar(p)
				break
	UIBuilder.notificar(region_nombre if region_nombre != "" else "Llegaste", {"color": Color(0.95, 0.8, 0.5)})


func borrar_guardado() -> void:
	if hay_guardado():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(RUTA))
