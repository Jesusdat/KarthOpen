class_name Ficha
extends RefCounted
## Hoja del personaje: clase, inventario y equipo, y las cifras que salen de ellos
## (vida y energía máximas, daño extra, velocidad). Usa los datos de Karth:
## clases.cfg, objetos.cfg y la conversión de datos/progresion.cfg.

signal cambio                         # inventario, equipo o clase cambiaron
signal aviso(texto: String, color: Color)

const CLASES := "res://datos/clases.cfg"
const PROGRESION := "res://datos/progresion.cfg"

var clase := ""
var faccion := "colonos"
var nivel := 1
var inventario := {}                  # objeto -> cantidad
var equipo := {}                      # ranura -> objeto ("" = vacía)
var capacidad := 30
var implantes: Array = []
var apariencia := {}                  # receta del creador de personajes (kit/apariencia)             # implantes de Custodia (ids de SincroniaKarth.MEJORAS)


func _init() -> void:
	for r in Objetos.RANURAS:
		equipo[r] = ""
	nivel = int(DatosCfg.valor(PROGRESION, "jugador", "nivel", 1))
	capacidad = int(DatosCfg.valor(PROGRESION, "jugador", "capacidad", 30))


## Elige clase y da lo inicial de su facción (progresion.cfg [inicio_<faccion>]).
func empezar(id_clase: String) -> void:
	clase = id_clase
	faccion = String(datos_clase().get("faction", "colonos"))
	inventario.clear()
	for r in Objetos.RANURAS:
		equipo[r] = ""
	var ini := DatosCfg.seccion(PROGRESION, "inicio_" + faccion)
	for par in ini.get("objetos", []):
		agregar(String(par[0]), int(par[1]), false)
	for item in ini.get("equipo", []):
		if Objetos.existe(String(item)):
			equipo[Objetos.ranura(String(item))] = String(item)
	cambio.emit()


func datos_clase() -> Dictionary:
	return DatosCfg.seccion(CLASES, clase)


func nombre_clase() -> String:
	return String(datos_clase().get("name", clase.capitalize()))


## Habilidades de la clase (teclas 1 a 4).
func habilidades() -> Array:
	return datos_clase().get("abilities", [])


# ================================================================ cifras

## Suma de un atributo en todo el equipo puesto ("hp", "damage", "energy", "speed"...)
## más los implantes de Custodia (en ellos "regen" es vida por segundo).
func del_equipo(atributo: String) -> float:
	var total := 0.0
	for r in equipo:
		if equipo[r] != "":
			total += float(Objetos.datos(equipo[r]).get(atributo, 0))
	return total + de_implantes(atributo)


func de_implantes(atributo: String) -> float:
	var total := 0.0
	for id in implantes:
		var m: Dictionary = SincroniaKarth.MEJORAS.get(id, {})
		total += float(m.get("stats", {}).get(atributo, 0))
	return total


func vida_max() -> float:
	var p := DatosCfg.seccion(PROGRESION, "jugador")
	var c := datos_clase()
	return float(p.get("vida_base", 100.0)) + float(c.get("hp", 0)) + float(c.get("hp_lvl", 20)) * (nivel - 1) + del_equipo("hp")


func energia_max() -> float:
	var p := DatosCfg.seccion(PROGRESION, "jugador")
	return float(p.get("energia_base", 50.0)) + float(p.get("energia_por_nivel", 5.0)) * nivel \
			+ float(datos_clase().get("energy", 0)) + del_equipo("energy")


func regen_energia() -> float:
	return float(DatosCfg.valor(PROGRESION, "jugador", "regen_energia", 3.0)) + float(datos_clase().get("regen", 0))


func regen_vida() -> float:
	return float(DatosCfg.valor(PROGRESION, "jugador", "regen_vida", 0.0)) + float(datos_clase().get("regen_vida", 0)) + de_implantes("regen")


## Daño que se suma a cada golpe cuerpo a cuerpo (clase + equipo, convertido).
func dano_extra() -> float:
	var por_punto := float(DatosCfg.valor(PROGRESION, "conversion", "dano_por_punto", 1.5))
	return (float(datos_clase().get("damage", 0)) + del_equipo("damage")) * por_punto


