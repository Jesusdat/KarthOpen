class_name Criatura
extends CharacterBody3D
## Criatura enemiga en tiempo real. Todo sale de datos/criaturas.cfg (y el nombre de
## datos/monstruos.cfg). Ciclo: ronda cerca de su guarida → te ve → te persigue →
## elige un ataque según la distancia → aviso (preparación) → golpe → recuperación.
## Si le bajas el aguante queda aturdida; si se aleja mucho de su guarida, regresa y se cura.

signal murio(criatura: Criatura)
signal herida(criatura: Criatura)

const DATOS := "res://datos/criaturas.cfg"
const MONSTRUOS := "res://datos/monstruos.cfg"

enum Estado { RONDA, PERSIGUE, PREPARA, ATACA, RECUPERA, ATURDIDA, REGRESA, MUERTA }

var tipo := "nidal"
var nombre := "Nidal"
var vivo := true
var vida := 60.0
var vida_max := 60.0
var aguante := 40.0
var aguante_max := 40.0
var estado := Estado.RONDA
var guarida := Vector3.ZERO      # su punto de origen
var radio_golpe := 0.6           # lo usa Golpe.aplicar_en_area
var alto_golpe := 1.1

var _d: Dictionary
var _ataques: Array = []         # [{nombre, datos}]
var _ataque: Dictionary = {}     # ataque en curso
var _t := 0.0                    # tiempo en el estado actual
var _esperas := {}               # ataque -> segundos para poder repetirlo
var _ya_golpeados := {}
var _objetivo: Node3D
var _modelo                       # ModeloPiezas o ModeloHumanoCriatura (mismos métodos)
var _destino_ronda := Vector3.ZERO
var _sin_golpes := 0.0
var _dir_ataque := Vector3.FORWARD
var _gravedad := 16.0
# estados que ponen las habilidades
var _lento := 0.0                # 0.4 = camina 40 % más lento
var _t_lento := 0.0
var _marca := 1.0                # recibe × este daño
var _t_marca := 0.0
var _sangrados: Array = []       # [{"dps", "t"}]
var _t_tic := 0.0
var _punto_area := Vector3.ZERO   # dónde cae un ataque de área
var _marca_area: MeshInstance3D   # círculo rojo de aviso
var es_jefe := false
var invocador: Node = null       # quien la invocó (el Guardián)


## Prepara la criatura desde los datos. Llamar antes de añadirla al árbol.
func configurar(tipo_criatura: String, punto_guarida: Vector3) -> void:
	tipo = tipo_criatura
	guarida = punto_guarida
	_d = DatosCfg.seccion(DATOS, tipo)
	var base := String(_d.get("base", tipo))
	nombre = String(DatosCfg.valor(MONSTRUOS, base, "name", tipo.capitalize()))
	vida_max = float(_d.get("vida", 60.0))
	vida = vida_max
	aguante_max = float(_d.get("aguante", 40.0))
	aguante = aguante_max
	radio_golpe = float(_d.get("radio", 0.6))
	alto_golpe = float(_d.get("alto", 1.1))
	es_jefe = bool(_d.get("jefe", false))
	_ataques.clear()
	for a in _d.get("ataques", []):
		_ataques.append({"nombre": String(a), "datos": DatosCfg.seccion(DATOS, String(a))})


