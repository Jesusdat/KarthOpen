class_name Habilidades3D
extends RefCounted
## Las habilidades de Karth (datos/habilidades.cfg) en tiempo real y en 3D.
## Lee los mismos campos que Karth: cost, cooldown, apunta, alcance, forma, tam, efectos,
## golpes, fx, sonido, efecto, efecto_onda, gasta_todo y carga. Las casillas se convierten
## a metros con progresion.cfg [conversion].
##
##   apunta "objetivo": el enemigo fijado (o el más cercano frente a ti dentro del alcance)
##   apunta "propio":   sale de ti
##   apunta "cursor":   hacia donde apunta el centro de la cámara (sobre el terreno)

const DATOS := "res://datos/habilidades.cfg"
const PROGRESION := "res://datos/progresion.cfg"

var jugador: Node3D                  # Jugador (con ficha, energia, fijado, curar(), dar_escudo())
var ids: Array[String] = []          # habilidades en las teclas 1 a 4
var recargas := {}                   # id -> segundos restantes

var _conv: Dictionary


func _init(j: Node3D) -> void:
	jugador = j
	_conv = DatosCfg.seccion(PROGRESION, "conversion")


func poner(lista: Array) -> void:
	ids.clear()
	for id in lista:
		ids.append(String(id))
	recargas.clear()


func datos(id: String) -> Dictionary:
	return DatosCfg.seccion(DATOS, id)


func nombre(i: int) -> String:
	return String(datos(ids[i]).get("name", ids[i])) if i < ids.size() else ""


func tiene_carga(i: int) -> bool:
	return i < ids.size() and datos(ids[i]).has("carga")


func avanzar(delta: float) -> void:
	for k in recargas.keys():
		recargas[k] = maxf(recargas[k] - delta, 0.0)


## Por qué no se puede usar ahora ("" = sí se puede).
func impedimento(i: int) -> String:
	if i >= ids.size():
		return "vacia"
	var h := datos(ids[i])
	if recargas.get(ids[i], 0.0) > 0.0:
		return "recarga"
	if float(jugador.energia) < float(h.get("cost", 0)):
		return "energia"
	return ""


