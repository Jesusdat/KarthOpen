class_name Interfaz
extends Node
## Interfaz del jugador: menú principal (continuar / nueva partida), elegir bando y clase,
## HUD, mochila (I), diálogos con NPC, pausa (Esc) y el ratón (libre con ventanas
## abiertas, capturado al jugar). Usa el tema y los colores de rareza de Karth.

const HUD := ["res://ui/hud.json", "res://ui/hud_objetivo.json", "res://ui/hud_habilidades.json",
		"res://ui/hud_interaccion.json", "res://ui/aviso.json", "res://ui/hud_ayuda.json",
		"res://ui/hud_mision.json", "res://ui/hud_voz.json"]
const MENU := "res://ui/menu_principal.json"
const ELEGIR_BANDO := "res://ui/elegir_bando.json"
const ELEGIR_CLASE := "res://ui/elegir_clase.json"
const PAUSA := "res://ui/pausa.json"
const DIARIO := "res://ui/diario.json"
const MAPA := "res://ui/mapa.json"
const CLASES := "res://datos/clases.cfg"
const BANDOS := "res://datos/bandos.cfg"

@export var jugador: Jugador
## Clase con la que empieza sin menú (vacío = muestra el menú principal).
@export var clase_inicial := ""

var mochila: MochilaUI
var dialogo: DialogoUI
var bando := "colonos"
var _ventana_abierta_antes := false
var _t_voz := 0.0
var _t_guia := 0.0
var _guia: Array = []


func _ready() -> void:
	add_to_group("interfaz")
	process_mode = Node.PROCESS_MODE_ALWAYS
	_tema()
	for clave in ["objetivo", "aviso", "interaccion", "mision", "voz"]:
		UIBuilder.estado.fusionar(clave, {"visible": false, "texto": ""})
	for h in HUD:
		UIBuilder.abrir(h)
	mochila = MochilaUI.new(jugador)
	dialogo = DialogoUI.new(jugador)
	Partida.usar_jugador(jugador)
	Partida.cambio.connect(_publicar_partida)
	Partida.voz.connect(mostrar_voz)
	jugador.ficha.cambio.connect(_publicar_partida)
	_publicar_partida()
	var pendiente := Partida.tomar_nueva_pendiente()
	if pendiente != "":
		bando = pendiente                                # partida nueva que empieza en esta región
		Partida.nueva(bando)
		mostrar_elegir_clase()
	elif Partida.hay_viaje():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED     # llega de otra región: la región lo coloca
	elif clase_inicial != "":
		Partida.nueva(bando)
		jugador.elegir_clase(clase_inicial)
	else:
		mostrar_menu()


func _unhandled_input(evento: InputEvent) -> void:
	if evento.is_action_pressed("mochila") and jugador.ficha.clase != "" and not get_tree().paused:
		if not dialogo.abierto():
			mochila.alternar()
			_actualizar_raton()
		get_viewport().set_input_as_handled()
	elif evento.is_action_pressed("mapa") and jugador.ficha.clase != "" and not get_tree().paused:
		if UIBuilder.obtener(MAPA):
			UIBuilder.obtener(MAPA).cerrar()
		elif not dialogo.abierto():
			abrir_mapa()
		_actualizar_raton()
		get_viewport().set_input_as_handled()
	elif evento.is_action_pressed("diario") and jugador.ficha.clase != "" and not get_tree().paused:
		if UIBuilder.obtener(DIARIO):
			UIBuilder.obtener(DIARIO).cerrar()
		elif not dialogo.abierto():
			abrir_diario()
		_actualizar_raton()
		get_viewport().set_input_as_handled()
	elif evento.is_action_pressed("soltar_raton"):
		# Esc: si no hay ventanas (UIBuilder ya cerró la de arriba), pausa
		if UIBuilder.obtener(PAUSA):
			reanudar()
		elif not UIBuilder.hay_ventanas() and not UIBuilder.hay_modal() and jugador.ficha.clase != "":
			pausar()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	# si una ventana se cerró (X, Esc), el ratón vuelve al juego
	var hay := Interfaz.ventana_abierta(get_tree())
	if hay and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and get_tree().get_node_count_in_group("ventana_juego") > 0:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if not hay and _ventana_abierta_antes and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_ventana_abierta_antes = hay
	if _t_voz > 0.0:
		_t_voz -= delta
		if _t_voz <= 0.0:
			UIBuilder.estado.fusionar("voz", {"visible": false})
	var partes: Array[String] = []
	_t_guia -= delta
	if _t_guia <= 0.0:
		_t_guia = 0.4
		_guia = [_indicar("mision"), _indicar("contrato")]
	var resumenes := [Partida.misiones.resumen(jugador.ficha), Partida.contratos.resumen(jugador.ficha)]
	for i in resumenes.size():
		if resumenes[i] != "":
			partes.append(resumenes[i] + ("\n» " + _guia[i] if _guia.size() > i and _guia[i] != "" else ""))
	var resumen := "\n\n".join(partes)
	UIBuilder.estado.fusionar("mision", {"visible": resumen != "", "texto": resumen})


