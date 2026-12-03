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

var bando := "colonos"
var receta := {}
var _modelo: Node3D
var _materiales := {}       # nombre del material -> StandardMaterial3D propio de este cuerpo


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
	for nombre_anim in ["quieto", "caminar", "apuntar", "correr", "saltar"]:
		var ap := animacion()
		if ap and ap.has_animation(nombre_anim):
			ap.get_animation(nombre_anim).loop_mode = Animation.LOOP_LINEAR
	aplicar(receta)


## Viste el cuerpo con una receta (se valida contra el catálogo; nunca falla).
func aplicar(nueva: Dictionary) -> void:
	var cat := catalogo(bando)
	receta = RecetaApariencia.validar(nueva, cat)
	if _modelo == null:
		return
	var resuelta := RecetaApariencia.resolver(receta, cat)
	Apariencia.aplicar(_modelo, resuelta, _pintar)
	scale = Vector3.ONE * float(resuelta["formas"].get("altura", 1.0))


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
