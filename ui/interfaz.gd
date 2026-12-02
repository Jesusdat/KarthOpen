class_name Interfaz
extends Node
## Interfaz del jugador: abre el HUD, la elección de clase al empezar y la mochila (I),
## y maneja el ratón (libre con ventanas abiertas, capturado al jugar).
## Usa el tema y los colores de rareza de Karth.

const HUD := ["res://ui/hud.json", "res://ui/hud_objetivo.json", "res://ui/hud_habilidades.json",
		"res://ui/hud_interaccion.json", "res://ui/aviso.json", "res://ui/hud_ayuda.json"]
const ELEGIR_CLASE := "res://ui/elegir_clase.json"
const CLASES := "res://datos/clases.cfg"

@export var jugador: Jugador
## Clase con la que empieza sin preguntar (vacío = muestra la elección).
@export var clase_inicial := ""
@export var bando := "colonos"

var mochila: MochilaUI
var _ventana_abierta_antes := false


func _ready() -> void:
	_tema()
	for clave in ["objetivo", "aviso", "interaccion"]:
		UIBuilder.estado.fusionar(clave, {"visible": false, "texto": ""})
	for h in HUD:
		UIBuilder.abrir(h)
	mochila = MochilaUI.new(jugador)
	if clase_inicial != "":
		jugador.elegir_clase(clase_inicial)
	else:
		mostrar_elegir_clase()


func _unhandled_input(evento: InputEvent) -> void:
	if evento.is_action_pressed("mochila") and jugador.ficha.clase != "":
		mochila.alternar()
		_actualizar_raton()
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	# si una ventana se cerró (X, Esc), el ratón vuelve al juego
	var hay := UIBuilder.hay_ventanas() or UIBuilder.hay_modal()
	if not hay and _ventana_abierta_antes and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_ventana_abierta_antes = hay


func mostrar_elegir_clase() -> void:
	var lista := []
	var cfg := DatosCfg.archivo(CLASES)
	for id in cfg.get_sections():
		if String(cfg.get_value(id, "faction", "colonos")) != bando:
			continue
		var nombres: Array[String] = []
		for h in cfg.get_value(id, "abilities", []):
			nombres.append(String(DatosCfg.valor("res://datos/habilidades.cfg", String(h), "name", h)))
		lista.append({
			"id": id, "nombre": String(cfg.get_value(id, "name", id)),
			"desc": String(cfg.get_value(id, "desc", "")), "habilidades": " · ".join(nombres),
		})
	UIBuilder.estado.fusionar("clases", {"lista": lista, "bando": "Bando: %s" % bando.capitalize()})
	var v := UIBuilder.abrir(ELEGIR_CLASE)
	v.accion.connect(func(nombre: String, d: Dictionary) -> void:
		if nombre == "clase":
			jugador.elegir_clase(String(d.get("id", "")))
			v.cerrar()
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _actualizar_raton() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if (UIBuilder.hay_ventanas() or UIBuilder.hay_modal()) else Input.MOUSE_MODE_CAPTURED


func _tema() -> void:
	var rarezas := {}
	for i in Objetos.RAREZAS.size():
		rarezas[Objetos.RAREZAS[i]] = Objetos.COLORES_RAREZA[i]
	UIBuilder.aplicar_tema({
		"colores": {
			"fondo": Color(0.09, 0.08, 0.08, 0.92), "borde": Color(0.55, 0.32, 0.14),
			"texto": Color(0.93, 0.9, 0.86), "texto_tenue": Color(0.62, 0.6, 0.58),
			"acento": Color(0.88, 0.47, 0.16), "boton": Color(0.2, 0.17, 0.15),
			"boton_hover": Color(0.3, 0.24, 0.19), "ranura": Color(0.12, 0.1, 0.09),
			"barra_fondo": Color(0.15, 0.13, 0.12), "borde_ranura": Color(0.3, 0.2, 0.12),
			"lleno": Color(1, 0.45, 0.4), "mejora": Color(0.45, 1, 0.5),
		},
		"rarezas": rarezas,
	})
