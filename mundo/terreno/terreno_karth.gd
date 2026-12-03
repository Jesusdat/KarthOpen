@tool
class_name TerrenoKarth
extends Node3D
## Terreno propio de Karth Open: una malla de alturas (1 m por casilla) cortada en bloques.
## Cada bloque es una malla con su colisión (HeightMapShape3D). Lo edita el editor de
## terreno (addons/editor_terreno): pinceles para subir, bajar, aplanar, suavizar, pintar
## capas y colocar props. Todo se guarda en un DatosRegion (.res).
##
## Si `archivo_region` no existe todavía, las alturas se generan con ruido desde
## datos/terreno.cfg (y al guardar desde el editor se crea el archivo).

signal reconstruido(zona: Rect2i)

const DATOS := "res://datos/terreno.cfg"
const SHADER := preload("res://mundo/terreno/terreno.gdshader")
const CAPAS := 4

## Archivo de la región (alturas, pintura y props). Vacío o inexistente = generar con ruido.
@export_file("*.res", "*.tres") var archivo_region := ""

## Vuelve a cargar (o generar) el terreno.
@export var recargar := false:
	set(v):
		if v and is_inside_tree():
			construir()

var datos: DatosRegion
var lado := 0                         # casillas por lado
var tamano_bloque := 64
var alturas := PackedFloat32Array()   # (lado + 1)² valores, fila por fila (z), en metros

var _material: ShaderMaterial
var _textura_pintura: ImageTexture
var _bloques := {}                    # Vector2i -> StaticBody3D
var _props_raiz: Node3D
var _props_nodos: Array[Node3D] = []  # alineado con datos.props
var _escenas := {}                    # ruta -> PackedScene


func _ready() -> void:
	add_to_group("terreno")
	construir()


## Carga la región (o la genera) y arma bloques, pintura y props.
func construir() -> void:
	DatosCfg.olvidar()
	var d: DatosRegion = null
	if archivo_region != "" and ResourceLoader.exists(archivo_region):
		d = ResourceLoader.load(archivo_region, "", ResourceLoader.CACHE_MODE_IGNORE) as DatosRegion
	if d == null:
		d = _generar()
	usar_datos(d)


## Usa unos datos de región ya cargados (también sirve para deshacer en el editor).
func usar_datos(d: DatosRegion) -> void:
	datos = d
	lado = d.lado
	tamano_bloque = d.tamano_bloque
	alturas = d.alturas
	if d.pintura == null or d.pintura.get_width() != lado + 1:
		d.pintura = Image.create_empty(lado + 1, lado + 1, false, Image.FORMAT_RGBA8)
	_preparar_material()
	_armar_bloques()
	_armar_props()


## Guarda la región en `ruta` (por defecto `archivo_region`).
func guardar(ruta := "") -> Error:
	if ruta == "":
		ruta = archivo_region
	if ruta == "":
		return ERR_FILE_BAD_PATH
	datos.alturas = alturas
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ruta.get_base_dir()))
	var err := ResourceSaver.save(datos, ruta, ResourceSaver.FLAG_COMPRESS)
	if err == OK and archivo_region == "":
		archivo_region = ruta
	return err


## Copia completa del estado (para deshacer).
func instantanea() -> DatosRegion:
	datos.alturas = alturas
	return datos.copia()


## Recorta de unos datos la zona (en casillas) para deshacer sin guardar todo el mapa.
static func extraer_zona(fuente: DatosRegion, alturas_fuente: PackedFloat32Array, zona: Rect2i) -> Dictionary:
	var n := fuente.lado + 1
	var sub := PackedFloat32Array()
	sub.resize(zona.size.x * zona.size.y)
	var k := 0
	for z in range(zona.position.y, zona.end.y):
		for x in range(zona.position.x, zona.end.x):
			sub[k] = alturas_fuente[z * n + x]
			k += 1
	return {"zona": zona, "alturas": sub, "pintura": fuente.pintura.get_region(zona), "props": fuente.props.duplicate(true)}


## Recorte de la zona actual (ver extraer_zona).
func zona_actual(zona: Rect2i) -> Dictionary:
	return extraer_zona(datos, alturas, zona)


