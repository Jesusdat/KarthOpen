class_name Portal
extends Node3D
## Paso a otra región (E para viajar). `destino` es la escena de la región y `entrada` el
## nombre del Marker3D (grupo "entradas") donde apareces allá. Se ve como un arco de piedra
## con luz; el color cambia con el destino.

@export_file("*.tscn") var destino := ""
@export var entrada := ""
@export var texto := "Viajar"
@export var color := Color(0.6, 0.45, 1.0)


func _ready() -> void:
	add_to_group("interactuables")
	var piedra := StandardMaterial3D.new()
	piedra.albedo_color = Color(0.3, 0.28, 0.3)
	piedra.roughness = 0.95
	for x in [-1.3, 1.3]:
		var pilar := MeshInstance3D.new()
		var caja := BoxMesh.new()
		caja.size = Vector3(0.6, 3.6, 0.6)
		pilar.mesh = caja
		pilar.material_override = piedra
		pilar.position = Vector3(x, 1.8, 0)
		add_child(pilar)
	var dintel := MeshInstance3D.new()
	var d := BoxMesh.new()
	d.size = Vector3(3.4, 0.5, 0.7)
	dintel.mesh = d
	dintel.material_override = piedra
	dintel.position = Vector3(0, 3.8, 0)
	add_child(dintel)
	var velo := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(2.0, 3.4)
	velo.mesh = q
	velo.position = Vector3(0, 1.75, 0)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(color.r, color.g, color.b, 0.35)
	velo.material_override = mat
	add_child(velo)
	var luz := OmniLight3D.new()
	luz.light_color = color
	luz.light_energy = 2.0
	luz.omni_range = 8.0
	luz.position = Vector3(0, 2.0, 0.5)
	add_child(luz)
	var etiqueta := Label3D.new()
	etiqueta.text = texto
	etiqueta.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	etiqueta.fixed_size = true
	etiqueta.pixel_size = 0.0007
	etiqueta.font_size = 40
	etiqueta.outline_size = 10
	etiqueta.modulate = color.lightened(0.3)
	etiqueta.position.y = 4.6
	etiqueta.visibility_range_end = 40.0
	add_child(etiqueta)
	await get_tree().process_frame
	var terreno := get_tree().get_first_node_in_group("terreno") as TerrenoKarth
	if terreno:
		global_position.y = terreno.altura_en(global_position.x, global_position.z)


func texto_interaccion() -> String:
	return "[E] %s" % texto


func interactuar(_jugador: Node) -> void:
	if destino != "" and ResourceLoader.exists(destino):
		Partida.viajar(destino, entrada)
