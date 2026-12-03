class_name Apariencia
extends RefCounted
## Aplica una receta de apariencia (ya resuelta con RecetaApariencia.resolver) a un modelo 3D
## (kit de herramientas, reutilizable entre juegos).
##
##   var r := RecetaApariencia.resolver(receta, catalogo)
##   Apariencia.aplicar(modelo, r)                 # colores como parámetros "color_<canal>"
##   Apariencia.aplicar(modelo, r, mi_funcion)     # o los colores los pone el juego: f(canal, color)
##
## - formas: pesos de blend shapes (shape keys de Blender) con el mismo nombre, en todas las
##   mallas del modelo. Si una malla no tiene esa forma, no pasa nada.
## - piezas: escenas (.glb / .tscn) que se cuelgan del hueso indicado con BoneAttachment3D.
##   Sin esqueleto o sin ese hueso, se cuelgan de la raíz. Las piezas anteriores se quitan.
## - shader: parámetros que se ponen en los ShaderMaterial del modelo (los que no existen en
##   el shader no hacen nada).
##
## Devuelve las piezas nuevas, por si el juego quiere cambiarles los materiales.

const GRUPO_PIEZA := "apariencia_pieza"


static func aplicar(raiz: Node3D, resuelta: Dictionary, al_color: Callable = Callable()) -> Array:
	var nuevas := _poner_piezas(raiz, resuelta.get("piezas", {}))
	var mallas := raiz.find_children("*", "MeshInstance3D", true, false)
	for mi in mallas:
		_formas(mi, resuelta.get("formas", {}))
	_shader(mallas, resuelta.get("shader", {}))
	var colores: Dictionary = resuelta.get("colores", {})
	if al_color.is_valid():
		for canal in colores:
			al_color.call(canal, colores[canal])
	else:
		var como_shader := {}
		for canal in colores:
			como_shader["color_" + str(canal)] = colores[canal]
		_shader(mallas, como_shader)
	return nuevas


static func _formas(mi: MeshInstance3D, formas: Dictionary) -> void:
	if mi.mesh == null or formas.is_empty():
		return
	for nombre in formas:
		var i := mi.find_blend_shape_by_name(StringName(nombre))
		if i >= 0:
			mi.set_blend_shape_value(i, float(formas[nombre]))


static func _shader(mallas: Array, valores: Dictionary) -> void:
	if valores.is_empty():
		return
	var vistos := {}
	for mi in mallas:
		var mats: Array = [mi.material_override]
		if mi.mesh != null:
			for i in mi.mesh.get_surface_count():
				mats.append(mi.get_active_material(i))
		for m in mats:
			if m is ShaderMaterial and not vistos.has(m):
				vistos[m] = true
				for k in valores:
					m.set_shader_parameter(StringName(k), valores[k])


static func _poner_piezas(raiz: Node3D, piezas: Dictionary) -> Array:
	for viejo in raiz.find_children("*", "", true, false):
		if viejo.is_in_group(GRUPO_PIEZA):
			viejo.get_parent().remove_child(viejo)
			viejo.queue_free()
	var nuevas: Array = []
	var esqueleto: Skeleton3D = null
	var lista := raiz.find_children("*", "Skeleton3D", true, false)
	if not lista.is_empty():
		esqueleto = lista[0]
	for ranura in piezas:
		var p: Dictionary = piezas[ranura]
		var ruta := str(p.get("ruta", ""))
		if ruta == "" or not ResourceLoader.exists(ruta):
			continue
		var escena := load(ruta) as PackedScene
		if escena == null:
			continue
		var pieza := escena.instantiate() as Node3D
		if pieza == null:
			continue
		pieza.name = "Pieza_" + str(ranura)
		var hueso := str(p.get("hueso", ""))
		if esqueleto != null and hueso != "" and esqueleto.find_bone(hueso) >= 0:
			var ancla := BoneAttachment3D.new()
			ancla.name = "Ancla_" + str(ranura)
			ancla.bone_name = hueso
			ancla.add_to_group(GRUPO_PIEZA)
			esqueleto.add_child(ancla)
			ancla.add_child(pieza)
		else:
			pieza.add_to_group(GRUPO_PIEZA)
			raiz.add_child(pieza)
		nuevas.append(pieza)
	return nuevas
