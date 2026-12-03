class_name DialogoUI
extends RefCounted
## Diálogo con un NPC (ui/dialogo.json). Cada rol arma sus opciones:
##   intendente: misiones del bando (escuchar, aceptar, entregar) y tienda
##   medico: curarte pagando · herrero: vender lo que te sobra
##   nodo: Nodo de Custodia (implantes con Ecos, purgar, Sincronía)

const RUTA := "res://ui/dialogo.json"

var jugador: Jugador
var npc: NPC
var _acciones := {}          # id de opción -> Callable
var _vista: Control


func _init(j: Jugador) -> void:
	jugador = j


func abierto() -> bool:
	return UIBuilder.obtener(RUTA) != null


func abrir(n: NPC) -> void:
	npc = n
	var texto := n.saludo()
	if n.rol == "tablon":
		texto = "Encargos de la colonia, clavados con lo que haya a la mano. Uno a la vez."
	elif n.rol == "nodo":
		var nodo := String(n.datos.get("nodo", "nodo"))
		texto = SincroniaKarth.NODOS.get(nodo, SincroniaKarth.NODOS["nodo"])["saludo"][Partida.umbral()]
	elif n.rol == "medico" and Partida.umbral() > 0 and SincroniaKarth.MEDICO_DICE[Partida.umbral()] != "" and randf() < 0.5:
		texto = SincroniaKarth.MEDICO_DICE[Partida.umbral()]
	elif n.rol == "herrero" and SincroniaKarth.HERRERO_DICE[Partida.umbral()] != "" and randf() < 0.5:
		texto = SincroniaKarth.HERRERO_DICE[Partida.umbral()]
	_principal(texto)
	if not abierto():
		_vista = UIBuilder.abrir(RUTA)
		_vista.accion.connect(_al_accionar)


func cerrar() -> void:
	var v := UIBuilder.obtener(RUTA)
	if v:
		v.cerrar()


# ================================================================ pantallas

func _principal(texto: String) -> void:
	var ops := []
	match npc.rol:
		"intendente": ops = _ops_intendente()
		"medico": ops = _ops_medico()
		"herrero": ops = _ops_herrero()
		"tablon": ops = _ops_tablon()
		"nodo":
			ops = _ops_nodo()
			texto += "\n\n" + _estado_nodo()
	ops.append(["Adiós", cerrar])
	_mostrar(texto, ops)


func _mostrar(texto: String, ops: Array) -> void:
	_acciones.clear()
	var lista := []
	for i in ops.size():
		var id := "o%d" % i
		_acciones[id] = ops[i][1]
		lista.append({"id": id, "texto": ops[i][0]})
	UIBuilder.estado.fusionar("dialogo", {
		"nombre": npc.nombre, "texto": texto, "opciones": lista,
		"creditos": "%d créditos · %d Ecos" % [Partida.creditos, Partida.ecos],
	})


func _al_accionar(nombre: String, d: Dictionary) -> void:
	if nombre != "opcion":
		return
	var c: Callable = _acciones.get(String(d.get("id", "")), Callable())
	if c.is_valid():
		c.call()


func _volver(texto := "") -> void:
	_principal(texto if texto != "" else npc.saludo())


# ================================================================ Intendente

func _ops_intendente() -> Array:
	var ops := []
	var mis := Partida.misiones
	var m := mis.actual()
	if not m.is_empty() and mis.disponible(m):
		if not mis.aceptada:
			ops.append(["Orden nueva: %s" % m.get("title", ""), _escuchar_mision])
		elif mis.lista_para_entregar(jugador.ficha):
			ops.append(["Entregar: %s" % m.get("title", ""), _entregar_mision])
		else:
			ops.append(["Sobre la orden: %s" % m.get("title", ""), func() -> void:
				_mostrar("%s\n\nLlevas %d de %d." % [m.get("text", ""), mis.avance(jugador.ficha), int(m.get("count", 1))],
						[["Volver", _volver]])])
	elif not m.is_empty():
		ops.append(["¿Hay más trabajo?", func() -> void:
			_mostrar("La siguiente orden te llevaría lejos de la colonia, a tierras que todavía no hemos podido explorar. Por ahora, mantén las Llanuras limpias.", [["Volver", _volver]])])
	ops.append(["Tienda", _tienda])
	return ops