func _ready() -> void:
	add_to_group("criaturas")
	collision_layer = 4          # capa 3: criaturas
	collision_mask = 1 | 4       # mundo y otras criaturas (al jugador lo empujan los golpes, no el cuerpo)
	floor_snap_length = 0.4
	var forma := CapsuleShape3D.new()
	forma.radius = radio_golpe
	forma.height = maxf(alto_golpe, radio_golpe * 2.0)
	var col := CollisionShape3D.new()
	col.shape = forma
	col.position.y = forma.height * 0.5
	add_child(col)
	var ruta_modelo := String(_d.get("modelo", "res://modelos/nidal.json"))
	if ruta_modelo == "humano":
		# humanos de MPFB2 con apariencia al azar; "apariencia" fija rasgos y colores
		var cat := CuerpoHumano.catalogo()
		var receta := RecetaApariencia.aleatoria(cat, _d.get("apariencia", {}), 0.5)
		for seccion in ["formas", "colores"]:
			for k in _d.get("apariencia", {}).get(seccion, {}):
				receta[seccion][k] = _d["apariencia"][seccion][k]
		_modelo = ModeloHumanoCriatura.crear(receta, "colonos", float(_d.get("escala", 1.0)), String(_d.get("arma", "")))
	else:
		_modelo = ModeloPiezas.crear(ruta_modelo, float(_d.get("escala", 1.9)))
	if _modelo:
		_modelo.rotation_degrees.y = float(_d.get("giro_modelo", 180.0))
		var pivote := Node3D.new()
		pivote.name = "Giro"
		add_child(pivote)
		pivote.add_child(_modelo)
	_nuevo_destino_ronda()


func _physics_process(delta: float) -> void:
	_t += delta
	for k in _esperas.keys():
		_esperas[k] = maxf(_esperas[k] - delta, 0.0)
	if not is_on_floor():
		velocity.y -= _gravedad * delta
	if _objetivo == null or not is_instance_valid(_objetivo):
		_objetivo = get_tree().get_first_node_in_group("jugador") as Node3D
	_estados(delta)
	if not vivo and estado != Estado.MUERTA:
		return

	# el aguante vuelve si no le pegan
	_sin_golpes += delta
	if _sin_golpes > 1.5 and estado != Estado.ATURDIDA:
		aguante = minf(aguante + float(_d.get("recupera_aguante", 12.0)) * delta, aguante_max)

	match estado:
		Estado.RONDA: _ronda(delta)
		Estado.PERSIGUE: _persigue(delta)
		Estado.PREPARA: _prepara(delta)
		Estado.ATACA: _ataca(delta)
		Estado.RECUPERA: _recupera(delta)
		Estado.ATURDIDA: _aturdida(delta)
		Estado.REGRESA: _regresa(delta)
		Estado.MUERTA:
			velocity.x = move_toward(velocity.x, 0, 20 * delta)
			velocity.z = move_toward(velocity.z, 0, 20 * delta)
	move_and_slide()


# ================================================================ estados

func _ronda(delta: float) -> void:
	if _ve_al_objetivo():
		_cambiar(Estado.PERSIGUE)
		return
	var hacia := _destino_ronda - global_position
	hacia.y = 0
	if hacia.length() < 0.8 or _t > 8.0:
		_frenar(delta)
		if _t > 2.5:
			_nuevo_destino_ronda()
			_t = 0.0
		_anim("quieto")
	else:
		_caminar_hacia(hacia.normalized(), float(_d.get("velocidad_patrulla", 1.1)), delta)
		_anim("caminar", 0.7)


func _persigue(delta: float) -> void:
	if not _objetivo_vivo():
		_cambiar(Estado.REGRESA)
		return
	if _lejos_de_casa():
		_cambiar(Estado.REGRESA)
		return
	var hacia := _objetivo.global_position - global_position
	hacia.y = 0
	var dist := hacia.length()
	var ataque := _elegir_ataque(dist)
	if not ataque.is_empty():
		_ataque = ataque
		_dir_ataque = hacia.normalized() if dist > 0.01 else -global_basis.z
		_cambiar(Estado.PREPARA)
		var tipo_ataque := String(ataque["datos"].get("tipo", "cuerpo"))
		if tipo_ataque == "area_objetivo":
			_punto_area = _objetivo.global_position
			_mostrar_marca(_punto_area, float(ataque["datos"].get("radio", 2.5)))
		elif tipo_ataque == "nova":
			_punto_area = global_position
			_mostrar_marca(_punto_area, float(ataque["datos"].get("radio", 4.0)))
		elif tipo_ataque == "barrido":
			_punto_area = global_position + _dir_ataque * float(ataque["datos"].get("adelante", 2.0))
			_mostrar_marca(_punto_area, float(ataque["datos"].get("radio", 2.0)))
		Efectos.sonido("aviso", global_position + Vector3.UP)
		return
	var dir := hacia.normalized() + _separacion() * 0.6
	var preferida := float(_d.get("distancia_preferida", 0.0))
	if preferida > 0.0 and dist < preferida:
		# le gusta pelear de lejos: se aleja de frente al jugador
		if dist < preferida * 0.6:
			_caminar_hacia(-hacia.normalized(), float(_d.get("velocidad", 3.4)) * 0.8, delta)
			_mirar(hacia.normalized(), delta, float(_d.get("giro", 8.0)) * 2.0)
		else:
			_frenar(delta)
			_mirar(hacia.normalized(), delta, float(_d.get("giro", 8.0)))
		_anim("caminar", 0.8)
		return
	_caminar_hacia(dir.normalized(), float(_d.get("velocidad", 3.4)), delta)
	_anim("caminar", 1.3)


