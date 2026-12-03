class_name RecetaApariencia
extends RefCounted
## Receta de apariencia de un personaje (kit de herramientas, reutilizable entre juegos).
##
## Una receta es un diccionario chico que dice cómo se ve un personaje. Viaja por red y se
## guarda junto con el personaje. No sabe nada del juego: lo que vale y lo que no sale de
## un CATÁLOGO que le pasa cada juego (en Karth: datos/apariencia.cfg, uno por bando).
##
##   receta = {
##     "v": 1,                                   # versión del formato
##     "cuerpo": "base",                         # malla base
##     "piezas": {"cabeza": "c02"},              # ranura -> opción
##     "formas": {"complexion": 0.4},            # shape keys (blend shapes), en el rango del catálogo
##     "colores": {"piel": 3},                   # canal -> índice en la lista del catálogo
##     "shader": {"micelio": 0.3},               # parámetros del material
##     "semilla": 18342,                         # variaciones chicas al azar (siempre las mismas)
##   }
##
##   catalogo = {
##     "cuerpos": ["base"],
##     "formas": {"complexion": {"min": 0.0, "max": 1.0, "def": 0.5, "azar": 0.05}},
##     "piezas": {"cabeza": {"hueso": "Head", "opciones": {"ninguna": "", "c02": "res://.../c02.glb"}}},
##     "colores": {"piel": [Color(...), Color(...)]},
##     "shader": {"micelio": {"min": 0.0, "max": 1.0, "def": 0.0}},
##   }
##
## validar() deja la receta dentro del catálogo (lo que falte toma su valor por defecto y lo
## que no exista se quita). resolver() le suma las variaciones de la semilla y cambia los
## índices de color por colores: eso es lo que aplica Apariencia.aplicar().

const VERSION := 1
const SEMILLA_MAX := 2147483647


## Receta con todo en su valor por defecto.
static func por_defecto(catalogo: Dictionary) -> Dictionary:
	return validar({}, catalogo)


## Copia de la receta que solo trae lo que el catálogo permite. Nunca falla: con una
## receta rota o vacía devuelve la de por defecto.
static func validar(receta: Variant, catalogo: Dictionary) -> Dictionary:
	var r: Dictionary = receta if receta is Dictionary else {}
	var out := {"v": VERSION}

	var cuerpos: Array = catalogo.get("cuerpos", [])
	var cuerpo := str(r.get("cuerpo", ""))
	out["cuerpo"] = cuerpo if cuerpo in cuerpos else (str(cuerpos[0]) if not cuerpos.is_empty() else "")

	out["piezas"] = {}
	var piezas_r: Dictionary = _dict(r.get("piezas"))
	var piezas_c: Dictionary = _dict(catalogo.get("piezas"))
	for ranura in piezas_c:
		var opciones: Dictionary = _dict(_dict(piezas_c[ranura]).get("opciones"))
		if opciones.is_empty():
			continue
		var elegida := str(piezas_r.get(ranura, ""))
		out["piezas"][str(ranura)] = elegida if opciones.has(elegida) else str(opciones.keys()[0])

	out["formas"] = _valores(_dict(r.get("formas")), _dict(catalogo.get("formas")))
	out["shader"] = _valores(_dict(r.get("shader")), _dict(catalogo.get("shader")))

	out["colores"] = {}
	var colores_r: Dictionary = _dict(r.get("colores"))
	var colores_c: Dictionary = _dict(catalogo.get("colores"))
	for canal in colores_c:
		var lista: Array = colores_c[canal] if colores_c[canal] is Array else []
		if lista.is_empty():
			continue
		var i := int(colores_r.get(canal, 0)) if _es_numero(colores_r.get(canal, 0)) else 0
		out["colores"][str(canal)] = clampi(i, 0, lista.size() - 1)

	var semilla = r.get("semilla", 0)
	out["semilla"] = clampi(int(semilla), 0, SEMILLA_MAX) if _es_numero(semilla) else 0
	return out


