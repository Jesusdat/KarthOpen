class_name CuerpoHumano
extends Node3D
## El cuerpo humano de MPFB2 (modelos/humano/humano.glb) vestido con una receta del creador
## de personajes (kit/apariencia). Lo usan el jugador y los NPC.
##
##   var c := CuerpoHumano.crear(receta)      # receta del creador (o {} = por defecto)
##   c.aplicar(otra_receta)
##   c.animacion()                            # su AnimationPlayer (quieto, caminar, golpe, apuntar)
##
## Los colores van por material: cada canal pinta los materiales cuyo nombre empieza con él
## ("pelo" pinta "pelo" y "pelo_cejas"). La "altura" escala el modelo entero.

const CATALOGO := "res://datos/apariencia.cfg"
const ModelBuilder := preload("res://modelos/model_builder.gd")

var bando := "colonos"
var receta := {}
var _modelo: Node3D
var _materiales := {}       # nombre del material -> StandardMaterial3D propio de este cuerpo
var _arma_ruta := ""
var _agarre := ""
var _arma: Node3D

## Cómo queda un arma en la mano derecha (en el espacio del hueso hand_r): su +Y (la hoja o el
## cañón) sale del puño hacia adelante y arriba en la pose "quieto"; sale de medir el hueso.
const AGARRE := Transform3D(Basis(Vector3(0.5743, 0.0139, -0.8185), Vector3(0.6628, 0.5789, 0.4749),
		Vector3(0.4805, -0.8153, 0.3233)), Vector3(0, 0.08, 0))
## Armas de dos manos y de fuego: medidas para que apunten al frente en "golpe_dos" (estocada),
## "disparar" (pistola) y "disparar_rifle".
const AGARRES := {
	"dos_manos": Transform3D(Basis(Vector3(-0.7429, 0.1878, 0.6426), Vector3(-0.3779, 0.6747, -0.634),
			Vector3(-0.5526, -0.7138, -0.4303)), Vector3(-0.0337, 0.0492, -0.0533)),
	"pistola": Transform3D(Basis(Vector3(-0.6591, 0.072, 0.7486), Vector3(-0.5217, 0.6731, -0.5241),
			Vector3(-0.5417, -0.736, -0.4061)), Vector3(-0.0451, 0.049, -0.0444)),
	"rifle": Transform3D(Basis(Vector3(-0.8103, 0.0216, 0.5856), Vector3(-0.5726, 0.1832, -0.7991),
			Vector3(-0.1245, -0.9828, -0.1361)), Vector3(-0.0465, 0.0083, -0.0646)),
}


static func catalogo(nombre_bando := "colonos") -> Dictionary:
	return DatosCfg.seccion(CATALOGO, nombre_bando)


static func crear(receta_inicial := {}, nombre_bando := "colonos") -> CuerpoHumano:
	var c := CuerpoHumano.new()
	c.name = "CuerpoHumano"
	c.bando = nombre_bando
	c.receta = receta_inicial
	return c


func _ready() -> void:
	var cat := catalogo(bando)
	var r := RecetaApariencia.validar(receta, cat)
	var ruta := String(cat.get("modelos", {}).get(r["cuerpo"], "res://modelos/humano/humano.glb"))
	_modelo = (load(ruta) as PackedScene).instantiate()
	_modelo.name = "Modelo"
	add_child(_modelo)
	# materiales propios (cada personaje tiene sus colores)
	for mi in _modelo.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		for s in m.mesh.get_surface_count():
			var base := m.mesh.surface_get_material(s)
			if base == null:
				continue
			var nombre := base.resource_name
			if not _materiales.has(nombre):
				_materiales[nombre] = base.duplicate()
			m.set_surface_override_material(s, _materiales[nombre])
	for nombre_anim in ["quieto", "caminar", "apuntar", "correr", "saltar", "quieto_dos", "quieto_rifle"]:
		var ap := animacion()
		if ap and ap.has_animation(nombre_anim):
			ap.get_animation(nombre_anim).loop_mode = Animation.LOOP_LINEAR
	aplicar(receta)
	if _arma_ruta != "":          # pidieron un arma antes de que el cuerpo existiera
		var pendiente := _arma_ruta
		_arma_ruta = ""
		poner_arma(pendiente, _agarre)


## Viste el cuerpo con una receta (se valida contra el catálogo; nunca falla).
func aplicar(nueva: Dictionary) -> void:
	var cat := catalogo(bando)
	receta = RecetaApariencia.validar(nueva, cat)
	if _modelo == null:
		return
	var resuelta := RecetaApariencia.resolver(receta, cat)
	Apariencia.aplicar(_modelo, resuelta, _pintar)
	scale = Vector3.ONE * float(resuelta["formas"].get("altura", 1.0))


## Pone en la mano derecha el modelo de un arma (JSON de piezas, modelos/armas/). "" = sin arma.
func poner_arma(ruta: String, agarre := "") -> void:
	if ruta == _arma_ruta and agarre == _agarre and (ruta == "" or is_instance_valid(_arma)):
		return
	_arma_ruta = ruta
	_agarre = agarre
	if is_instance_valid(_arma):
		_arma.get_parent().queue_free()
	_arma = null
	if ruta == "" or not FileAccess.file_exists(ruta) or _modelo == null:
		return
	var esqueleto := _modelo.find_children("*", "Skeleton3D", true, false)
	if esqueleto.is_empty() or (esqueleto[0] as Skeleton3D).find_bone("hand_r") < 0:
		return
	var datos = JSON.parse_string(FileAccess.get_file_as_string(ruta))
	if not datos is Dictionary:
		return
	var mano := BoneAttachment3D.new()
	mano.name = "ManoDerecha"
	mano.bone_name = "hand_r"
	esqueleto[0].add_child(mano)
	_arma = ModelBuilder.construir(datos)["nodo"]
	_arma.name = "Arma"
	_arma.transform = AGARRES.get(agarre, AGARRE)
	mano.add_child(_arma)


func arma() -> Node3D:
	return _arma if is_instance_valid(_arma) else null


func animacion() -> AnimationPlayer:
	if _modelo == null:
		return null
	var lista := _modelo.find_children("*", "AnimationPlayer", true, false)
	return lista[0] if not lista.is_empty() else null


## Valor de una forma (blend shape) en la malla, para pruebas.
func forma(nombre: String) -> float:
	for mi in _modelo.find_children("*", "MeshInstance3D", true, false):
		var i := (mi as MeshInstance3D).find_blend_shape_by_name(StringName(nombre))
		if i >= 0:
			return (mi as MeshInstance3D).get_blend_shape_value(i)
	return 0.0


func color_de(material: String) -> Color:
	var m: StandardMaterial3D = _materiales.get(material)
	return m.albedo_color if m else Color.BLACK


func _pintar(canal: String, color: Color) -> void:
	for nombre in _materiales:
		if nombre == canal or String(nombre).begins_with(canal + "_"):
			(_materiales[nombre] as StandardMaterial3D).albedo_color = color