func _escuchar_mision() -> void:
	var m := Partida.misiones.actual()
	var premio := "Paga: %d créditos y %d Ecos" % [int(m.get("reward_cr", 0)), int(ceil(int(m.get("reward_xp", 0)) * SincroniaKarth.ECOS_POR_XP))]
	if m.has("reward_item"):
		premio += " y %s" % m["reward_item"]
	_mostrar("%s\n\n%s" % [m.get("text", ""), premio], [
		["Acepto", func() -> void:
			Partida.misiones.aceptar()
			_volver("Bien. Vuelve cuando esté hecho.")],
		["Ahora no", _volver],
	])


func _entregar_mision() -> void:
	var m := Partida.entregar_mision()
	if m.is_empty():
		_volver()
		return
	UIBuilder.notificar("Misión cumplida: %s" % m.get("title", ""), {"color": Color(0.95, 0.75, 0.3)})
	_volver(String(m.get("done_text", "Buen trabajo.")))


func _tienda() -> void:
	var ops := []
	var cfg := DatosCfg.archivo(Objetos.DATOS)
	for item in cfg.get_sections():
		var d := Objetos.datos(item)
		if not d.has("buy") or d.has("rango") or not Objetos.puede_usar(item, Partida.bando) or d.has("oculta"):
			continue
		var precio := int(d["buy"])
		ops.append(["Comprar %s — %d cr  (%s)" % [item, precio, Objetos.describir(item)], func() -> void: _comprar(item, precio)])
	ops.append(["Volver", _volver])
	_mostrar("Esto es lo que hay. No fío.  (Tienes %d créditos)" % Partida.creditos, ops)


func _comprar(item: String, precio: int) -> void:
	if Partida.creditos < precio:
		UIBuilder.notificar("Te faltan créditos", {"color": Color(1, 0.45, 0.4)})
	elif jugador.ficha.agregar(item, 1):
		Partida.ganar_creditos(-precio)
	_tienda()


# ================================================================ Médico

func costo_curar() -> int:
	var falta := jugador.vida_max - jugador.vida
	var por_vida := float(npc.datos.get("precio_por_vida", 0.5))
	return int(ceil(falta * por_vida * float(SincroniaKarth.MULT_MEDICO[Partida.umbral()])))


func _ops_medico() -> Array:
	if Partida.medico_no_cura():
		return [["Curarme", func() -> void: _volver("Eso que llevas dentro ya no me deja curarte. Lo siento.")]]
	if jugador.vida >= jugador.vida_max - 0.5:
		return [["Curarme", func() -> void: _volver("Estás entero. Vuelve cuando sangres.")]]
	var costo := costo_curar()
	return [["Curarme (%d cr)" % costo, func() -> void:
		if Partida.creditos < costo:
			_volver("Sin créditos no hay vendas.")
			return
		Partida.ganar_creditos(-costo)
		jugador.curar(jugador.vida_max)
		_volver("Listo. Intenta que no te muerdan tanto.")]]


# ================================================================ Herrero

func _ops_herrero() -> Array:
	return [["Vender lo que me sobra", _vender]]