# ================================================================ menú y partida nueva

func mostrar_menu() -> void:
	UIBuilder.cerrar_todo()
	var hay := Partida.hay_guardado()
	var texto := ""
	if hay:
		var d := Partida.leer_guardado()
		var f: Dictionary = d.get("ficha", {})
		texto = "%s · %s" % [String(DatosCfg.valor(CLASES, String(f.get("clase", "")), "name", "")), String(d.get("fecha", "")).replace("T", " ")]
	UIBuilder.estado.fusionar("menu", {"hay_partida": hay, "partida": texto})
	var v := UIBuilder.abrir(MENU)
	v.accion.connect(_al_menu.bind(v))
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _al_menu(nombre: String, _d: Dictionary, v: Control) -> void:
	match nombre:
		"continuar":
			if Partida.cargar():
				v.cerrar()
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		"nueva":
			v.cerrar()
			mostrar_elegir_bando()
		"salir":
			get_tree().quit()


func mostrar_elegir_bando() -> void:
	var lista := []
	var cfg := DatosCfg.archivo(BANDOS)
	for id in cfg.get_sections():
		var abierto := bool(cfg.get_value(id, "disponible", false))
		lista.append({
			"id": id, "nombre": String(cfg.get_value(id, "nombre", id)), "desc": String(cfg.get_value(id, "desc", "")),
			"cerrado": not abierto, "boton": "Elegir" if abierto else "Próximamente",
			"nota": "" if abierto else "Su región todavía no existe en Karth Open.",
		})
	UIBuilder.estado.fusionar("bandos", {"lista": lista})
	var v := UIBuilder.abrir(ELEGIR_BANDO)
	v.accion.connect(func(nombre: String, d: Dictionary) -> void:
		if nombre == "bando":
			v.cerrar()
			nueva_partida(String(d.get("id", "colonos")))
		elif nombre == "volver":
			v.cerrar()
			mostrar_menu())
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## Empieza una partida del bando: después pide la clase. Si el bando empieza en otra región,
## primero viaja allá.
func nueva_partida(id_bando: String) -> void:
	bando = id_bando
	var region := String(DatosCfg.valor(BANDOS, bando, "region", ""))
	if region != "" and Partida.region_escena != "" and region != Partida.region_escena and ResourceLoader.exists(region):
		Partida.nueva_en_region(bando, region)
		return
	Partida.nueva(bando)
	mostrar_elegir_clase()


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
	UIBuilder.estado.fusionar("clases", {"lista": lista, "bando": "Bando: %s" % String(DatosCfg.valor(BANDOS, bando, "nombre", bando))})
	var v := UIBuilder.abrir(ELEGIR_CLASE)
	v.accion.connect(func(nombre: String, d: Dictionary) -> void:
		if nombre == "clase":
			jugador.elegir_clase(String(d.get("id", "")))
			Partida.usar_jugador(jugador)
			v.cerrar()
			mostrar_creador())
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## Crear personaje (después de la clase): al aceptar empieza el juego.
func mostrar_creador() -> CreadorPersonaje:
	var c := CreadorPersonaje.abrir(self, jugador, jugador.ficha.apariencia)
	c.aceptado.connect(func(receta: Dictionary) -> void:
		jugador.aplicar_apariencia(receta)
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		mostrar_voz(String(Partida.dato_bando("bienvenida", ""))))
	c.cancelado.connect(mostrar_elegir_clase)
	return c


# ================================================================ pausa

func pausar() -> void:
	get_tree().paused = true
	UIBuilder.estado.fusionar("pausa", {
		"sin_partida": not Partida.hay_guardado(),
		"resumen": "%s · Nivel de Eco %d · %d créditos" % [jugador.ficha.nombre_clase(), Partida.nivel(), Partida.creditos],
	})
	var v := UIBuilder.abrir(PAUSA)
	v.accion.connect(_al_pausa)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _al_pausa(nombre: String, _d: Dictionary) -> void:
	match nombre:
		"continuar":
			reanudar()
		"guardar":
			Partida.guardar()
			UIBuilder.estado.fusionar("pausa", {"sin_partida": false})
		"cargar":
			reanudar()
			Partida.cargar()
		"salir":
			Partida.guardar()
			get_tree().quit()