func _prepara(delta: float) -> void:
	_frenar(delta)
	var a: Dictionary = _ataque["datos"]
	var prep := float(a.get("preparacion", 0.6))
	# sigue apuntando al jugador durante el aviso, pero cada vez más lento
	if _objetivo_vivo():
		var hacia := _objetivo.global_position - global_position
		hacia.y = 0
		if hacia.length() > 0.1:
			_dir_ataque = _dir_ataque.slerp(hacia.normalized(), clampf(delta * 6.0 * (1.0 - _t / prep), 0.0, 1.0)).normalized()
	_mirar(_dir_ataque, delta, 3.0)
	if _modelo is ModeloHumanoCriatura:
		_modelo.ataque = String(a.get("tipo", "cuerpo"))
	if _modelo:
		_modelo.congelar("atacar", 0.33 * clampf(_t / prep, 0.0, 1.0))
	if _marca_area:
		var k := clampf(_t / prep, 0.0, 1.0)
		(_marca_area.material_override as StandardMaterial3D).albedo_color.a = 0.15 + 0.35 * k
	if _t >= prep:
		_ya_golpeados.clear()
		var tipo_ataque := String(a.get("tipo", "cuerpo"))
		if tipo_ataque != "cuerpo":
			_cambiar(Estado.ATACA)
			_ataque_especial(tipo_ataque, a)
			if _modelo:
				_modelo.reproducir("atacar", 2.0, true)
			return
		var avance := float(a.get("avance", 3.0))
		velocity.x = _dir_ataque.x * avance
		velocity.z = _dir_ataque.z * avance
		if a.has("salto"):
			velocity.y = float(a["salto"])
		_cambiar(Estado.ATACA)
		if _modelo:
			_modelo.reproducir("atacar", 2.0, true)


func _ataca(delta: float) -> void:
	var a: Dictionary = _ataque["datos"]
	if String(a.get("tipo", "cuerpo")) != "cuerpo":
		_frenar(delta)
		if _t >= float(a.get("activo", 0.2)):
			_esperas[_ataque["nombre"]] = float(a.get("espera", 0.0))
			_cambiar(Estado.RECUPERA)
		return
	if not a.has("salto"):
		velocity.x = move_toward(velocity.x, 0, 10 * delta)
		velocity.z = move_toward(velocity.z, 0, 10 * delta)
	var centro := global_position + Vector3.UP * alto_golpe * 0.5 + _dir_ataque * float(a.get("alcance", 1.2))
	var golpe := {"dano": float(a.get("dano", 10.0)), "aturdir": 0.0, "empuje": 5.0,
			"origen": self, "fuerte": a.has("salto")}
	var res := Golpe.aplicar_en_area(get_tree(), "jugador", centro, float(a.get("radio", 1.0)), golpe, _ya_golpeados)
	for r in res:
		if r["resultado"] in ["dano", "muerto"]:
			Efectos.sonido("golpe_enjambre", r["punto"])
			Efectos.efecto("golpe_enjambre", r["punto"])
		elif r["resultado"] in ["bloqueado", "guardia_rota"]:
			# rebota en el bloqueo: recupera más largo
			_t = 0.0
			_esperas[_ataque["nombre"]] = float(a.get("espera", 0.0))
			_cambiar(Estado.RECUPERA)
			_t = -0.3
			return
	if _t >= float(a.get("activo", 0.15)) and (is_on_floor() or _t > 1.5):
		_esperas[_ataque["nombre"]] = float(a.get("espera", 0.0))
		_cambiar(Estado.RECUPERA)