## Lanza la habilidad i. `carga` = segundos que se mantuvo la tecla (si la habilidad carga).
## Devuelve un resumen: {"ok", "motivo", "golpeados", "dano"}.
func usar(i: int, carga := 0.0) -> Dictionary:
	var motivo := impedimento(i)
	if motivo != "":
		_avisar_impedimento(motivo)
		return {"ok": false, "motivo": motivo}
	var id := ids[i]
	var h := datos(id)
	var m := float(_conv.get("metros_por_casilla", 1.9))
	var ficha: Ficha = jugador.ficha

	# carga: multiplica daño y alarga el alcance
	var mult_carga := 1.0
	var alcance_extra := 0.0
	if h.has("carga"):
		var c: Dictionary = h["carga"]
		var frac := clampf(carga / maxf(float(c.get("max", 1.0)), 0.01), 0.0, 1.0)
		mult_carga = lerpf(1.0, float(c.get("mult_max", 1.5)), frac)
		alcance_extra = float(c.get("alcance_extra", 0.0)) * m * frac

	var alcance := float(h.get("alcance", 0)) * m
	if alcance <= 0.0:
		alcance = ficha.alcance_clase()
	alcance += alcance_extra
	var tam := float(h.get("tam", 0)) * m
	var forma := String(h.get("forma", "objetivo"))
	var apunta := String(h.get("apunta", "propio"))
	var pos: Vector3 = jugador.global_position
	var pecho := pos + Vector3.UP * 1.2

	# --- a dónde va
	var objetivo: Node3D = null
	var centro := pos
	var dir: Vector3 = jugador.frente()
	match apunta:
		"objetivo":
			objetivo = _objetivo_en_alcance(alcance)
			if objetivo == null:
				_avisar_impedimento("objetivo")
				return {"ok": false, "motivo": "objetivo"}
			centro = objetivo.global_position
		"cursor":
			centro = _punto_mira(alcance)
		_:
			centro = pos
	var hacia := centro - pos
	hacia.y = 0
	if hacia.length() > 0.1:
		dir = hacia.normalized()
	jugador.mirar_hacia(dir)

	# --- energía (gasta_todo usa todo lo que tengas, al menos el costo)
	var frac_recurso := float(jugador.energia) / maxf(float(jugador.energia_max), 1.0)
	var costo := float(h.get("cost", 0))
	if bool(h.get("gasta_todo", false)):
		costo = maxf(costo, float(jugador.energia))
	jugador.energia -= costo
	recargas[id] = float(h.get("cooldown", 1.0))

	# --- salto: llegas junto al objetivo antes de pegar
	for e in h.get("efectos", []):
		if String(e.get("tipo", "")) == "salto" and objetivo:
			jugador.saltar_junto_a(objetivo, minf(float(e.get("casillas", 5)) * m, alcance + 2.0))

	# --- quiénes caen dentro
	var golpeados := _afectados(forma, apunta, objetivo, centro, dir, tam, alcance)

	# --- efectos
	var dano_total := 0.0
	var estados: Array = []
	var empuje := 0.0
	var dano_mult := 0.0
	var escala := 0.0
	var robo := 0.0
	for e in h.get("efectos", []):
		match String(e.get("tipo", "")):
			"dano":
				dano_mult = float(e.get("mult", 1.0))
				escala = float(e.get("escala_recurso", 0.0))
			"ralentizar":
				estados.append({"tipo": "ralentizar", "pct": float(e.get("pct", 0.3)), "dur": float(e.get("dur", 3.0))})
			"marca":
				estados.append({"tipo": "marca", "mult": float(e.get("mult", 1.2)), "dur": float(e.get("dur", 6.0))})
			"empuje":
				empuje = float(e.get("casillas", 1)) * float(_conv.get("empuje_por_casilla", 6.0))
			"robo":
				robo = float(e.get("pct", 0.0))
	var golpe_base := ficha.dano_habilidad() * dano_mult * mult_carga * (1.0 + escala * frac_recurso)
	for e in h.get("efectos", []):
		if String(e.get("tipo", "")) == "sangrado":
			estados.append({"tipo": "sangrado", "total": golpe_base * float(e.get("mult", 0.5)), "dur": float(e.get("dur", 4.0))})

	var golpes := maxi(int(h.get("golpes", 1)), 1)
	for c in golpeados:
		var golpe := {"dano": golpe_base, "aturdir": golpe_base * 0.6, "empuje": maxf(empuje, 1.0),
				"origen": jugador, "fuerte": empuje > 0.0, "estados": estados,
				"punto": c.global_position + Vector3.UP * 0.8}
		var res: String = c.recibir_golpe(golpe) if dano_mult > 0.0 or not estados.is_empty() else ""
		if res == "":
			continue
		var hecho := float(golpe.get("dano_hecho", golpe_base))
		dano_total += hecho
		if hecho > 0.0:
			_numeros(hecho, golpes, golpe["punto"])

	# --- apoyos (para ti)
	for e in h.get("efectos", []):
		match String(e.get("tipo", "")):
			"curar":
				jugador.curar(ficha.curacion() * float(e.get("mult", 1.0)))
			"escudo":
				jugador.dar_escudo(ficha.curacion() * float(e.get("mult", 1.0)), float(e.get("dur", 6.0)))
	if robo > 0.0 and dano_total > 0.0:
		jugador.curar(dano_total * robo)

	_mostrar(h, pecho, centro, golpeados)
	if dano_total > 0.0:
		Efectos.pausa_golpe(0.04)
		Efectos.sacudir.emit(0.15)
	return {"ok": true, "motivo": "", "golpeados": golpeados.size(), "dano": dano_total}


# ================================================================ a quién afecta

func _afectados(forma: String, apunta: String, objetivo: Node3D, centro: Vector3, dir: Vector3,
		tam: float, alcance: float) -> Array:
	var lista: Array = []
	var pos: Vector3 = jugador.global_position
	for n in jugador.get_tree().get_nodes_in_group("criaturas"):
		var c := n as Node3D
		if c == null or not c.get("vivo"):
			continue
		var r := float(c.get("radio_golpe")) if c.get("radio_golpe") != null else 0.5
		var p := c.global_position
		var entra := false
		match forma:
			"objetivo":
				if objetivo:
					entra = c == objetivo
				else:
					entra = _plano(p, centro) <= 1.5 + r
			"circulo", "cuadrado", "cruz":
				entra = _plano(p, centro) <= maxf(tam, 1.0) + r
			"linea":
				var largo := tam if tam > 0.0 else alcance
				entra = _en_linea(pos, dir, p, largo, float(_conv.get("ancho_linea", 1.4)) * 0.5 + r)
			"cono":
				var largo := tam if tam > 0.0 else alcance
				entra = _plano(p, pos) <= largo + r and Golpe.de_frente(pos, dir, p, float(_conv.get("angulo_cono", 70.0)))
		if entra:
			lista.append(c)
	# "objetivo" con apunta propio/cursor: solo el más cercano al centro
	if forma == "objetivo" and objetivo == null and lista.size() > 1:
		lista.sort_custom(func(a, b): return _plano(a.global_position, centro) < _plano(b.global_position, centro))
		lista = [lista[0]]
	return lista