## Vuelve a poner un recorte de zona (deshacer / rehacer).
func aplicar_zona(recorte: Dictionary) -> void:
	var zona: Rect2i = recorte["zona"]
	var sub: PackedFloat32Array = recorte["alturas"]
	var n := lado + 1
	var k := 0
	for z in range(zona.position.y, zona.end.y):
		for x in range(zona.position.x, zona.end.x):
			alturas[z * n + x] = sub[k]
			k += 1
	datos.pintura.blit_rect(recorte["pintura"], Rect2i(Vector2i.ZERO, zona.size), zona.position)
	_textura_pintura.update(datos.pintura)
	var props_antes: Array = recorte["props"]
	if props_antes != datos.props:
		datos.props.assign(props_antes.duplicate(true))
		_armar_props()
	reconstruir_zona(zona)


# ================================================================ consultas

## Altura del terreno en una posición del mundo (interpolada). Fuera del mapa: la orilla.
func altura_en(x: float, z: float) -> float:
	if lado == 0:
		return global_position.y
	var lx := clampf(x - global_position.x, 0.0, lado)
	var lz := clampf(z - global_position.z, 0.0, lado)
	var x0 := mini(int(lx), lado - 1)
	var z0 := mini(int(lz), lado - 1)
	var fx := lx - x0
	var fz := lz - z0
	var a := _h(x0, z0)
	var b := _h(x0 + 1, z0)
	var c := _h(x0, z0 + 1)
	var d := _h(x0 + 1, z0 + 1)
	return global_position.y + lerpf(lerpf(a, b, fx), lerpf(c, d, fx), fz)


func normal_en(x: float, z: float) -> Vector3:
	var hl := altura_en(x - 1.0, z)
	var hr := altura_en(x + 1.0, z)
	var hd := altura_en(x, z - 1.0)
	var hu := altura_en(x, z + 1.0)
	return Vector3(hl - hr, 2.0, hd - hu).normalized()


func centro() -> Vector3:
	var c := lado * 0.5
	return Vector3(global_position.x + c, altura_en(global_position.x + c, global_position.z + c), global_position.z + c)


func dentro(x: float, z: float) -> bool:
	var lx := x - global_position.x
	var lz := z - global_position.z
	return lx >= 0.0 and lz >= 0.0 and lx <= lado and lz <= lado


## Choca un rayo contra el terreno (sin física: sirve también en el editor).
## Devuelve el punto (Vector3) o null.
func rayo(desde: Vector3, dir: Vector3, max_dist := 3000.0) -> Variant:
	dir = dir.normalized()
	var paso := 0.5
	var t := 0.0
	var anterior := desde
	var arriba_antes := true
	while t < max_dist:
		var p := desde + dir * t
		if dentro(p.x, p.z):
			var arriba := p.y > altura_en(p.x, p.z)
			if not arriba and arriba_antes and t > 0.0:
				var a := anterior
				var b := p
				for i in 14:
					var m := (a + b) * 0.5
					if m.y > altura_en(m.x, m.z):
						a = m
					else:
						b = m
				return (a + b) * 0.5
			arriba_antes = arriba
		anterior = p
		t += paso
		paso = minf(paso * 1.03, 3.0)
	return null


# ================================================================ pinceles

## Esculpe: "subir", "bajar", "aplanar" (a opciones.altura), "suavizar" o "ruido".
## `centro_mundo` en coordenadas del mundo, `radio` en metros. `fuerza`: metros por toque
## (subir, bajar, ruido) o 0..1 (aplanar, suavizar). Devuelve la zona tocada (en casillas).
func esculpir(tipo: String, centro_mundo: Vector3, radio: float, fuerza: float, opciones := {}, reconstruir := true) -> Rect2i:
	var zona := _zona(centro_mundo, radio)
	if zona.size == Vector2i.ZERO:
		return zona
	var cx := centro_mundo.x - global_position.x
	var cz := centro_mundo.z - global_position.z
	var objetivo := float(opciones.get("altura", centro_mundo.y)) - global_position.y
	var dureza := float(opciones.get("dureza", 0.5))
	var original := alturas.duplicate() if tipo == "suavizar" else PackedFloat32Array()
	var ruido: FastNoiseLite
	if tipo == "ruido":
		ruido = FastNoiseLite.new()
		ruido.frequency = float(opciones.get("frecuencia", 0.08))
		ruido.seed = int(opciones.get("semilla", 7))
	var n := lado + 1
	for z in range(zona.position.y, zona.end.y):
		for x in range(zona.position.x, zona.end.x):
			var w := _caida(Vector2(x - cx, z - cz).length() / radio, dureza)
			if w <= 0.0:
				continue
			var i := z * n + x
			match tipo:
				"subir":
					alturas[i] += fuerza * w
				"bajar":
					alturas[i] -= fuerza * w
				"aplanar":
					alturas[i] = lerpf(alturas[i], objetivo, clampf(fuerza * w, 0.0, 1.0))
				"suavizar":
					var suma := 0.0
					for dz in range(-1, 2):
						for dx in range(-1, 2):
							suma += original[clampi(z + dz, 0, lado) * n + clampi(x + dx, 0, lado)]
					alturas[i] = lerpf(alturas[i], suma / 9.0, clampf(fuerza * w, 0.0, 1.0))
				"ruido":
					alturas[i] += ruido.get_noise_2d(x, z) * fuerza * w
	if reconstruir:
		reconstruir_zona(zona)
	return zona


## Pinta la capa (0..3) en un círculo; las otras capas bajan para que no pasen de 1.
## capa = -1 borra la pintura (vuelve al color automático por altura y pendiente).
func pintar(capa: int, centro_mundo: Vector3, radio: float, fuerza: float, dureza := 0.5) -> Rect2i:
	var zona := _zona(centro_mundo, radio)
	if zona.size == Vector2i.ZERO:
		return zona
	var cx := centro_mundo.x - global_position.x
	var cz := centro_mundo.z - global_position.z
	var img := datos.pintura
	for z in range(zona.position.y, zona.end.y):
		for x in range(zona.position.x, zona.end.x):
			var w := _caida(Vector2(x - cx, z - cz).length() / radio, dureza) * fuerza
			if w <= 0.0:
				continue
			var c := img.get_pixel(x, z)
			var pesos := [c.r, c.g, c.b, c.a]
			if capa < 0:
				for k in CAPAS:
					pesos[k] = maxf(pesos[k] - w, 0.0)
			else:
				pesos[capa] = minf(pesos[capa] + w, 1.0)
				var resto := 0.0
				for k in CAPAS:
					if k != capa:
						resto += pesos[k]
				var sobra: float = pesos[capa] + resto - 1.0
				if sobra > 0.0 and resto > 0.0:
					for k in CAPAS:
						if k != capa:
							pesos[k] = maxf(pesos[k] - sobra * pesos[k] / resto, 0.0)
			img.set_pixel(x, z, Color(pesos[0], pesos[1], pesos[2], pesos[3]))
	_textura_pintura.update(img)
	return zona


## Peso de una capa en un punto del mundo (0..1).
func peso_capa(capa: int, x: float, z: float) -> float:
	var px := clampi(roundi(x - global_position.x), 0, lado)
	var pz := clampi(roundi(z - global_position.z), 0, lado)
	var c := datos.pintura.get_pixel(px, pz)
	return [c.r, c.g, c.b, c.a][clampi(capa, 0, CAPAS - 1)]


func _zona(centro_mundo: Vector3, radio: float) -> Rect2i:
	var cx := centro_mundo.x - global_position.x
	var cz := centro_mundo.z - global_position.z
	var x0 := clampi(floori(cx - radio), 0, lado)
	var z0 := clampi(floori(cz - radio), 0, lado)
	var x1 := clampi(ceili(cx + radio) + 1, 0, lado + 1)
	var z1 := clampi(ceili(cz + radio) + 1, 0, lado + 1)
	return Rect2i(x0, z0, maxi(x1 - x0, 0), maxi(z1 - z0, 0))


## Peso del pincel según la distancia (0 = centro, 1 = borde). `dureza` 0 = suave, 1 = duro.
static func _caida(d: float, dureza: float) -> float:
	if d >= 1.0:
		return 0.0
	var inicio := clampf(dureza, 0.0, 0.95)
	if d <= inicio:
		return 1.0
	var t := (d - inicio) / (1.0 - inicio)
	return 1.0 - t * t * (3.0 - 2.0 * t)


# ================================================================ props

## Coloca un prop (ruta de un .glb de PropForge) en x, z del mundo.
func agregar_prop(ruta: String, x: float, z: float, giro := 0.0, escala := 1.9) -> void:
	var p := {"m": ruta, "x": x - global_position.x, "z": z - global_position.z, "r": giro, "e": escala}
	datos.props.append(p)
	_props_nodos.append(_instanciar_prop(p))


## Quita los props dentro del círculo. Devuelve cuántos quitó.
func quitar_props(centro_mundo: Vector3, radio: float) -> int:
	var cx := centro_mundo.x - global_position.x
	var cz := centro_mundo.z - global_position.z
	var quitados := 0
	for i in range(datos.props.size() - 1, -1, -1):
		var p: Dictionary = datos.props[i]
		if Vector2(float(p["x"]) - cx, float(p["z"]) - cz).length() <= radio:
			datos.props.remove_at(i)
			var nodo := _props_nodos[i]
			_props_nodos.remove_at(i)
			if is_instance_valid(nodo):
				nodo.queue_free()
			quitados += 1
	return quitados


## Cuántos props hay dentro de un círculo.
func props_en(centro_mundo: Vector3, radio: float) -> int:
	var cx := centro_mundo.x - global_position.x
	var cz := centro_mundo.z - global_position.z
	var n := 0
	for p in datos.props:
		if Vector2(float(p["x"]) - cx, float(p["z"]) - cz).length() <= radio:
			n += 1
	return n


## Reparte props al azar dentro de un círculo (o en todo el mapa).
## Opciones: bioma, modelos (lista de rutas), cantidad, pendiente_maxima, escala_base,
## escala_min, escala_max, semilla, centro (Vector3), radio, libre_centro, radio_libre, margen,
## evitar_capa (no pone props donde esa capa pintada pesa más de 0.25, p. ej. los caminos).
func rellenar_props(opciones: Dictionary) -> int:
	var modelos: PackedStringArray = opciones.get("modelos", modelos_bioma(String(opciones.get("bioma", "llanura"))))
	if modelos.is_empty():
		return 0
	var rng := RandomNumberGenerator.new()
	rng.seed = int(opciones.get("semilla", 1))
	var cantidad := int(opciones.get("cantidad", 100))
	var pendiente_max := float(opciones.get("pendiente_maxima", 0.55))
	var e_base := float(opciones.get("escala_base", 1.9))
	var e_min := float(opciones.get("escala_min", 0.85))
	var e_max := float(opciones.get("escala_max", 1.35))
	var margen := float(opciones.get("margen", 20.0))
	var c: Vector3 = opciones.get("centro", centro())
	var radio := float(opciones.get("radio", lado))
	var libre: Vector3 = opciones.get("libre_centro", Vector3.INF)
	var radio_libre := float(opciones.get("radio_libre", 0.0))
	var evitar := int(opciones.get("evitar_capa", -1))
	var puestos := 0
	var intentos := 0
	while puestos < cantidad and intentos < cantidad * 8:
		intentos += 1
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * radio
		var x := c.x + cos(a) * r
		var z := c.z + sin(a) * r
		var lx := x - global_position.x
		var lz := z - global_position.z
		if lx < margen or lz < margen or lx > lado - margen or lz > lado - margen:
			continue
		if libre != Vector3.INF and Vector2(x - libre.x, z - libre.z).length() < radio_libre:
			continue
		if 1.0 - normal_en(x, z).y > pendiente_max * 0.3:
			continue
		if evitar >= 0 and peso_capa(evitar, x, z) > 0.25:
			continue
		var ruta: String = modelos[rng.randi() % modelos.size()]
		agregar_prop(ruta, x, z, rng.randf() * TAU, e_base * rng.randf_range(e_min, e_max))
		puestos += 1
	return puestos


static func modelos_bioma(bioma: String) -> PackedStringArray:
	var lista := PackedStringArray()
	var carpeta := "res://modelos/terreno/%s/" % bioma
	for archivo in ResourceLoader.list_directory(carpeta):
		if archivo.begins_with("obj_") and archivo.ends_with(".glb"):
			lista.append(carpeta + archivo)
	return lista


static func biomas() -> PackedStringArray:
	var lista := PackedStringArray()
	for c in ResourceLoader.list_directory("res://modelos/terreno/"):
		if c.ends_with("/"):
			lista.append(c.trim_suffix("/"))
	return lista


func _armar_props() -> void:
	if _props_raiz and is_instance_valid(_props_raiz):
		remove_child(_props_raiz)
		_props_raiz.queue_free()
	_props_raiz = Node3D.new()
	_props_raiz.name = "Props"
	add_child(_props_raiz)
	_props_nodos.clear()
	for p in datos.props:
		_props_nodos.append(_instanciar_prop(p))


func _instanciar_prop(p: Dictionary) -> Node3D:
	var ruta := String(p.get("m", ""))
	if not _escenas.has(ruta):
		_escenas[ruta] = load(ruta) if ResourceLoader.exists(ruta) else null
	var escena: PackedScene = _escenas[ruta]
	var obj: Node3D = escena.instantiate() if escena else Node3D.new()
	_props_raiz.add_child(obj)
	var lx := float(p.get("x", 0.0))
	var lz := float(p.get("z", 0.0))
	obj.position = Vector3(lx, altura_en(global_position.x + lx, global_position.z + lz) - global_position.y - 0.05, lz)
	obj.rotation.y = float(p.get("r", 0.0))
	obj.scale = Vector3.ONE * float(p.get("e", 1.9))
	if escena and not ruta.get_file().begins_with("obj_deco_"):
		_poner_colision(obj)
	return obj


## Cilindro con el ancho del modelo (árboles, rocas, troncos tapan el paso).
static func _poner_colision(obj: Node3D) -> void:
	var caja := AABB()
	var primera := true
	for mi in obj.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var local := Transform3D.IDENTITY
		var nodo: Node = m
		while nodo != obj and nodo is Node3D:
			local = (nodo as Node3D).transform * local
			nodo = nodo.get_parent()
		var a := local * m.get_aabb()
		caja = a if primera else caja.merge(a)
		primera = false
	if primera:
		return
	var cuerpo := StaticBody3D.new()
	cuerpo.name = "Colision"
	var forma := CylinderShape3D.new()
	forma.radius = clampf(minf(caja.size.x, caja.size.z) * 0.35, 0.1, 3.0)
	forma.height = maxf(caja.size.y, 0.3)
	var col := CollisionShape3D.new()
	col.shape = forma
	col.position = Vector3(caja.get_center().x, forma.height * 0.5, caja.get_center().z)
	cuerpo.add_child(col)
	obj.add_child(cuerpo)


func _ajustar_props(zona: Rect2i) -> void:
	for i in datos.props.size():
		var p: Dictionary = datos.props[i]
		var lx := float(p["x"])
		var lz := float(p["z"])
		if lx >= zona.position.x - 1 and lz >= zona.position.y - 1 and lx <= zona.end.x + 1 and lz <= zona.end.y + 1:
			var nodo := _props_nodos[i]
			if is_instance_valid(nodo):
				nodo.position.y = altura_en(global_position.x + lx, global_position.z + lz) - global_position.y - 0.05


# ================================================================ generar

func _h(x: int, z: int) -> float:
	return alturas[z * (lado + 1) + x]


func _generar() -> DatosRegion:
	var g := DatosCfg.seccion(DATOS, "generador")
	var d := DatosRegion.new()
	d.tamano_bloque = int(g.get("tamano_bloque", 64))
	d.lado = int(g.get("bloques", 8)) * d.tamano_bloque
	var ruido := FastNoiseLite.new()
	ruido.seed = int(g.get("semilla", 1337))
	ruido.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	ruido.frequency = float(g.get("frecuencia", 0.0032))
	ruido.fractal_type = FastNoiseLite.FRACTAL_FBM
	ruido.fractal_octaves = int(g.get("octavas", 5))
	var n := d.lado + 1
	var img := ruido.get_image(n, n, false, false, false)
	var alto := float(g.get("altura_maxima", 55.0))
	var llano := float(g.get("llano_inicio", 40.0))
	var borde := float(g.get("borde", 24.0))
	var c := d.lado * 0.5
	d.alturas.resize(n * n)
	for z in n:
		for x in n:
			var h := pow(img.get_pixel(x, z).r, 1.6) * alto
			var t := smoothstep(llano, llano * 2.2, Vector2(x - c, z - c).length())
			h = lerpf(alto * 0.18, h, t)
			var orilla := minf(minf(x, z), minf(d.lado - x, d.lado - z))
			h += (1.0 - smoothstep(0.0, borde, orilla)) * alto * 0.6
			d.alturas[z * n + x] = h
	d.pintura = Image.create_empty(n, n, false, Image.FORMAT_RGBA8)
	return d


# ================================================================ bloques

func _preparar_material() -> void:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = SHADER
	_textura_pintura = ImageTexture.create_from_image(datos.pintura)
	_material.set_shader_parameter("pintura", _textura_pintura)
	_material.set_shader_parameter("origen", Vector2(global_position.x, global_position.z))
	_material.set_shader_parameter("lado_pintura", float(lado + 1))
	var colores: Array = DatosCfg.valor(DATOS, "capas", "colores", [])
	for k in mini(colores.size(), CAPAS):
		_material.set_shader_parameter("capa_%d" % k, Color(String(colores[k])))


## Nombres de las capas de pintura (datos/terreno.cfg [capas]).
static func nombres_capas() -> Array:
	return DatosCfg.valor(DATOS, "capas", "nombres", ["Capa 1", "Capa 2", "Capa 3", "Capa 4"])


func _armar_bloques() -> void:
	for hijo in get_children():
		if hijo.name.begins_with("Bloque_"):
			remove_child(hijo)
			hijo.queue_free()
	_bloques.clear()
	var bloques := lado / tamano_bloque
	for bz in bloques:
		for bx in bloques:
			_armar_bloque(bx, bz, true)


## Rehace las mallas (y, si se pide, la colisión) de los bloques que tocan la zona (casillas).
func reconstruir_zona(zona: Rect2i, colision := true) -> void:
	var bloques := lado / tamano_bloque
	var bx0 := clampi((zona.position.x - 1) / tamano_bloque, 0, bloques - 1)
	var bz0 := clampi((zona.position.y - 1) / tamano_bloque, 0, bloques - 1)
	var bx1 := clampi((zona.end.x + 1) / tamano_bloque, 0, bloques - 1)
	var bz1 := clampi((zona.end.y + 1) / tamano_bloque, 0, bloques - 1)
	for bz in range(bz0, bz1 + 1):
		for bx in range(bx0, bx1 + 1):
			_armar_bloque(bx, bz, colision)
	_ajustar_props(zona)
	reconstruido.emit(zona)


func _armar_bloque(bx: int, bz: int, colision: bool) -> void:
	var t := tamano_bloque
	var x0 := bx * t
	var z0 := bz * t
	var n := t + 1
	var vertices := PackedVector3Array()
	var normales := PackedVector3Array()
	var uvs := PackedVector2Array()
	vertices.resize(n * n)
	normales.resize(n * n)
	uvs.resize(n * n)
	for z in n:
		for x in n:
			var gx := x0 + x
			var gz := z0 + z
			var i := z * n + x
			vertices[i] = Vector3(x, _h(gx, gz), z)
			var hl := _h(maxi(gx - 1, 0), gz)
			var hr := _h(mini(gx + 1, lado), gz)
			var hd := _h(gx, maxi(gz - 1, 0))
			var hu := _h(gx, mini(gz + 1, lado))
			normales[i] = Vector3(hl - hr, 2.0, hd - hu).normalized()
			uvs[i] = Vector2(gx, gz)
	var indices := PackedInt32Array()
	indices.resize(t * t * 6)
	var k := 0
	for z in t:
		for x in t:
			var a := z * n + x
			var b := a + 1
			var c := a + n
			var d := c + 1
			indices[k] = a; indices[k + 1] = b; indices[k + 2] = c
			indices[k + 3] = b; indices[k + 4] = d; indices[k + 5] = c
			k += 6
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normales
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var malla := ArrayMesh.new()
	malla.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	malla.surface_set_material(0, _material)

	var clave := Vector2i(bx, bz)
	var bloque: StaticBody3D = _bloques.get(clave)
	if bloque == null or not is_instance_valid(bloque):
		bloque = StaticBody3D.new()
		bloque.name = "Bloque_%d_%d" % [bx, bz]
		bloque.position = Vector3(x0, 0, z0)
		add_child(bloque)
		var mi := MeshInstance3D.new()
		mi.name = "Malla"
		bloque.add_child(mi)
		var col := CollisionShape3D.new()
		col.name = "Colision"
		col.position = Vector3(t * 0.5, 0, t * 0.5)
		bloque.add_child(col)
		_bloques[clave] = bloque
		colision = true
	(bloque.get_node("Malla") as MeshInstance3D).mesh = malla
	if colision:
		# HeightMapShape3D va centrada en su nodo y usa 1 m entre muestras.
		var forma := HeightMapShape3D.new()
		forma.map_width = n
		forma.map_depth = n
		var datos_col := PackedFloat32Array()
		datos_col.resize(n * n)
		for z in n:
			for x in n:
				datos_col[z * n + x] = _h(x0 + x, z0 + z)
		forma.map_data = datos_col
		(bloque.get_node("Colision") as CollisionShape3D).shape = forma
