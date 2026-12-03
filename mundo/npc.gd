class_name NPC
extends Node3D
## Personaje con el que se habla (E). Sus datos salen de datos/npcs.cfg [id]: nombre, rol,
## modelo ("colono" o "nodo") y saludos. Al hablar, la Interfaz abre el diálogo de su rol.

const DATOS := "res://datos/npcs.cfg"
const COLONO := preload("res://modelos/colono.glb")

@export var id := "intendente"

var datos: Dictionary
var nombre := ""
var rol := ""
var _modelo: Node3D
var _t := 0.0


func _ready() -> void:
	add_to_group("interactuables")
	add_to_group("npcs")
	datos = DatosCfg.seccion(DATOS, id)
	nombre = String(datos.get("nombre", id.capitalize()))
	rol = String(datos.get("rol", id))
	var tipo_modelo := String(datos.get("modelo", "humano"))
	if tipo_modelo == "nodo":
		_modelo = _crear_nodo()
	elif tipo_modelo == "tablon":
		_modelo = _crear_tablon()
	elif tipo_modelo == "humano":
		# Un humano de MPFB2 con una apariencia al azar fija para este NPC (siempre la misma)
		var bando_npc := String(datos.get("bando", "colonos"))
		var cat := CuerpoHumano.catalogo(bando_npc)
		var azar := RandomNumberGenerator.new()
		azar.seed = hash(id)
		var receta := RecetaApariencia.aleatoria(cat, datos.get("apariencia", {}), 0.5, azar)
		for seccion in ["formas", "colores"]:
			for k in datos.get("apariencia", {}).get(seccion, {}):
				receta[seccion][k] = datos["apariencia"][seccion][k]
		_modelo = CuerpoHumano.crear(receta, bando_npc)
		_modelo.rotation.y = PI
		_modelo.ready.connect(func() -> void:
			var ap := (_modelo as CuerpoHumano).animacion()
			if ap and ap.has_animation("quieto"):
				ap.play("quieto"), CONNECT_ONE_SHOT)
	else:
		_modelo = COLONO.instantiate()
		_modelo.rotation.y = PI
		var anim := _modelo.find_children("*", "AnimationPlayer", true, false)
		if not anim.is_empty() and (anim[0] as AnimationPlayer).has_animation("quieto"):
			(anim[0] as AnimationPlayer).get_animation("quieto").loop_mode = Animation.LOOP_LINEAR
			(anim[0] as AnimationPlayer).play("quieto")
	var giro := Node3D.new()
	giro.name = "Giro"
	add_child(giro)
	giro.add_child(_modelo)
	var cuerpo := StaticBody3D.new()
	var forma := CylinderShape3D.new()
	forma.radius = 0.4
	forma.height = 1.8
	var col := CollisionShape3D.new()
	col.shape = forma
	col.position.y = 0.9
	cuerpo.add_child(col)
	add_child(cuerpo)
	var etiqueta := Label3D.new()
	etiqueta.text = nombre
	etiqueta.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	etiqueta.fixed_size = true
	etiqueta.pixel_size = 0.0007
	etiqueta.font_size = 40
	etiqueta.outline_size = 10
	etiqueta.modulate = Color(0.95, 0.8, 0.45) if rol != "nodo" else SincroniaKarth.COLOR
	etiqueta.position.y = 2.6 if rol == "nodo" else 2.15
	etiqueta.visibility_range_end = 25.0
	add_child(etiqueta)
	await get_tree().process_frame
	var terreno := get_tree().get_first_node_in_group("terreno") as TerrenoKarth
	if terreno:
		global_position.y = terreno.altura_en(global_position.x, global_position.z)


func _process(delta: float) -> void:
	_t += delta
	if rol == "tablon":
		return
	if rol == "nodo" and _modelo:
		_modelo.rotation.y += delta * 0.4
		_modelo.position.y = 0.15 + sin(_t * 1.5) * 0.08
		return
	# mira al jugador cuando está cerca
	var j := get_tree().get_first_node_in_group("jugador") as Node3D
	if j and global_position.distance_to(j.global_position) < 6.0:
		var h := j.global_position - global_position
		$Giro.rotation.y = lerp_angle($Giro.rotation.y, atan2(h.x, h.z) - PI, 1.0 - exp(-5.0 * delta))