func _vender() -> void:
	var ops := []
	var f := jugador.ficha
	var total := 0
	for item in Objetos.ordenar(f.inventario.keys(), "tipo"):
		var precio := int(Objetos.datos(item).get("sell", 0))
		if precio <= 0:
			continue
		var n := f.cantidad(item)
		ops.append(["Vender %s ×%d — %d cr c/u" % [item, n, precio], func() -> void:
			if f.quitar(item, 1):
				Partida.ganar_creditos(precio)
			_vender()])
		if Objetos.categoria(item) == "material":
			total += precio * n
	if total > 0:
		ops.push_front(["Vender todos los materiales (+%d cr)" % total, func() -> void:
			for item in f.inventario.keys():
				if Objetos.categoria(item) == "material":
					var n := f.cantidad(item)
					var precio := int(Objetos.datos(item).get("sell", 0))
					if precio > 0 and f.quitar(item, n):
						Partida.ganar_creditos(precio * n)
			_vender()])
	ops.append(["Volver", _volver])
	_mostrar("A ver qué traes.  (Tienes %d créditos)" % Partida.creditos, ops)


# ================================================================ Nodo de Custodia

func _estado_nodo() -> String:
	return "Ecos: %d · Nivel de Eco %d · Implantes %d/%d\n%s %d — %s. %s" % [
		Partida.ecos, Partida.nivel(), Partida.implantes.size(), Partida.espacios(),
		Partida.nombre_sincronia(), Partida.sincronia, Partida.nombre_umbral(),
		Partida.perfil().get("sensacion", SincroniaKarth.SENSACION)[Partida.umbral()]]


func _ops_nodo() -> Array:
	var ops := []
	var nodo := String(npc.datos.get("nodo", "nodo"))
	for id in Partida.ofertas(nodo):
		var m: Dictionary = SincroniaKarth.MEJORAS[id]
		ops.append(["Implantar %s — %s  (%d Ecos, +%d Sincronía)" % [m["nombre"], m["texto"], int(m["ecos"]), int(m.get("sinc", 0))],
				func() -> void:
					var error := Partida.implantar(id)
					_volver(error if error != "" else String(SincroniaKarth.COMPRA[Partida.umbral()]))])
	for id in Partida.implantes:
		var m: Dictionary = SincroniaKarth.MEJORAS[id]
		ops.append(["Purgar %s (%d cr)" % [m["nombre"], Partida.costo_purga()], func() -> void:
			var error := Partida.purgar(id)
			_volver(error if error != "" else String(SincroniaKarth.SUSURRO_BAJA[Partida.umbral()]))])
	return ops


# ================================================================ Tablón de contratos

func _ops_tablon() -> Array:
	var ops := []
	var con := Partida.contratos
	var f := jugador.ficha
	var c := con.actual()
	if not c.is_empty():
		if con.listo(f):
			ops.append(["Cobrar: %s (+%d cr)" % [c.get("title", ""), int(c.get("reward_cr", 0))], func() -> void:
				var hecho := Partida.cobrar_contrato()
				UIBuilder.notificar("Contrato cumplido: %s" % hecho.get("title", ""), {"color": Color(0.95, 0.75, 0.3)})
				_volver("Pagado. Siempre hay más trabajo.")])
		else:
			ops.append(["Mi contrato: %s (%d/%d)" % [c.get("title", ""), con.avance(f), int(c.get("count", 1))], func() -> void:
				_mostrar("%s\n\n%s · Llevas %d de %d." % [c.get("text", ""), c.get("region", ""), con.avance(f), int(c.get("count", 1))],
						[["Volver", _volver]])])
		ops.append(["Abandonar el contrato", func() -> void:
			con.abandonar()
			_volver("Otro lo tomará.")])
		return ops
	for d in con.disponibles(Partida.misiones):
		var premio := "%d cr, %d Ecos" % [int(d.get("reward_cr", 0)), int(ceil(int(d.get("reward_xp", 0)) * SincroniaKarth.ECOS_POR_XP))]
		ops.append(["%s — %s  (%s)" % [d.get("title", ""), d.get("region", ""), premio], func() -> void:
			_mostrar("%s\n\nNiveles %s · Paga %s" % [d.get("text", ""), d.get("levels", "?"), premio], [
				["Tomar el contrato", func() -> void:
					con.tomar(String(d["id"]))
					_volver("Contrato tomado. El tablón no espera para siempre.")],
				["Volver", _volver]])])
	return ops
