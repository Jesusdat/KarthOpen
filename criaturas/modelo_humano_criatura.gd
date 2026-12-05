class_name ModeloHumanoCriatura
extends Node3D
## Enemigos humanos (milicianos, francotiradores, guardias, el Capitán): el humano de MPFB2
## con una apariencia al azar, con la misma forma de usarse que ModeloPiezas
## (reproducir, congelar, destellar). "atacar" usa la animación "golpe".

const NOMBRES := {"atacar": "golpe", "caminar": "caminar", "quieto": "quieto", "morir": "morir", "recibir": "recibir"}

var cuerpo: CuerpoHumano
var agarre := ""             # del arma que lleva ("", "dos_manos", "pistola", "rifle")
var ataque := "cuerpo"       # tipo del ataque que prepara (lo pone la criatura)
var _anim: AnimationPlayer
var _actual := ""
var _destello: ShaderMaterial
var _fin_destello := 0.0


static func crear(receta := {}, bando := "colonos", escala := 1.0, arma := "") -> ModeloHumanoCriatura:
	var m := ModeloHumanoCriatura.new()
	m.cuerpo = CuerpoHumano.crear(receta, bando)
	m.add_child(m.cuerpo)
	if arma != "":
		m.agarre = String(DatosCfg.valor("res://datos/objetos.cfg", arma, "agarre", ""))
		m.cuerpo.ready.connect(func() -> void: m.cuerpo.poner_arma(String(DatosCfg.valor("res://datos/objetos.cfg", arma, "modelo", "")), m.agarre))
	m.scale = Vector3.ONE * escala
	return m


func _ready() -> void:
	_anim = cuerpo.animacion()


func reproducir(nombre: String, velocidad := 1.0, reiniciar := false) -> void:
	if _anim == null:
		return
	var a := _segun_arma(String(NOMBRES.get(nombre, nombre)))
	if a == "caminar" and velocidad >= 1.2 and _anim.has_animation("correr"):
		a = "correr"                 # persiguiendo: corre
		velocidad *= 0.75
	if not _anim.has_animation(a):
		return
	_anim.speed_scale = maxf(velocidad, 0.01)
	if a != _actual or reiniciar or not _anim.is_playing():
		_actual = a
		_anim.play(a, 0.12)
		if reiniciar:
			_anim.seek(0.0, true)


## Se queda quieto en un punto de la animación (0..1): el aviso antes de atacar.
func congelar(nombre: String, t: float) -> void:
	if _anim == null:
		return
	var a := _segun_arma(String(NOMBRES.get(nombre, nombre)))
	if not _anim.has_animation(a):
		return
	if _actual != a:
		_actual = a
		_anim.play(a)
	_anim.pause()
	_anim.seek(_anim.get_animation(a).length * clampf(t, 0.0, 1.0) * 0.45, true)


## Con armas de fuego, los ataques a distancia disparan; con dos manos, estocada; y la postura cambia.
func _segun_arma(a: String) -> String:
	var otra := a
	if a == "golpe":
		if agarre in ["pistola", "rifle"] and ataque != "cuerpo":
			otra = "disparar_rifle" if agarre == "rifle" else "disparar"
		elif agarre == "dos_manos":
			otra = "golpe_dos"
	elif a == "quieto" and agarre in ["dos_manos", "rifle"]:
		otra = "quieto_dos" if agarre == "dos_manos" else "quieto_rifle"
	return otra if _anim and _anim.has_animation(otra) else a


## ¿Tiene esta animación? (para que la criatura elija cómo morir)
func tiene(nombre: String) -> bool:
	return _anim != null and _anim.has_animation(String(NOMBRES.get(nombre, nombre)))


func destellar(segundos := 0.1) -> void:
	if _destello == null:
		_destello = ShaderMaterial.new()
		var s := Shader.new()
		s.code = "shader_type spatial;\nrender_mode unshaded, blend_add;\nvoid fragment() { ALBEDO = vec3(0.9, 0.85, 0.8); ALPHA = 0.7; }"
		_destello.shader = s
	for mi in find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_overlay = _destello
	_fin_destello = segundos


func _process(delta: float) -> void:
	if _fin_destello > 0.0:
		_fin_destello -= delta
		if _fin_destello <= 0.0:
			for mi in find_children("*", "MeshInstance3D", true, false):
				(mi as MeshInstance3D).material_overlay = null
