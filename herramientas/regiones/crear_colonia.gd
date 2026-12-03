extends Node
## Crea la primera versión de la región "Colonia" con los mismos pinceles del editor
## de terreno, y la guarda en mundo/regiones/colonia/terreno.res. Después se retoca a mano
## en el editor. Correr (sin ventana):
##   godot --headless res://herramientas/regiones/crear_colonia.tscn
##
## Zonas (coordenadas del mapa, 512 × 512 m; el centro es la colonia):
##   colonia en el centro · Llanuras de ceniza al norte · Grietas al este ·
##   colinas de pasto al oeste · ruinas antiguas al noreste · caminos que las unen.

const ARCHIVO := "res://mundo/regiones/colonia/terreno.res"
const PASTO := 0
const CENIZA := 1
const ROCA := 2
const CAMINO := 3

var t: TerrenoKarth
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	rng.seed = 2026
	t = TerrenoKarth.new()
	add_child(t)       # sin archivo: genera el relieve base con ruido
	var c := t.centro()
	var p := func(x: float, z: float) -> Vector3: return Vector3(x, t.altura_en(x, z), z)

	# --- colinas de pasto al oeste
	for i in 9:
		var q: Vector3 = p.call(rng.randf_range(60, 170), rng.randf_range(140, 380))
		t.esculpir("subir", q, rng.randf_range(25, 45), rng.randf_range(4, 9), {"dureza": 0.1}, false)
	for i in 40:
		t.pintar(PASTO, p.call(rng.randf_range(40, 200), rng.randf_range(100, 420)), rng.randf_range(20, 40), 0.35, 0.2)

	# --- Llanuras de ceniza al norte: suaves y grises
	for i in 6:
		t.esculpir("suavizar", p.call(rng.randf_range(170, 340), rng.randf_range(60, 170)), 45, 0.6, {"dureza": 0.2}, false)
	for i in 60:
		t.pintar(CENIZA, p.call(rng.randf_range(150, 360), rng.randf_range(40, 190)), rng.randf_range(15, 35), 0.4, 0.2)

	# --- Grietas al este: zanjas profundas con roca
	for g in 5:
		var x := rng.randf_range(370, 450)
		var z := rng.randf_range(200, 360)
		var ang := rng.randf() * TAU
		for k in 26:
			ang += rng.randf_range(-0.35, 0.35)
			x += cos(ang) * 2.5
			z += sin(ang) * 2.5
			if x < 330 or x > 480 or z < 150 or z > 420:
				break
			t.esculpir("bajar", p.call(x, z), rng.randf_range(2.5, 4.0), 2.2, {"dureza": 0.3}, false)
			t.pintar(ROCA, p.call(x, z), 7.0, 0.6, 0.3)
	for i in 30:
		t.pintar(ROCA, p.call(rng.randf_range(340, 470), rng.randf_range(170, 400)), rng.randf_range(10, 25), 0.25, 0.2)

	# --- meseta de la colonia
	t.esculpir("aplanar", c, 42.0, 1.0, {"altura": c.y, "dureza": 0.55}, false)
	t.esculpir("suavizar", c, 50.0, 0.8, {"dureza": 0.2}, false)
	t.pintar(CENIZA, c, 40.0, 0.5, 0.4)
	t.pintar(CAMINO, c, 24.0, 0.8, 0.5)

	# --- caminos que salen de la colonia
	var caminos := [
		[Vector2(256, 256), Vector2(250, 200), Vector2(262, 150), Vector2(255, 110)],   # norte
		[Vector2(256, 256), Vector2(310, 262), Vector2(360, 280), Vector2(395, 275)],   # este
		[Vector2(256, 256), Vector2(210, 300), Vector2(160, 330), Vector2(120, 380)],   # suroeste
		[Vector2(262, 150), Vector2(320, 120), Vector2(380, 100)],                      # a las ruinas
	]
	for camino in caminos:
		_trazar_camino(camino)

	# --- ruinas al noreste: un claro con roca
	var ruinas: Vector3 = p.call(385, 95)
	t.esculpir("aplanar", ruinas, 22.0, 0.8, {"altura": ruinas.y, "dureza": 0.4}, false)
	t.pintar(ROCA, ruinas, 20.0, 0.5, 0.3)

	t.reconstruir_zona(Rect2i(0, 0, t.lado + 1, t.lado + 1))

	# --- props
	var libre := t.centro()
	t.rellenar_props({"bioma": "llanura", "cantidad": 260, "semilla": 11, "libre_centro": libre, "radio_libre": 50.0, "evitar_capa": CAMINO})
	t.rellenar_props({"bioma": "ceniza", "cantidad": 120, "semilla": 12, "centro": p.call(256, 115), "radio": 85.0, "evitar_capa": CAMINO})
	t.rellenar_props({"bioma": "grietas", "cantidad": 110, "semilla": 13, "centro": p.call(410, 285), "radio": 80.0, "evitar_capa": CAMINO, "pendiente_maxima": 1.2})
	t.rellenar_props({"bioma": "ruinas", "cantidad": 40, "semilla": 14, "centro": ruinas, "radio": 22.0, "margen": 5.0})
	t.rellenar_props({"bioma": "colonia", "cantidad": 45, "semilla": 15, "centro": libre, "radio": 38.0, "libre_centro": libre, "radio_libre": 12.0, "evitar_capa": CAMINO})

	var err := t.guardar(ARCHIVO)
	print("Región Colonia: %d props · guardada en %s (error %d)" % [t.datos.props.size(), ARCHIVO, err])
	get_tree().quit(err)


## Camino: aplana suave siguiendo el relieve y lo pinta.
func _trazar_camino(puntos: Array) -> void:
	for i in puntos.size() - 1:
		var a: Vector2 = puntos[i]
		var b: Vector2 = puntos[i + 1]
		var pasos := int(a.distance_to(b) / 2.0)
		for k in pasos + 1:
			var q := a.lerp(b, float(k) / maxf(pasos, 1))
			q += Vector2(sin(q.y * 0.05) * 3.0, cos(q.x * 0.05) * 3.0)   # que no sea recto
			var punto := Vector3(q.x, t.altura_en(q.x, q.y), q.y)
			t.esculpir("suavizar", punto, 5.0, 0.6, {"dureza": 0.3}, false)
			t.pintar(CAMINO, punto, 3.2, 0.7, 0.45)