func texto_interaccion() -> String:
	var verbo := "Hablar con"
	if rol == "nodo":
		verbo = "Tocar el"
	elif rol == "tablon":
		verbo = "Leer el"
	return "[E] %s %s" % [verbo, nombre]


func interactuar(_jugador: Node) -> void:
	var interfaz := get_tree().get_first_node_in_group("interfaz")
	if interfaz:
		interfaz.abrir_dialogo(self)


## Saludo: a veces una reacción a tu Sincronía (frases de Karth), si no uno de sus saludos.
func saludo() -> String:
	var reaccion := SincroniaKarth.reaccion(String(datos.get("reacciones", "")), Partida.umbral())
	if reaccion != "":
		return reaccion
	var lista: Array = datos.get("saludo", [])
	return String(lista[randi() % lista.size()]) if not lista.is_empty() else ""


## Pilar de cristal que flota y brilla (el Nodo de Custodia).
func _crear_nodo() -> Node3D:
	var raiz := Node3D.new()
	var cristal := MeshInstance3D.new()
	var prisma := CylinderMesh.new()
	prisma.top_radius = 0.05
	prisma.bottom_radius = 0.55
	prisma.height = 2.2
	prisma.radial_segments = 6
	cristal.mesh = prisma
	cristal.position.y = 1.2
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.25, 0.6, 0.75, 0.85)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = SincroniaKarth.COLOR
	mat.emission_energy_multiplier = 1.4
	mat.metallic = 0.3
	mat.roughness = 0.15
	cristal.material_override = mat
	raiz.add_child(cristal)
	var punta := MeshInstance3D.new()
	var p2 := CylinderMesh.new()
	p2.top_radius = 0.55
	p2.bottom_radius = 0.0
	p2.height = 0.6
	p2.radial_segments = 6
	punta.mesh = p2
	punta.position.y = -0.2 + 0.3
	punta.material_override = mat
	raiz.add_child(punta)
	var luz := OmniLight3D.new()
	luz.light_color = SincroniaKarth.COLOR
	luz.light_energy = 1.5
	luz.omni_range = 7.0
	luz.position.y = 1.4
	raiz.add_child(luz)
	return raiz


## Tablón de madera con papeles clavados.
func _crear_tablon() -> Node3D:
	var raiz := Node3D.new()
	var madera := StandardMaterial3D.new()
	madera.albedo_color = Color(0.32, 0.22, 0.14)
	madera.roughness = 0.9
	var papel := StandardMaterial3D.new()
	papel.albedo_color = Color(0.85, 0.8, 0.68)
	for x in [-0.85, 0.85]:
		var poste := MeshInstance3D.new()
		var caja := BoxMesh.new()
		caja.size = Vector3(0.12, 2.0, 0.12)
		poste.mesh = caja
		poste.material_override = madera
		poste.position = Vector3(x, 1.0, 0)
		raiz.add_child(poste)
	var tabla := MeshInstance3D.new()
	var t := BoxMesh.new()
	t.size = Vector3(1.9, 1.0, 0.06)
	tabla.mesh = t
	tabla.material_override = madera
	tabla.position = Vector3(0, 1.45, 0)
	raiz.add_child(tabla)
	var azar := RandomNumberGenerator.new()
	azar.seed = 7
	for i in 6:
		var hoja := MeshInstance3D.new()
		var h := BoxMesh.new()
		h.size = Vector3(0.32, 0.4, 0.01)
		hoja.mesh = h
		hoja.material_override = papel
		hoja.position = Vector3(-0.65 + (i % 3) * 0.62 + azar.randf_range(-0.05, 0.05), 1.68 - (i / 3) * 0.46, 0.04)
		hoja.rotation.z = azar.randf_range(-0.12, 0.12)
		raiz.add_child(hoja)
	return raiz
