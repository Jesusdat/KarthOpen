extends Node
## Crea la primera versión de la región "Ruinas profundas" con los pinceles del editor de
## terreno y la guarda en mundo/regiones/ruinas/terreno.res. Después se retoca a mano.
##   godot --headless res://herramientas/regiones/crear_ruinas.tscn
##
## Zonas (mapa de 512 × 512 m): llegada desde la Colonia al sur · Cuevas de Nidal al oeste
## (cañones entre paredes altas) · plaza de las Ruinas profundas al noreste (columnas, cristales)
## · el santuario del Eco al norte.

const ARCHIVO := "res://mundo/regiones/ruinas/terreno.res"
const PASTO := 0
const CENIZA := 1
const ROCA := 2
const CAMINO := 3

var t: TerrenoKarth
var rng := RandomNumberGenerator.new()


func _p(x: float, z: float) -> Vector3:
	return Vector3(x, t.altura_en(x, z), z)


func _ready() -> void:
	rng.seed = 3033
	t = TerrenoKarth.new()
	add_child(t)

	# --- todo más hundido y quebrado que la Colonia
	for i in 70:
		var q := _p(rng.randf_range(30, 480), rng.randf_range(30, 480))
		t.esculpir("bajar" if rng.randf() < 0.6 else "subir", q, rng.randf_range(15, 40), rng.randf_range(2, 6), {"dureza": 0.2}, false)
	t.esculpir("ruido", t.centro(), 260.0, 4.0, {"frecuencia": 0.03, "semilla": 9}, false)
	for i in 120:
		t.pintar(ROCA, _p(rng.randf_range(20, 490), rng.randf_range(20, 490)), rng.randf_range(15, 40), 0.35, 0.2)
	for i in 60:
		t.pintar(CENIZA, _p(rng.randf_range(20, 490), rng.randf_range(20, 490)), rng.randf_range(10, 30), 0.3, 0.2)

	# --- llegada al sur: un claro
	var llegada := _p(256, 450)
	t.esculpir("aplanar", llegada, 26.0, 1.0, {"altura": llegada.y, "dureza": 0.5}, false)
	t.pintar(CAMINO, llegada, 12.0, 0.7, 0.5)

	# --- Cuevas de Nidal al oeste: cañones (paredes altas a los lados de pasillos)
	for k in 7:
		var z := 140.0 + k * 40.0
		for x in range(40, 200, 6):
			var pared := _p(x, z + 14 + sin(x * 0.07 + k) * 6)
			t.esculpir("subir", pared, 9.0, 3.5, {"dureza": 0.3}, false)
		for x in range(40, 200, 5):
			var piso := _p(x, z + sin(x * 0.05 + k) * 4)
			t.esculpir("bajar", piso, 6.0, 1.2, {"dureza": 0.3}, false)
			t.pintar(ROCA, piso, 8.0, 0.6, 0.3)

	# --- plaza de las Ruinas al noreste
	var plaza := _p(370, 150)
	t.esculpir("aplanar", plaza, 45.0, 1.0, {"altura": plaza.y, "dureza": 0.6}, false)
	t.pintar(ROCA, plaza, 40.0, 0.7, 0.4)
	t.pintar(CAMINO, plaza, 22.0, 0.6, 0.4)

	# --- santuario del Eco al norte (más alto, aplanado)
	var santuario := _p(256, 70)
	t.esculpir("subir", santuario, 40.0, 8.0, {"dureza": 0.3}, false)
	santuario = _p(256, 70)
	t.esculpir("aplanar", santuario, 28.0, 1.0, {"altura": santuario.y, "dureza": 0.6}, false)
	t.pintar(CENIZA, santuario, 26.0, 0.8, 0.5)

	# --- caminos
	for camino in [[Vector2(256, 450), Vector2(250, 360), Vector2(300, 260), Vector2(370, 150)],
			[Vector2(250, 360), Vector2(180, 300), Vector2(120, 280)],
			[Vector2(370, 150), Vector2(300, 100), Vector2(256, 70)]]:
		for i in camino.size() - 1:
			var a: Vector2 = camino[i]
			var b: Vector2 = camino[i + 1]
			var pasos := int(a.distance_to(b) / 2.0)
			for k in pasos + 1:
				var q := a.lerp(b, float(k) / maxf(pasos, 1))
				q += Vector2(sin(q.y * 0.06) * 3.0, cos(q.x * 0.06) * 3.0)
				var punto := _p(q.x, q.y)
				t.esculpir("suavizar", punto, 5.0, 0.6, {"dureza": 0.3}, false)
				t.pintar(CAMINO, punto, 3.0, 0.7, 0.45)

	t.reconstruir_zona(Rect2i(0, 0, t.lado + 1, t.lado + 1))

	# --- props
	t.rellenar_props({"bioma": "grietas", "cantidad": 220, "semilla": 21, "evitar_capa": CAMINO, "pendiente_maxima": 1.2,
			"libre_centro": llegada, "radio_libre": 18.0})
	t.rellenar_props({"bioma": "mina", "cantidad": 90, "semilla": 22, "centro": _p(120, 260), "radio": 90.0, "evitar_capa": CAMINO, "pendiente_maxima": 1.5})
	t.rellenar_props({"bioma": "ruinas", "cantidad": 90, "semilla": 23, "centro": plaza, "radio": 46.0, "margen": 5.0})
	t.rellenar_props({"bioma": "antiguos", "cantidad": 40, "semilla": 24, "centro": santuario, "radio": 30.0, "margen": 5.0,
			"libre_centro": santuario, "radio_libre": 10.0})

	var err := t.guardar(ARCHIVO)
	print("Región Ruinas profundas: %d props · guardada en %s (error %d)" % [t.datos.props.size(), ARCHIVO, err])
	get_tree().quit(err)