## Ataques que no son cuerpo a cuerpo: "area_objetivo" (cae donde estabas), "nova"
## (alrededor de la criatura), "barrido" (un área frente a ella) e "invocar" (llama criaturas).
func _ataque_especial(tipo_ataque: String, a: Dictionary) -> void:
	_quitar_marca()
	match tipo_ataque:
		"area_objetivo", "nova", "barrido":
			var golpe := {"dano": float(a.get("dano", 10.0)), "aturdir": 0.0, "empuje": 6.0,
					"origen": self, "fuerte": true}
			var centro := _punto_area + Vector3.UP * 0.6
			# radio del área: se mide al eje del jugador, así que no se suma su ancho
			var res := Golpe.aplicar_en_area(get_tree(), "jugador", centro, float(a.get("radio", 2.5)) - 0.35, golpe, {})
			Efectos.efecto("muerte_enjambre", _punto_area + Vector3.UP * 0.3)
			Efectos.sonido("golpe_enjambre", _punto_area)
			if tipo_ataque == "nova":
				Efectos.sacudir.emit(0.35)
			for r in res:
				if r["resultado"] in ["dano", "muerto"]:
					Efectos.efecto("golpe_enjambre", r["punto"])
		"invocar":
			var vivas := 0
			for n in get_tree().get_nodes_in_group("criaturas"):
				if n.get("invocador") == self and n.get("vivo"):
					vivas += 1
			var tipo_c := String(a.get("criatura", "nidal"))
			for i in maxi(int(a.get("cantidad", 3)) - vivas, 0):
				var c := Criatura.new()
				c.configurar(tipo_c, guarida)
				c.invocador = self
				get_parent().add_child(c)
				var ang := TAU * i / 3.0 + randf()
				c.global_position = global_position + Vector3(cos(ang), 0.5, sin(ang)) * (radio_golpe + 2.0)
				Efectos.efecto("muerte_enjambre", c.global_position)
			Efectos.sonido("aviso", global_position)


func _mostrar_marca(punto: Vector3, radio: float) -> void:
	_quitar_marca()
	_marca_area = MeshInstance3D.new()
	var cil := CylinderMesh.new()
	cil.top_radius = radio
	cil.bottom_radius = radio
	cil.height = 0.06
	_marca_area.mesh = cil
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.15, 0.1, 0.15)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_marca_area.material_override = mat
	_marca_area.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_marca_area.top_level = true
	add_child(_marca_area)
	var terreno := get_tree().get_first_node_in_group("terreno") as TerrenoKarth
	var y := terreno.altura_en(punto.x, punto.z) if terreno else punto.y
	_marca_area.global_position = Vector3(punto.x, y + 0.08, punto.z)


func _quitar_marca() -> void:
	if _marca_area and is_instance_valid(_marca_area):
		_marca_area.queue_free()
	_marca_area = null


func _recupera(delta: float) -> void:
	_frenar(delta)
	_anim("quieto")
	if _t >= float(_ataque.get("datos", {}).get("recuperacion", 0.7)):
		_cambiar(Estado.PERSIGUE)


func _aturdida(delta: float) -> void:
	_frenar(delta * 0.5)
	if _modelo:
		_modelo.reproducir("quieto", 0.3)
	if _t >= float(_d.get("aturdido", 1.2)):
		aguante = aguante_max
		_cambiar(Estado.PERSIGUE)


func _regresa(delta: float) -> void:
	var hacia := guarida - global_position
	hacia.y = 0
	vida = minf(vida + vida_max * 0.25 * delta, vida_max)
	herida.emit(self)
	if hacia.length() < 2.0:
		vida = vida_max
		_cambiar(Estado.RONDA)
		return
	_caminar_hacia(hacia.normalized(), float(_d.get("velocidad", 3.4)), delta)
	_anim("caminar", 1.3)