func _plano(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _en_linea(desde: Vector3, dir: Vector3, p: Vector3, largo: float, medio_ancho: float) -> bool:
	var d := Vector2(dir.x, dir.z).normalized()
	var v := Vector2(p.x - desde.x, p.z - desde.z)
	var a_lo_largo := v.dot(d)
	if a_lo_largo < -0.5 or a_lo_largo > largo:
		return false
	return absf(v.cross(d)) <= medio_ancho


## El fijado si está al alcance; si no, el más cercano frente al jugador.
func _objetivo_en_alcance(alcance: float) -> Node3D:
	var f: Node3D = jugador.fijado
	if f and is_instance_valid(f) and f.get("vivo") and _plano(f.global_position, jugador.global_position) <= alcance + 1.0:
		return f
	var mejor: Node3D = null
	var mejor_d := INF
	for n in jugador.get_tree().get_nodes_in_group("criaturas"):
		var c := n as Node3D
		if c == null or not c.get("vivo"):
			continue
		var d := _plano(c.global_position, jugador.global_position)
		if d <= alcance + 1.0 and d < mejor_d and Golpe.de_frente(jugador.global_position, _mira(), c.global_position, 100.0):
			mejor = c
			mejor_d = d
	return mejor


## Hacia dónde mira la cámara (en el plano); si no hay cámara, el frente del jugador.
func _mira() -> Vector3:
	var cam = jugador.get("camara")
	if cam:
		return -(cam.base_plana().z)
	return jugador.frente()


## Punto del terreno al centro de la pantalla, sin pasar del alcance.
func _punto_mira(alcance: float) -> Vector3:
	var pos: Vector3 = jugador.global_position
	var f: Node3D = jugador.fijado
	if f and is_instance_valid(f) and _plano(f.global_position, pos) <= alcance + 1.0:
		return f.global_position
	var cam := jugador.get_viewport().get_camera_3d()
	if cam:
		var centro_pantalla := jugador.get_viewport().get_visible_rect().size * 0.5
		var desde := cam.project_ray_origin(centro_pantalla)
		var hasta := desde + cam.project_ray_normal(centro_pantalla) * 200.0
		var q := PhysicsRayQueryParameters3D.create(desde, hasta, 1)
		var hit := jugador.get_world_3d().direct_space_state.intersect_ray(q)
		if hit:
			var p: Vector3 = hit["position"]
			var v := p - pos
			v.y = 0
			if v.length() > alcance:
				p = pos + v.normalized() * alcance
			return p
	return pos + _mira() * alcance * 0.7


# ================================================================ cómo se ve

func _numeros(total: float, golpes: int, punto: Vector3) -> void:
	var parte := total / golpes
	for k in golpes:
		var espera := 0.09 * k
		if espera <= 0.0:
			Efectos.numero(str(roundi(parte)), punto, Color(0.6, 0.85, 1.0))
		else:
			jugador.get_tree().create_timer(espera).timeout.connect(
					func() -> void: Efectos.numero(str(roundi(parte)), punto, Color(0.6, 0.85, 1.0)))


func _mostrar(h: Dictionary, pecho: Vector3, centro: Vector3, golpeados: Array) -> void:
	var bando: String = jugador.ficha.faccion
	var fx := String(h.get("fx", ""))
	var sonido := String(h.get("sonido", "%s_%s" % [fx, bando]))
	var efecto := String(h.get("efecto", "%s_%s" % [fx, bando]))
	Efectos.sonido(sonido, pecho)
	match fx:
		"disparo", "rafaga":
			if golpeados.is_empty():
				Efectos.fx.proyectil(efecto, pecho, centro + Vector3.UP * 0.8)
			for c in golpeados:
				Efectos.fx.proyectil(efecto, pecho, (c as Node3D).global_position + Vector3.UP * 0.8)
		"pulso":
			Efectos.efecto(efecto, centro + Vector3.UP * 0.2)
			var onda := String(h.get("efecto_onda", "onda_" + bando))
			for c in golpeados:
				Efectos.fx.proyectil(onda, pecho, (c as Node3D).global_position + Vector3.UP * 0.8)
		_:
			Efectos.efecto(efecto, jugador.global_position + Vector3.UP * 0.8)


func _avisar_impedimento(motivo: String) -> void:
	var textos := {"recarga": "Aún no está lista", "energia": "Falta energía", "objetivo": "Sin objetivo al alcance"}
	if textos.has(motivo):
		Efectos.numero(textos[motivo], jugador.global_position + Vector3.UP * 2.1, Color(0.7, 0.75, 0.85))
