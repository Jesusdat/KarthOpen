class_name Objetos
## Consultas sobre datos/objetos.cfg (los mismos objetos de Karth).

const DATOS := "res://datos/objetos.cfg"
const RAREZAS := ["comun", "poco_comun", "raro", "epico", "legendario"]
const COLORES_RAREZA := [Color(0.78, 0.78, 0.8), Color(0.45, 0.85, 0.45), Color(0.4, 0.65, 1.0), Color(0.75, 0.45, 1.0), Color(1.0, 0.65, 0.2)]
const NOMBRE_ESPECIAL := {"colonos": "Módulo", "enjambre": "Injerto", "antiguos": "Sello"}
const RANURAS := ["arma", "casco", "armadura", "piernas", "botas", "amuleto", "especial"]
const CATEGORIAS := ["equipo", "consumible", "material"]


static func existe(item: String) -> bool:
	return DatosCfg.archivo(DATOS).has_section(item)


static func datos(item: String) -> Dictionary:
	return DatosCfg.seccion(DATOS, item)


static func categoria(item: String) -> String:
	var d := datos(item)
	if d.has("slot"):
		return "equipo"
	if d.has("use"):
		return "consumible"
	return "material"


static func rareza(item: String) -> int:
	return clampi(int(datos(item).get("rareza", 0)), 0, RAREZAS.size() - 1)


static func color(item: String) -> Color:
	return COLORES_RAREZA[rareza(item)]


static func icono(item: String) -> String:
	var i := String(datos(item).get("icono", ""))
	return "res://icons/%s.png" % i if i != "" else ""


static func ranura(item: String) -> String:
	return String(datos(item).get("slot", ""))


## ¿Lo puede equipar alguien de esta facción? (equipo sin "bando" lo usa cualquiera)
static func puede_usar(item: String, faccion: String) -> bool:
	var b := String(datos(item).get("bando", ""))
	return b == "" or b == faccion


static func nombre_ranura(slot: String, faccion: String) -> String:
	if slot == "especial":
		return String(NOMBRE_ESPECIAL.get(faccion, "Especial"))
	return slot.capitalize()


## Ordena nombres de objetos por "rareza" (de más a menos rara), "tipo" o "nombre".
static func ordenar(lista: Array, criterio: String) -> Array:
	var copia := lista.duplicate()
	match criterio:
		"rareza":
			copia.sort_custom(func(a, b): return rareza(a) > rareza(b) or (rareza(a) == rareza(b) and String(a) < String(b)))
		"tipo":
			copia.sort_custom(func(a, b):
				var ca := CATEGORIAS.find(categoria(a))
				var cb := CATEGORIAS.find(categoria(b))
				return ca < cb or (ca == cb and String(a) < String(b)))
		_:
			copia.sort()
	return copia


## Texto corto con lo que da un objeto (para tooltips y avisos).
static func describir(item: String) -> String:
	var d := datos(item)
	var partes: Array[String] = []
	for st in [["hp", "vida"], ["damage", "daño"], ["energy", "energía"], ["speed", "% velocidad"]]:
		if d.has(st[0]) and int(d[st[0]]) != 0:
			partes.append("%+d %s" % [int(d[st[0]]), st[1]])
	match String(d.get("use", "")):
		"heal": partes.append("Cura %d (o %d %%)" % [int(d.get("amount", 0)), int(d.get("pct", 0))])
		"energy": partes.append("Recupera %d de energía (o %d %%)" % [int(d.get("amount", 0)), int(d.get("pct", 0))])
	if d.has("bando"):
		partes.append("Solo %s" % String(d["bando"]))
	return " · ".join(partes)