# ================================================================ recibir golpes

func recibir_golpe(golpe: Dictionary) -> String:
	if not vivo:
		return ""
	var dano := float(golpe.get("dano", 0.0)) * _marca
	golpe["dano_hecho"] = dano
	vida -= dano
	for e in golpe.get("estados", []):
		poner_estado(e)
	_sin_golpes = 0.0
	herida.emit(self)
	if _modelo:
		_modelo.destellar()
	var origen := golpe.get("origen") as Node3D
	var empuje := Vector3.ZERO
	if origen:
		empuje = global_position - origen.global_position
		empuje.y = 0
		empuje = empuje.normalized() * float(golpe.get("empuje", 1.0))
	if vida <= 0.0:
		_morir(empuje)
		return "muerto"
	velocity.x += empuje.x
	velocity.z += empuje.z
	# si estaba tranquila o regresando, ahora te persigue
	if estado in [Estado.RONDA, Estado.REGRESA]:
		_cambiar(Estado.PERSIGUE)
	aguante -= float(golpe.get("aturdir", 0.0))
	if aguante <= 0.0 and estado != Estado.ATURDIDA:
		_quitar_marca()
		_cambiar(Estado.ATURDIDA)
		Efectos.numero("¡Aturdido!", global_position + Vector3.UP * (alto_golpe + 0.6), Color(1, 0.85, 0.3))
	return "dano"


## Estados de las habilidades: {"tipo": "ralentizar", "pct", "dur"}, {"tipo": "marca", "mult", "dur"},
## {"tipo": "sangrado", "total", "dur"}.
func poner_estado(e: Dictionary) -> void:
	match String(e.get("tipo", "")):
		"ralentizar":
			_lento = maxf(_lento, clampf(float(e.get("pct", 0.3)), 0.0, 0.9))
			_t_lento = maxf(_t_lento, float(e.get("dur", 3.0)))
		"marca":
			_marca = maxf(_marca, float(e.get("mult", 1.2)))
			_t_marca = maxf(_t_marca, float(e.get("dur", 6.0)))
		"sangrado":
			var dur := maxf(float(e.get("dur", 4.0)), 0.1)
			_sangrados.append({"dps": float(e.get("total", 0.0)) / dur, "t": dur})


## ¿Tiene algún estado? (para pruebas y para el HUD más adelante)
func tiene_estado(tipo: String) -> bool:
	match tipo:
		"ralentizar": return _t_lento > 0.0
		"marca": return _t_marca > 0.0
		"sangrado": return not _sangrados.is_empty()
	return false


func _estados(delta: float) -> void:
	if _t_lento > 0.0:
		_t_lento -= delta
		if _t_lento <= 0.0:
			_lento = 0.0
	if _t_marca > 0.0:
		_t_marca -= delta
		if _t_marca <= 0.0:
			_marca = 1.0
	if _sangrados.is_empty() or not vivo:
		return
	var dps := 0.0
	for sg in _sangrados:
		dps += sg["dps"]
		sg["t"] -= delta
	_sangrados = _sangrados.filter(func(sg): return sg["t"] > 0.0)
	vida -= dps * delta
	_t_tic += delta
	if _t_tic >= 1.0:
		_t_tic = 0.0
		Efectos.numero(str(roundi(dps)), global_position + Vector3.UP * (alto_golpe + 0.3), Color(0.85, 0.2, 0.2))
	herida.emit(self)
	if vida <= 0.0:
		_morir(Vector3.ZERO)


func _soltar_botin() -> void:
	for par in _d.get("botin", []):
		if randf() < float(par[1]):
			var b := Botin.crear(String(par[0]), 1)
			get_parent().add_child(b)
			b.global_position = global_position + Vector3(randf_range(-0.6, 0.6), 0.4, randf_range(-0.6, 0.6))


