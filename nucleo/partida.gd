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


func cambiar_sincronia(delta: int) -> void:
	var antes := umbral()
	sincronia = clampi(sincronia + delta, 0, 100)
	var ahora := umbral()
	if ahora != antes:
		var texto := SincroniaKarth.susurro(ahora, ahora > antes)
		if texto != "":
			voz.emit(texto)
		UIBuilder.notificar("Sincronía: %s" % SincroniaKarth.nombre_umbral(ahora), {"color": SincroniaKarth.COLOR})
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


func guardar() -> Error:
	if jugador == null or not is_instance_valid(jugador) or jugador.ficha.clase == "":
		return ERR_UNCONFIGURED
	var p: Vector3 = jugador.global_position
	var d := {
		"version": VERSION, "bando": bando, "creditos": creditos, "ecos": ecos, "ecos_total": ecos_total,
		"sincronia": sincronia, "implantes": implantes.duplicate(), "misiones": misiones.a_diccionario(),
		"contratos": contratos.a_diccionario(), "voces": voces.duplicate(),
		"ficha": jugador.ficha.a_diccionario(),
		"jugador": {"pos": [p.x, p.y, p.z], "vida": jugador.vida, "energia": jugador.energia},
		"fecha": Time.get_datetime_string_from_system(),
	}
	var f := FileAccess.open(RUTA, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(JSON.stringify(d, "\t"))
	f.close()
	UIBuilder.notificar("Partida guardada")
	return OK


## Carga la partida guardada en el jugador actual. Devuelve false si no hay o está dañada.
func cargar() -> bool:
	if not hay_guardado() or jugador == null:
		return false
	var d = JSON.parse_string(FileAccess.get_file_as_string(RUTA))
	if not (d is Dictionary):
		return false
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
	if pos.size() == 3:
		jugador.colocar(Vector3(pos[0], pos[1], pos[2]))
	jugador.vida = clampf(float(j.get("vida", jugador.vida_max)), 1.0, jugador.vida_max)
	jugador.energia = clampf(float(j.get("energia", 0.0)), 0.0, jugador.energia_max)
	cambio.emit()
	return true


func borrar_guardado() -> void:
	if hay_guardado():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(RUTA))
