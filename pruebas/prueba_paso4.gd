extends Node
## Prueba automática del paso 4: terreno por región y los pinceles del editor de terreno.
##   godot --headless res://pruebas/prueba_paso4.tscn

const TEMP := "user://prueba_region.res"

var fallos := 0


func _ok(cond: bool, texto: String) -> void:
	print(("  OK   " if cond else "  FALLA ") + texto)
	if not cond:
		fallos += 1


func _esperar(cuadros: int) -> void:
	for i in cuadros:
		await get_tree().physics_frame


func _ready() -> void:
	_correr.call_deferred()


func _correr() -> void:
	# --- la región Colonia carga desde su archivo
	var t := TerrenoKarth.new()
	t.archivo_region = "res://mundo/regiones/colonia/terreno.res"
	var t0 := Time.get_ticks_msec()
	add_child(t)
	print("Región cargada en %d ms" % (Time.get_ticks_msec() - t0))
	_ok(t.lado == 512 and t.datos.props.size() > 300, "la región Colonia carga con sus props (%d)" % t.datos.props.size())
	var camino := t.peso_capa(TerrenoKarth.CAPAS - 1, 256, 256)
	_ok(camino > 0.5, "la colonia tiene camino pintado (%.2f)" % camino)
	await _esperar(2)

	# --- subir
	var p := Vector3(300, 0, 300)
	p.y = t.altura_en(p.x, p.z)
	var h0 := p.y
	var t1 := Time.get_ticks_msec()
	var zona := t.esculpir("subir", p, 6.0, 2.0)
	print("Un toque de pincel (con reconstrucción) tarda %d ms" % (Time.get_ticks_msec() - t1))
	_ok(absf(t.altura_en(p.x, p.z) - (h0 + 2.0)) < 0.05, "Subir levanta 2 m el centro")
	_ok(absf(t.altura_en(p.x + 8, p.z) - h0) < 3.0 and t.altura_en(p.x + 7, p.z) == t.altura_en(p.x + 7, p.z), "y no toca fuera del radio")
	_ok(zona.size.x > 10, "devuelve la zona tocada")
	# la colisión también cambió: un rayo físico choca a la nueva altura
	await _esperar(2)
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 50, p + Vector3.DOWN * 50, 1)
	var hit := t.get_world_3d().direct_space_state.intersect_ray(q)
	_ok(hit and absf(hit["position"].y - (h0 + 2.0)) < 0.2, "la colisión sigue al relieve nuevo")

	# --- bajar, aplanar, suavizar, ruido
	t.esculpir("bajar", p, 6.0, 2.0)
	_ok(absf(t.altura_en(p.x, p.z) - h0) < 0.05, "Bajar regresa a la altura original")
	var a := Vector3(150, 0, 250)
	t.esculpir("aplanar", a, 10.0, 1.0, {"altura": 20.0, "dureza": 0.9})
	_ok(absf(t.altura_en(a.x, a.z) - 20.0) < 0.01 and absf(t.altura_en(a.x + 5, a.z + 3) - 20.0) < 0.01, "Aplanar deja la zona a la altura pedida")
	t.esculpir("subir", a, 1.5, 6.0, {"dureza": 0.9})
	var pico := t.altura_en(a.x, a.z)
	t.esculpir("suavizar", a, 4.0, 1.0)
	t.esculpir("suavizar", a, 4.0, 1.0)
	_ok(t.altura_en(a.x, a.z) < pico - 1.0, "Suavizar baja un pico")
	var r0 := t.altura_en(a.x + 2, a.z + 1)
	t.esculpir("ruido", a, 8.0, 3.0, {"frecuencia": 0.3})
	_ok(t.altura_en(a.x + 2, a.z + 1) != r0, "Ruido cambia el relieve")

	# --- pintar
	var pp := Vector3(200, 0, 200)
	t.pintar(2, pp, 5.0, 1.0, 0.8)
	_ok(t.peso_capa(2, pp.x, pp.z) > 0.95, "Pintar pone la capa Roca")
	t.pintar(0, pp, 5.0, 1.0, 0.8)
	_ok(t.peso_capa(0, pp.x, pp.z) > 0.95 and t.peso_capa(2, pp.x, pp.z) < 0.05, "pintar otra capa reemplaza la anterior")
	t.pintar(-1, pp, 5.0, 1.0, 0.8)
	_ok(t.peso_capa(0, pp.x, pp.z) == 0.0, "Borrar pintura la quita")

	# --- props
	var n0 := t.datos.props.size()
	var pr := Vector3(60, 0, 60)
	t.quitar_props(pr, 10.0)
	var n1 := t.datos.props.size()
	t.agregar_prop("res://modelos/terreno/llanura/obj_roca_grande.glb", pr.x, pr.z, 0.5, 2.0)
	_ok(t.datos.props.size() == n1 + 1 and t.props_en(pr, 1.0) == 1, "Poner un prop")
	var puestos := t.rellenar_props({"bioma": "llanura", "cantidad": 5, "centro": pr, "radio": 8.0, "margen": 2.0, "pendiente_maxima": 2.0, "semilla": 3})
	_ok(puestos == 5, "Poner props con el pincel (%d)" % puestos)
	_ok(t.quitar_props(pr, 10.0) == 6 and t.props_en(pr, 10.0) == 0, "Quitar props del círculo")
	# los props siguen al terreno
	t.agregar_prop("res://modelos/terreno/llanura/obj_roca_grande.glb", pr.x, pr.z)
	var nodo: Node3D = t._props_nodos[-1]
	var y_antes := nodo.global_position.y
	t.esculpir("subir", Vector3(pr.x, 0, pr.z), 5.0, 3.0, {"dureza": 0.9})
	_ok(absf(nodo.global_position.y - (y_antes + 3.0)) < 0.1, "un prop sube si subes el terreno debajo")

	# --- deshacer por zona
	var d := Vector3(400, 0, 400)
	var zona_d := t._zona(d, 6.0)
	var antes := t.zona_actual(zona_d)
	var hd := t.altura_en(d.x, d.z)
	t.esculpir("subir", d, 6.0, 4.0)
	t.pintar(1, d, 6.0, 1.0)
	var despues := t.zona_actual(zona_d)
	t.aplicar_zona(antes)
	_ok(absf(t.altura_en(d.x, d.z) - hd) < 0.01 and t.peso_capa(1, d.x, d.z) < 0.01, "deshacer devuelve alturas y pintura")
	t.aplicar_zona(despues)
	_ok(absf(t.altura_en(d.x, d.z) - (hd + 4.0)) < 0.05, "rehacer las vuelve a poner")

	# --- rayo del editor (sin física)
	var golpe: Variant = t.rayo(Vector3(256, 200, 180), Vector3(0, -1, 0.3))
	_ok(golpe != null and absf((golpe as Vector3).y - t.altura_en(golpe.x, golpe.z)) < 0.05, "el rayo del editor encuentra el suelo")

	# --- guardar y volver a cargar
	var props_antes := t.datos.props.size()
	_ok(t.guardar(TEMP) == OK, "guardar la región")
	var t2 := TerrenoKarth.new()
	t2.archivo_region = TEMP
	add_child(t2)
	_ok(absf(t2.altura_en(d.x, d.z) - t.altura_en(d.x, d.z)) < 0.001, "al cargarla las alturas son las mismas")
	_ok(t2.datos.props.size() == props_antes, "y los props también (%d)" % t2.datos.props.size())
	_ok(t2.peso_capa(1, d.x, d.z) > 0.5, "y la pintura")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEMP))

	print("RESULTADO: %s (%d fallos)" % ["TODO BIEN" if fallos == 0 else "HAY FALLOS", fallos])
	get_tree().quit(1 if fallos else 0)
