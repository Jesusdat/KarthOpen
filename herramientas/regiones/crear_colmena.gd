extends Node
## Crea la primera versión de "La Colmena" (región inicial de la Progenie) con los pinceles
## del editor de terreno y la guarda en mundo/regiones/colmena/terreno.res.
##   godot --headless res://herramientas/regiones/crear_colmena.tscn
##
## Zonas (512 × 512 m): la colmena en el centro (cráteres, nidos, capullos) · las granjas y el
## puesto de los colonos al este · la loma de los francotiradores al noreste · el fortín al sur.

const ARCHIVO := "res://mundo/regiones/colmena/terreno.res"
const PASTO := 0
const CENIZA := 1
const ROCA := 2
const CAMINO := 3

var t: TerrenoKarth
var rng := RandomNumberGenerator.new()


func _p(x: float, z: float) -> Vector3:
	return Vector3(x, t.altura_en(x, z), z)


func _ready() -> void:
	rng.seed = 4044
	t = TerrenoKarth.new()
	add_child(t)
	for i in 50:
		var q := _p(rng.randf_range(30, 480), rng.randf_range(30, 480))
		t.esculpir("subir" if rng.randf() < 0.5 else "bajar", q, rng.randf_range(20, 45), rng.randf_range(2, 5), {"dureza": 0.2}, false)
	t.esculpir("ruido", t.centro(), 260.0, 2.5, {"frecuencia": 0.04, "semilla": 4}, false)
	for i in 80:
		t.pintar(CENIZA, _p(rng.randf_range(20, 490), rng.randf_range(20, 490)), rng.randf_range(15, 40), 0.3, 0.2)

	# --- la colmena: hondonada con cráteres
	var c := t.centro()
	t.esculpir("aplanar", c, 50.0, 1.0, {"altura": c.y - 2.0, "dureza": 0.4}, false)
	for i in 14:
		var a := rng.randf() * TAU
		var r := rng.randf_range(15, 55)
		var q := _p(c.x + cos(a) * r, c.z + sin(a) * r)
		t.esculpir("bajar", q, rng.randf_range(4, 8), 2.0, {"dureza": 0.3}, false)
		t.esculpir("subir", q + Vector3(rng.randf_range(-3, 3), 0, rng.randf_range(-3, 3)), rng.randf_range(8, 11), 0.8, {"dureza": 0.1}, false)
	for i in 50:
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * 60.0
		t.pintar(ROCA, _p(c.x + cos(a) * r, c.z + sin(a) * r), rng.randf_range(6, 14), 0.5, 0.3)
	t.pintar(PASTO, c, 22.0, 0.6, 0.4)      # "pasto" aquí es la masa viva de la colmena

	# --- granjas y puesto colono al este
	var puesto := _p(400, 260)
	t.esculpir("aplanar", puesto, 36.0, 1.0, {"altura": puesto.y, "dureza": 0.5}, false)
	t.pintar(CAMINO, puesto, 26.0, 0.6, 0.4)
	for i in 6:
		t.pintar(PASTO, _p(rng.randf_range(350, 460), rng.randf_range(300, 380)), rng.randf_range(12, 20), 0.6, 0.6)

	# --- loma de francotiradores al noreste
	var loma := _p(380, 140)
	t.esculpir("subir", loma, 35.0, 10.0, {"dureza": 0.2}, false)
	loma = _p(380, 140)
	t.esculpir("aplanar", loma, 14.0, 1.0, {"altura": loma.y, "dureza": 0.6}, false)

	# --- fortín al sur
	var fortin := _p(256, 420)
	t.esculpir("aplanar", fortin, 32.0, 1.0, {"altura": fortin.y + 1.0, "dureza": 0.6}, false)
	t.pintar(ROCA, fortin, 30.0, 0.5, 0.5)
	t.pintar(CAMINO, fortin, 18.0, 0.7, 0.5)

	for camino in [[Vector2(256, 256), Vector2(330, 262), Vector2(400, 260)],
			[Vector2(400, 260), Vector2(390, 200), Vector2(380, 140)],
			[Vector2(256, 256), Vector2(262, 340), Vector2(256, 420)]]:
		for i in camino.size() - 1:
			var a: Vector2 = camino[i]
			var b: Vector2 = camino[i + 1]
			var pasos := int(a.distance_to(b) / 2.0)
			for k in pasos + 1:
				var q := a.lerp(b, float(k) / maxf(pasos, 1))
				q += Vector2(sin(q.y * 0.05) * 3.0, cos(q.x * 0.05) * 3.0)
				var punto := _p(q.x, q.y)
				t.esculpir("suavizar", punto, 5.0, 0.6, {"dureza": 0.3}, false)
				t.pintar(CAMINO, punto, 3.0, 0.6, 0.45)

	t.reconstruir_zona(Rect2i(0, 0, t.lado + 1, t.lado + 1))

	t.rellenar_props({"bioma": "progenie", "cantidad": 160, "semilla": 31, "centro": c, "radio": 75.0, "evitar_capa": CAMINO,
			"libre_centro": c, "radio_libre": 14.0, "pendiente_maxima": 1.5})
	t.rellenar_props({"bioma": "ceniza", "cantidad": 200, "semilla": 32, "evitar_capa": CAMINO, "libre_centro": c, "radio_libre": 80.0})
	t.rellenar_props({"bioma": "colonia", "cantidad": 60, "semilla": 33, "centro": puesto, "radio": 34.0, "margen": 5.0, "evitar_capa": CAMINO})
	t.rellenar_props({"bioma": "colonia", "cantidad": 45, "semilla": 34, "centro": fortin, "radio": 30.0, "margen": 5.0, "evitar_capa": CAMINO})

	var err := t.guardar(ARCHIVO)
	print("Región La Colmena: %d props · guardada en %s (error %d)" % [t.datos.props.size(), ARCHIVO, err])
	get_tree().quit(err)
