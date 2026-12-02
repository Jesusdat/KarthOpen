class_name MochilaUI
extends RefCounted
## La mochila de Karth (ui/mochila.json, el mismo diseño del UIBuilder) conectada a la
## Ficha del jugador de Karth Open: inventario, equipo, arrastrar para equipar, clic para
## usar o equipar y menú de clic derecho. Publica todo bajo "karth.*" como en Karth.

const RUTA := "res://ui/mochila.json"
const ORDENES := ["rareza", "tipo", "nombre"]
const COLUMNAS := 6

var jugador: Jugador
var orden := "rareza"


func _init(j: Jugador) -> void:
	jugador = j
	jugador.ficha.cambio.connect(sincronizar)


func abierta() -> bool:
	return UIBuilder.obtener(RUTA) != null


func alternar() -> void:
	var v := UIBuilder.obtener(RUTA)
	if v:
		UIBuilder.cerrar_menu()
		v.cerrar()
		return
	sincronizar()
	if UIBuilder.estado.leer("karth.ui.pestana_mochila") == null:
		UIBuilder.estado.fusionar("karth", {"ui": {"pestana_mochila": 0}})
	v = UIBuilder.abrir(RUTA)
	v.accion.connect(_al_accionar)


func sincronizar() -> void:
	UIBuilder.estado.fusionar("karth", _datos())


func _datos() -> Dictionary:
	var f := jugador.ficha
	var listas := {"todo": [], "equipo": [], "consumible": [], "material": []}
	for item in Objetos.ordenar(f.inventario.keys(), orden):
		var o := _objeto(item, f.cantidad(item), "inv")
		listas["todo"].append(o)
		listas[Objetos.categoria(item)].append(o)
	var usadas := f.casillas_usadas()
	var mochila := {
		"orden": orden,
		"casillas": "Casillas: %d / %d" % [usadas, f.capacidad],
		"lleno": usadas >= f.capacidad,
		"vacia": listas["todo"].is_empty(),
	}
	for k in listas:
		mochila[k] = listas[k]
		var n: int = listas[k].size()
		if k == "todo":
			n = maxi(n, f.capacidad)
		mochila["n_" + k] = maxi(ceili(n / float(COLUMNAS)), 1) * COLUMNAS
	var equipo := {}
	var nombres := {}
	for r in Objetos.RANURAS:
		var item: String = f.equipo.get(r, "")
		equipo[r] = _objeto(item, 1, "equipado", r) if item != "" else null
		nombres[r] = Objetos.nombre_ranura(r, f.faccion)
	var partes: Array[String] = []
	for st in [["hp", "vida"], ["damage", "daño"], ["energy", "energía"], ["speed", "% vel."]]:
		var v := int(f.del_equipo(st[0]))
		if v != 0:
			partes.append("%+d %s" % [v, st[1]])
	return {
		"mochila": mochila, "equipo": equipo, "nombres": nombres,
		"clase": f.nombre_clase() if f.clase != "" else "Sin clase",
		"cifras": "Vida %d\nEnergía %d\nDaño +%d" % [roundi(f.vida_max()), roundi(f.energia_max()), roundi(f.dano_extra())],
		"resumen": ("Equipo: " + " · ".join(partes)) if not partes.is_empty() else "Sin equipo puesto",
	}


func _objeto(item: String, n: int, modo: String, puesto_en := "") -> Dictionary:
	var d := Objetos.datos(item)
	var o := {
		"item": item, "nombre": item, "cantidad": n, "modo": modo,
		"rareza": Objetos.RAREZAS[Objetos.rareza(item)],
		"icono": Objetos.icono(item),
		"descripcion": Objetos.describir(item),
		"tipo": Objetos.nombre_ranura(Objetos.ranura(item), jugador.ficha.faccion) if d.has("slot") else Objetos.categoria(item).capitalize(),
		"categoria": Objetos.categoria(item),
		"a_mochila": modo == "equipado",
	}
	if d.has("slot"):
		o["slot"] = String(d["slot"])
	if puesto_en != "":
		o["puesto_en"] = puesto_en
	return o


func _al_accionar(nombre: String, d: Dictionary) -> void:
	var f := jugador.ficha
	match nombre:
		"objeto", "equipo":
			var o: Variant = d.get("objeto")
			if not (o is Dictionary):
				return
			if d.get("boton", "") == "der":
				_menu(o)
			elif o.modo == "equipado":
				f.desequipar(o.puesto_en)
			else:
				_usar(o)
		"equipar":
			if d.objeto.get("modo") == "inv":
				f.equipar(d.objeto.item)
		"quitar":
			if d.objeto.get("modo") == "equipado":
				f.desequipar(d.objeto.puesto_en)
		"orden":
			orden = ORDENES[(ORDENES.find(orden) + 1) % ORDENES.size()]
			sincronizar()


func _usar(o: Dictionary) -> void:
	var d := Objetos.datos(o.item)
	if d.has("slot"):
		jugador.ficha.equipar(o.item)
	elif d.has("use"):
		jugador.usar_objeto(o.item)


func _menu(o: Dictionary, confirmar := false) -> void:
	var f := jugador.ficha
	var item: String = o.item
	var ops: Array = [{"titulo": item, "color": Objetos.color(item)}]
	if o.modo == "equipado":
		ops.append({"texto": "Quitar", "accion": func() -> void: f.desequipar(o.puesto_en)})
		UIBuilder.menu(ops)
		return
	var n := f.cantidad(item)
	if confirmar:
		ops.append({"texto": "¿Desechar los %d? No se recuperan." % n})
		ops.append({"texto": "Sí, desechar", "accion": func() -> void: f.quitar(item, n)})
		ops.append({"texto": "Cancelar", "accion": Callable()})
		UIBuilder.menu(ops)
		return
	var d := Objetos.datos(item)
	if d.has("slot"):
		ops.append({"texto": "Equipar", "accion": func() -> void: f.equipar(item),
				"desactivada": not Objetos.puede_usar(item, f.faccion)})
	elif d.has("use"):
		ops.append({"texto": "Usar", "accion": func() -> void: jugador.usar_objeto(item)})
	ops.append({"texto": "Desechar 1", "accion": func() -> void: f.quitar(item, 1)})
	if n > 1:
		ops.append({"texto": "Desechar todos (%d)" % n, "accion": func() -> void: _menu(o, true), "cierra": false})
	UIBuilder.menu(ops)