## Lo que se aplica al modelo: formas y shader con la variación de la semilla (dentro de
## su rango), piezas como rutas de escena y colores como Color.
##   {"cuerpo", "formas": {nombre: valor}, "shader": {nombre: valor},
##    "piezas": {ranura: {"opcion", "hueso", "ruta"}}, "colores": {canal: Color}}
static func resolver(receta: Dictionary, catalogo: Dictionary) -> Dictionary:
	var r := validar(receta, catalogo)
	var azar := RandomNumberGenerator.new()
	azar.seed = int(r["semilla"])
	var out := {"cuerpo": r["cuerpo"], "formas": {}, "shader": {}, "piezas": {}, "colores": {}}
	# Orden fijo (el del catálogo) para que la misma semilla dé lo mismo en todas las máquinas
	for seccion in ["formas", "shader"]:
		var defs: Dictionary = _dict(catalogo.get(seccion))
		for nombre in defs:
			var d: Dictionary = _dict(defs[nombre])
			var v := float(r[seccion].get(nombre, d.get("def", 0.0)))
			var a := float(d.get("azar", 0.0))
			if a > 0.0:
				v += azar.randf_range(-a, a)
			out[seccion][str(nombre)] = clampf(v, float(d.get("min", 0.0)), float(d.get("max", 1.0)))
	var piezas_c: Dictionary = _dict(catalogo.get("piezas"))
	for ranura in r["piezas"]:
		var def: Dictionary = _dict(piezas_c.get(ranura))
		out["piezas"][ranura] = {
			"opcion": str(r["piezas"][ranura]),
			"hueso": str(def.get("hueso", "")),
			"ruta": str(_dict(def.get("opciones")).get(r["piezas"][ranura], "")),
		}
	var colores_c: Dictionary = _dict(catalogo.get("colores"))
	for canal in r["colores"]:
		out["colores"][canal] = colores_c[canal][int(r["colores"][canal])]
	return out


## Semilla nueva al azar.
static func semilla_nueva() -> int:
	return randi() % SEMILLA_MAX


## Receta al azar dentro del catálogo (botón "otra" del creador): piezas y colores al azar,
## formas y shader entre su valor por defecto y un valor al azar de su rango (cuánto se
## aleja: "variedad", de 0 a 1), y semilla nueva. El cuerpo se queda como venga en "base".
static func aleatoria(catalogo: Dictionary, base: Dictionary = {}, variedad := 0.7, azar: RandomNumberGenerator = null) -> Dictionary:
	if azar == null:
		azar = RandomNumberGenerator.new()
		azar.randomize()
	var r := validar(base, catalogo)
	var piezas_c: Dictionary = _dict(catalogo.get("piezas"))
	for ranura in piezas_c:
		var opciones: Array = _dict(_dict(piezas_c[ranura]).get("opciones")).keys()
		if not opciones.is_empty():
			r["piezas"][str(ranura)] = str(opciones[azar.randi_range(0, opciones.size() - 1)])
	for seccion in ["formas", "shader"]:
		var defs: Dictionary = _dict(catalogo.get(seccion))
		for nombre in defs:
			var d: Dictionary = _dict(defs[nombre])
			var lo := float(d.get("min", 0.0))
			var hi := float(d.get("max", 1.0))
			var de := clampf(float(d.get("def", lo)), lo, hi)
			r[seccion][str(nombre)] = snappedf(lerpf(de, azar.randf_range(lo, hi), clampf(variedad, 0.0, 1.0)), 0.01)
	var colores_c: Dictionary = _dict(catalogo.get("colores"))
	for canal in colores_c:
		var lista: Array = colores_c[canal] if colores_c[canal] is Array else []
		if not lista.is_empty():
			r["colores"][str(canal)] = azar.randi_range(0, lista.size() - 1)
	r["semilla"] = azar.randi() % SEMILLA_MAX
	return validar(r, catalogo)


static func _valores(dados: Dictionary, defs: Dictionary) -> Dictionary:
	var out := {}
	for nombre in defs:
		var d: Dictionary = _dict(defs[nombre])
		var lo := float(d.get("min", 0.0))
		var hi := float(d.get("max", 1.0))
		var v = dados.get(nombre, d.get("def", lo))
		out[str(nombre)] = clampf(float(v), lo, hi) if _es_numero(v) else clampf(float(d.get("def", lo)), lo, hi)
	return out


static func _dict(v: Variant) -> Dictionary:
	return v if v is Dictionary else {}


static func _es_numero(v: Variant) -> bool:
	return typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT
