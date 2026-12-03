extends Node
## Crea la primera versión de "El Santuario Velado" (región inicial de los Antiguos) con los
## pinceles del editor de terreno y la guarda en mundo/regiones/santuario/terreno.res.
##   godot --headless res://herramientas/regiones/crear_santuario.tscn
##
## Zonas (512 × 512 m): el Santuario en el centro (plaza de los Antiguos) · el Claro susurrante al
## norte · el Jardín cristalino al este · la Geoda profunda al oeste (un cráter) · el Valle de brasas
## al suroeste · el campamento invasor al sureste · la fortaleza del Silencio al noreste (en lo alto)
## · el arco que baja a las Ruinas profundas al noroeste.

const ARCHIVO := "res://mundo/regiones/santuario/terreno.res"
const PASTO := 0
const CENIZA := 1
const ROCA := 2
const CAMINO := 3

const SANTUARIO := Vector2(256, 256)
const CLARO := Vector2(256, 110)
const JARDIN := Vector2(410, 230)
const GEODA := Vector2(105, 250)
const VALLE := Vector2(140, 410)
const CAMPAMENTO := Vector2(385, 405)
const FORTALEZA := Vector2(420, 90)
const ARCO := Vector2(90, 90)

var t: TerrenoKarth
var rng := RandomNumberGenerator.new()


func _p(x: float, z: float) -> Vector3:
	return Vector3(x, t.altura_en(x, z), z)


func _v(v: Vector2) -> Vector3:
	return _p(v.x, v.y)


func _ready() -> void:
	rng.seed = 7171
	t = TerrenoKarth.new()
	add_child(t)
	for i in 45:
		var q := _p(rng.randf_range(30, 480), rng.randf_range(30, 480))
		t.esculpir("subir" if rng.randf() < 0.55 else "bajar", q, rng.randf_range(20, 50), rng.randf_range(2, 6), {"dureza": 0.2}, false)
	t.esculpir("ruido", t.centro(), 260.0, 3.0, {"frecuencia": 0.035, "semilla": 17}, false)
	for i in 70:
		t.pintar(ROCA, _p(rng.randf_range(20, 490), rng.randf_range(20, 490)), rng.randf_range(12, 30), 0.3, 0.2)

	# --- el Santuario: plaza alta y lisa
	var s := _v(SANTUARIO)
	t.esculpir("aplanar", s, 34.0, 1.0, {"altura": s.y + 1.5, "dureza": 0.6}, false)
	t.pintar(CAMINO, s, 22.0, 0.8, 0.5)
	t.pintar(ROCA, s, 34.0, 0.3, 0.3)

	# --- el Claro: pasto
	var c := _v(CLARO)
	t.esculpir("suavizar", c, 50.0, 1.0, {"dureza": 0.2}, false)
	t.pintar(PASTO, c, 55.0, 0.8, 0.3)

	# --- el Jardín cristalino
	var j := _v(JARDIN)
	t.esculpir("aplanar", j, 40.0, 0.6, {"altura": j.y, "dureza": 0.3}, false)
	t.pintar(PASTO, j, 40.0, 0.5, 0.3)

	# --- la Geoda: un cráter hondo
	var g := _v(GEODA)
	t.esculpir("bajar", g, 45.0, 12.0, {"dureza": 0.4}, false)
	g = _v(GEODA)
	t.esculpir("aplanar", g, 22.0, 1.0, {"altura": g.y, "dureza": 0.6}, false)
	t.pintar(ROCA, g, 45.0, 0.8, 0.4)

	# --- el Valle de brasas: hondonada de ceniza
	var v := _v(VALLE)
	t.esculpir("bajar", v, 55.0, 5.0, {"dureza": 0.2}, false)
	t.pintar(CENIZA, v, 55.0, 0.8, 0.3)

	# --- el campamento invasor
	var k := _v(CAMPAMENTO)
	t.esculpir("aplanar", k, 34.0, 1.0, {"altura": k.y, "dureza": 0.5}, false)
	t.pintar(CAMINO, k, 24.0, 0.6, 0.4)
	t.pintar(CENIZA, k, 34.0, 0.4, 0.4)

	# --- la fortaleza del Silencio: en lo alto
	var f := _v(FORTALEZA)
	t.esculpir("subir", f, 45.0, 14.0, {"dureza": 0.2}, false)
	f = _v(FORTALEZA)
	t.esculpir("aplanar", f, 26.0, 1.0, {"altura": f.y, "dureza": 0.7}, false)
	t.pintar(ROCA, f, 30.0, 0.8, 0.5)

	# --- el arco a las Ruinas
	var a := _v(ARCO)
	t.esculpir("aplanar", a, 16.0, 1.0, {"altura": a.y, "dureza": 0.6}, false)
	t.pintar(CAMINO, a, 10.0, 0.7, 0.5)

	# caminos desde el Santuario a cada zona
	for destino in [CLARO, JARDIN, GEODA, VALLE, CAMPAMENTO, FORTALEZA, ARCO]:
		var pasos := int(SANTUARIO.distance_to(destino) / 2.0)
		for i in pasos + 1:
			var q := SANTUARIO.lerp(destino, float(i) / maxf(pasos, 1))
			q += Vector2(sin(q.y * 0.04) * 4.0, cos(q.x * 0.04) * 4.0)
			var punto := _p(q.x, q.y)
			t.esculpir("suavizar", punto, 6.0, 0.7, {"dureza": 0.3}, false)
			t.pintar(CAMINO, punto, 3.2, 0.6, 0.45)

	t.reconstruir_zona(Rect2i(0, 0, t.lado + 1, t.lado + 1))

	t.rellenar_props({"bioma": "antiguos", "cantidad": 70, "semilla": 41, "centro": s, "radio": 34.0, "margen": 5.0,
			"evitar_capa": CAMINO, "libre_centro": s, "radio_libre": 10.0})
	t.rellenar_props({"bioma": "llanura", "cantidad": 120, "semilla": 42, "centro": c, "radio": 60.0, "evitar_capa": CAMINO})
	t.rellenar_props({"bioma": "antiguos", "cantidad": 60, "semilla": 43, "centro": j, "radio": 45.0, "evitar_capa": CAMINO})
	t.rellenar_props({"bioma": "mina", "cantidad": 70, "semilla": 44, "centro": g, "radio": 48.0, "evitar_capa": CAMINO, "pendiente_maxima": 1.6})
	t.rellenar_props({"bioma": "grietas", "cantidad": 90, "semilla": 45, "centro": v, "radio": 58.0, "evitar_capa": CAMINO})
	t.rellenar_props({"bioma": "colonia", "cantidad": 55, "semilla": 46, "centro": k, "radio": 32.0, "margen": 5.0, "evitar_capa": CAMINO})
	t.rellenar_props({"bioma": "ruinas", "cantidad": 50, "semilla": 47, "centro": f, "radio": 28.0, "margen": 5.0, "evitar_capa": CAMINO})
	t.rellenar_props({"bioma": "cumbre", "cantidad": 160, "semilla": 48, "evitar_capa": CAMINO, "libre_centro": s, "radio_libre": 60.0})

	var err := t.guardar(ARCHIVO)
	print("Región El Santuario Velado: %d props · guardada en %s (error %d)" % [t.datos.props.size(), ARCHIVO, err])
	get_tree().quit(err)