## Daño base de las habilidades (se multiplica por el "mult" de cada una).
func dano_habilidad() -> float:
	return float(DatosCfg.valor(PROGRESION, "conversion", "dano_habilidad", 10.0)) + dano_extra()


## Curación de Karth: (base + por_nivel × nivel); las habilidades la multiplican.
func curacion() -> float:
	var cv := DatosCfg.seccion(PROGRESION, "conversion")
	return float(cv.get("curacion_base", 30.0)) + float(cv.get("curacion_por_nivel", 3.0)) * nivel


## Multiplicador de velocidad: la clase (speed < 1 = más ligera, como en Karth) y el equipo (+%).
func mult_velocidad() -> float:
	var s := float(datos_clase().get("speed", 1.0))
	var clase_mult := 1.0 / clampf(s, 0.4, 2.0)
	# suavizado: en Karth 0.65 era muchísimo más rápido; aquí lo acercamos a 1
	clase_mult = lerpf(1.0, clase_mult, 0.5)
	var por_punto := float(DatosCfg.valor(PROGRESION, "conversion", "velocidad_por_punto", 0.01))
	return clase_mult * (1.0 + del_equipo("speed") * por_punto)


## Alcance del arma de la clase en metros (las habilidades con alcance 0 lo usan).
func alcance_clase() -> float:
	return float(datos_clase().get("range", 5)) * metros_por_casilla()


static func metros_por_casilla() -> float:
	return float(DatosCfg.valor(PROGRESION, "conversion", "metros_por_casilla", 1.9))


# ================================================================ inventario

## Casillas usadas: cada objeto distinto ocupa una (el equipo puesto no cuenta).
func casillas_usadas() -> int:
	return inventario.size()


func cantidad(item: String) -> int:
	return int(inventario.get(item, 0))


## Agrega objetos; si no cabe un objeto nuevo, devuelve false.
func agregar(item: String, n := 1, avisar := true) -> bool:
	if not Objetos.existe(item) or n <= 0:
		return false
	if not inventario.has(item) and casillas_usadas() >= capacidad:
		if avisar:
			aviso.emit("La mochila está llena", Color(1, 0.45, 0.4))
		return false
	inventario[item] = cantidad(item) + n
	if avisar:
		aviso.emit("+%d %s" % [n, item], Objetos.color(item))
	cambio.emit()
	return true


func quitar(item: String, n := 1) -> bool:
	if cantidad(item) < n:
		return false
	inventario[item] = cantidad(item) - n
	if inventario[item] <= 0:
		inventario.erase(item)
	cambio.emit()
	return true


## Pone un objeto de la mochila en su ranura; lo que estaba ahí vuelve a la mochila.
func equipar(item: String) -> bool:
	var r := Objetos.ranura(item)
	if r == "" or cantidad(item) <= 0:
		return false
	if not Objetos.puede_usar(item, faccion):
		aviso.emit("%s no es de tu bando" % item, Color(1, 0.55, 0.55))
		return false
	quitar(item, 1)
	var anterior: String = equipo.get(r, "")
	equipo[r] = item
	if anterior != "":
		inventario[anterior] = cantidad(anterior) + 1
	cambio.emit()
	return true


func desequipar(r: String) -> bool:
	var item: String = equipo.get(r, "")
	if item == "":
		return false
	if not inventario.has(item) and casillas_usadas() >= capacidad:
		aviso.emit("La mochila está llena", Color(1, 0.45, 0.4))
		return false
	equipo[r] = ""
	inventario[item] = cantidad(item) + 1
	cambio.emit()
	return true


## Para guardar la partida más adelante.
func a_diccionario() -> Dictionary:
	return {"clase": clase, "nivel": nivel, "inventario": inventario.duplicate(), "equipo": equipo.duplicate(),
			"apariencia": apariencia.duplicate(true)}


func desde_diccionario(d: Dictionary) -> void:
	clase = String(d.get("clase", clase))
	faccion = String(datos_clase().get("faction", "colonos"))
	nivel = int(d.get("nivel", 1))
	inventario.clear()
	var inv: Dictionary = d.get("inventario", {})
	for item in inv:
		inventario[String(item)] = int(inv[item])
	for r in Objetos.RANURAS:
		equipo[r] = String(d.get("equipo", {}).get(r, ""))
	apariencia = d.get("apariencia", {})
	cambio.emit()