func reanudar() -> void:
	var v := UIBuilder.obtener(PAUSA)
	if v:
		v.cerrar()
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


# ================================================================ diario

## Diario (J): misión actual, contrato, historia (misiones cumplidas) y lo que dijo Custodia.
func abrir_mapa() -> void:
	UIBuilder.registrar_componente("mapa_region", func(_spec, _ctx): return MapaRegion.new(), {})
	UIBuilder.estado.poner("mapa.region", Partida.region_nombre.to_upper())
	UIBuilder.abrir(MAPA)


func abrir_diario() -> void:
	var f := jugador.ficha
	var mis := Partida.misiones
	var m := mis.actual()
	var d := {"historia": [], "voces": []}
	if m.is_empty():
		d.merge({"mision_titulo": "Sin órdenes", "mision_texto": "No quedan misiones por ahora.", "mision_avance": ""}, true)
	elif not mis.aceptada:
		d.merge({"mision_titulo": "Sin misión aceptada", "mision_texto": "Habla con %s." % Partida.dato_bando("guia", "el Intendente"), "mision_avance": ""}, true)
	else:
		d.merge({"mision_titulo": String(m.get("title", "")), "mision_texto": String(m.get("text", "")),
				"mision_avance": "Llevas %d de %d%s" % [mis.avance(f), int(m.get("count", 1)), " · vuelve con %s" % Partida.dato_bando("guia", "el Intendente") if mis.lista_para_entregar(f) else ""]}, true)
	var c := Partida.contratos.actual()
	if c.is_empty():
		d.merge({"contrato_titulo": "Sin contrato", "contrato_texto": "El tablón de la colonia tiene encargos que se pueden repetir.", "contrato_avance": "Contratos cumplidos: %d" % Partida.contratos.cumplidos}, true)
	else:
		d.merge({"contrato_titulo": String(c.get("title", "")), "contrato_texto": "%s\n%s" % [c.get("text", ""), c.get("region", "")],
				"contrato_avance": "Llevas %d de %d" % [Partida.contratos.avance(f), int(c.get("count", 1))]}, true)
	for id in mis.completadas:
		for x in mis.lista:
			if x["id"] == id:
				d["historia"].push_front({"titulo": String(x.get("title", "")), "texto": String(x.get("done_text", ""))})
	for v in Partida.voces:
		d["voces"].push_front({"texto": v})
	if UIBuilder.estado.leer("diario.pestana") == null:
		d["pestana"] = 0
	UIBuilder.estado.fusionar("diario", d)
	UIBuilder.abrir(DIARIO)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


# ================================================================ diálogos y voz

func abrir_dialogo(npc: NPC) -> void:
	if mochila.abierta():
		mochila.alternar()
	dialogo.abrir(npc)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## Custodia habla: una caja arriba durante unos segundos.
func mostrar_voz(texto: String) -> void:
	if texto == "":
		return
	UIBuilder.estado.fusionar("voz", {"visible": true, "texto": texto, "quien": Partida.nombre_voz()})
	_t_voz = clampf(texto.length() * 0.06, 4.0, 12.0)


## Hacia dónde ir (GuiaMundo) para la misión y el contrato.
func _indicar(de: String) -> String:
	if jugador.camara == null:
		return ""
	for o in GuiaMundo.objetivos_actuales(jugador.ficha):
		if o["de"] == de:
			return GuiaMundo.indicacion(get_tree(), jugador, jugador.camara.base_plana(), o)
	return ""


func _publicar_partida() -> void:
	UIBuilder.estado.fusionar("partida", {
		"linea": "%d cr · %d Ecos · Eco %d · %s %d (%s)" % [Partida.creditos, Partida.ecos, Partida.nivel(),
				Partida.nombre_sincronia(), Partida.sincronia, Partida.nombre_umbral()],
	})


## ¿Hay alguna ventana (de UIBuilder o propia, como el creador) que necesite el ratón libre?
static func ventana_abierta(arbol: SceneTree) -> bool:
	return UIBuilder.hay_ventanas() or UIBuilder.hay_modal() or arbol.get_node_count_in_group("ventana_juego") > 0


func _actualizar_raton() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Interfaz.ventana_abierta(get_tree()) else Input.MOUSE_MODE_CAPTURED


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
