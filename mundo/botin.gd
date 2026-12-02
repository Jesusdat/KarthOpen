class_name Botin
extends Node3D
## Objeto tirado en el mundo (lo sueltan las criaturas). Brilla con el color de su rareza,
## muestra su nombre y se recoge con la tecla de interactuar (E).

var item := ""
var cantidad := 1
var _t := 0.0
var _cuerpo: MeshInstance3D


static func crear(nombre_item: String, n := 1) -> Botin:
	var b := Botin.new()
	b.item = nombre_item
	b.cantidad = n
	b.name = "Botin_" + nombre_item.validate_node_name()
	return b


func _ready() -> void:
	add_to_group("interactuables")
	var color := Objetos.color(item)
	_cuerpo = MeshInstance3D.new()
	var caja := BoxMesh.new()
	caja.size = Vector3(0.28, 0.28, 0.28)
	_cuerpo.mesh = caja
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color.darkened(0.3)
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 1.6
	_cuerpo.material_override = mat
	add_child(_cuerpo)
	var luz := OmniLight3D.new()
	luz.light_color = color
	luz.light_energy = 0.8
	luz.omni_range = 2.5
	luz.position.y = 0.4
	add_child(luz)
	var etiqueta := Label3D.new()
	etiqueta.text = item if cantidad == 1 else "%s ×%d" % [item, cantidad]
	etiqueta.modulate = color
	etiqueta.outline_size = 8
	etiqueta.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	etiqueta.fixed_size = true
	etiqueta.pixel_size = 0.0006
	etiqueta.font_size = 36
	etiqueta.position.y = 0.75
	etiqueta.visibility_range_end = 14.0
	add_child(etiqueta)
	# apoyarlo en el terreno
	var terreno := get_tree().get_first_node_in_group("terreno") as TerrenoKarth
	if terreno:
		global_position.y = terreno.altura_en(global_position.x, global_position.z)


func _process(delta: float) -> void:
	_t += delta
	_cuerpo.position.y = 0.3 + sin(_t * 2.5) * 0.08
	_cuerpo.rotation.y += delta * 1.5


func texto_interaccion() -> String:
	return "[E] Recoger %s" % (item if cantidad == 1 else "%s ×%d" % [item, cantidad])


func interactuar(jugador: Node) -> void:
	var ficha: Ficha = jugador.get("ficha")
	if ficha and ficha.agregar(item, cantidad):
		Efectos.sonido("recoger", global_position)
		queue_free()