func _morir(empuje: Vector3) -> void:
	vivo = false
	vida = 0.0
	velocity = empuje * 1.5 + Vector3.UP * 2.0
	_cambiar(Estado.MUERTA)
	collision_layer = 0
	_quitar_marca()
	_soltar_botin()
	Efectos.sonido("muerte_enjambre", global_position)
	Efectos.efecto("muerte_enjambre", global_position + Vector3.UP * 0.5)
	murio.emit(self)
	if invocador == null:
		Partida.registrar_baja(self)
	if _modelo is ModeloHumanoCriatura and _modelo.tiene("morir"):
		_modelo.reproducir("morir", 1.0, true)      # los humanos caen de espaldas
		var t := create_tween()
		t.tween_interval(2.2)
		t.tween_property(_modelo, "position:y", -0.6, 0.8).set_ease(Tween.EASE_IN)
		t.tween_callback(queue_free)
	elif _modelo:
		_modelo.reproducir("quieto", 0.0)
		var t := create_tween()
		t.tween_interval(0.6)
		t.tween_property(_modelo, "scale", Vector3(1.2, 0.05, 1.2), 0.5).set_ease(Tween.EASE_IN)
		t.tween_callback(queue_free)
	else:
		queue_free()


# ================================================================ ayudas

func _cambiar(nuevo: Estado) -> void:
	estado = nuevo
	_t = 0.0


func _elegir_ataque(dist: float) -> Dictionary:
	var opciones := []
	var total := 0
	for a in _ataques:
		var d: Dictionary = a["datos"]
		if _esperas.get(a["nombre"], 0.0) > 0.0:
			continue
		if dist >= float(d.get("distancia_min", 0.0)) and dist <= float(d.get("distancia_max", 2.0)):
			opciones.append(a)
			total += int(d.get("peso", 1))
	if opciones.is_empty():
		return {}
	var r := randi() % total
	for a in opciones:
		r -= int(a["datos"].get("peso", 1))
		if r < 0:
			return a
	return opciones[0]


func _ve_al_objetivo() -> bool:
	if not _objetivo_vivo():
		return false
	return global_position.distance_to(_objetivo.global_position) <= float(_d.get("vision", 15.0)) \
			and guarida.distance_to(_objetivo.global_position) <= float(_d.get("correa", 30.0))


func _objetivo_vivo() -> bool:
	return _objetivo != null and is_instance_valid(_objetivo) and bool(_objetivo.get("vivo"))


func _lejos_de_casa() -> bool:
	return Vector2(global_position.x - guarida.x, global_position.z - guarida.z).length() > float(_d.get("correa", 30.0))


func _caminar_hacia(dir: Vector3, vel: float, delta: float) -> void:
	vel *= 1.0 - _lento
	velocity.x = move_toward(velocity.x, dir.x * vel, 20.0 * delta)
	velocity.z = move_toward(velocity.z, dir.z * vel, 20.0 * delta)
	_mirar(dir, delta, float(_d.get("giro", 8.0)))


func _frenar(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0, 18.0 * delta)
	velocity.z = move_toward(velocity.z, 0, 18.0 * delta)


func _mirar(dir: Vector3, delta: float, rapidez: float) -> void:
	if dir.length() < 0.01:
		return
	var angulo := atan2(-dir.x, -dir.z)
	rotation.y = lerp_angle(rotation.y, angulo, 1.0 - exp(-rapidez * delta))


## Empuje suave para que no se encimen varias criaturas.
func _separacion() -> Vector3:
	var s := Vector3.ZERO
	for n in get_tree().get_nodes_in_group("criaturas"):
		if n == self or not is_instance_valid(n):
			continue
		var d: Vector3 = global_position - (n as Node3D).global_position
		d.y = 0
		var l := d.length()
		if l > 0.01 and l < radio_golpe * 3.0:
			s += d / l * (1.0 - l / (radio_golpe * 3.0))
	return s


func _nuevo_destino_ronda() -> void:
	var a := randf() * TAU
	var r := randf_range(2.0, 7.0)
	_destino_ronda = guarida + Vector3(cos(a) * r, 0, sin(a) * r)


func _anim(nombre_anim: String, vel := 1.0) -> void:
	if _modelo:
		_modelo.reproducir(nombre_anim, vel)
