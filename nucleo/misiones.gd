class_name Misiones
extends RefCounted
## La cadena de misiones de un bando (datos/misiones_<bando>.cfg, las mismas de Karth):
## una a la vez, en orden. Tipos: "kill" (matar `count` de `target`) y "collect"
## (llevar `count` de un objeto; se entregan al terminar).

signal cambio

var bando := "colonos"
var lista: Array[Dictionary] = []
var indice := 0
var aceptada := false
var progreso := 0                 # bajas en las misiones "kill"
var completadas: Array[String] = []


func cargar(nuevo_bando: String) -> void:
	bando = nuevo_bando
	lista.clear()
	var ruta := "res://datos/misiones_%s.cfg" % bando
	var cfg := DatosCfg.archivo(ruta)
	var secciones := cfg.get_sections()
	secciones.sort()
	for s in secciones:
		var m := {"id": s}
		for k in cfg.get_section_keys(s):
			m[k] = cfg.get_value(s, k)
		lista.append(m)
	indice = 0
	aceptada = false
	progreso = 0
	completadas.clear()


func actual() -> Dictionary:
	return lista[indice] if indice < lista.size() else {}


## ¿Se puede hacer en Karth Open? (la criatura existe o algún enemigo suelta el objeto)
func disponible(m: Dictionary) -> bool:
	if m.is_empty():
		return false
	var criaturas := DatosCfg.archivo("res://datos/criaturas.cfg")
	var objetivo := String(m.get("target", ""))
	if String(m.get("type", "")) == "kill":
		return criaturas.has_section(objetivo)
	for s in criaturas.get_sections():
		for par in criaturas.get_value(s, "botin", []):
			if String(par[0]) == objetivo:
				return true
	return false


func aceptar() -> void:
	if actual().is_empty():
		return
	aceptada = true
	progreso = 0
	cambio.emit()


## Una criatura murió: cuenta si es la de la misión.
func registrar_baja(tipo: String) -> void:
	var m := actual()
	if aceptada and String(m.get("type", "")) == "kill" and String(m.get("target", "")) == tipo:
		progreso = mini(progreso + 1, int(m.get("count", 1)))
		cambio.emit()


func avance(ficha: Ficha) -> int:
	var m := actual()
	if m.is_empty():
		return 0
	if String(m.get("type", "")) == "collect":
		return mini(ficha.cantidad(String(m.get("target", ""))), int(m.get("count", 1)))
	return progreso


func lista_para_entregar(ficha: Ficha) -> bool:
	return aceptada and avance(ficha) >= int(actual().get("count", 1))


## Texto corto para el HUD: "Plaga en las llanuras · 3/5 Nidal".
func resumen(ficha: Ficha) -> String:
	var m := actual()
	if m.is_empty() or not aceptada:
		return ""
	var objetivo := String(m.get("target", ""))
	if String(m.get("type", "")) == "kill":
		objetivo = String(DatosCfg.valor("res://datos/monstruos.cfg", objetivo, "name", objetivo))
	var listo := "  ✓ vuelve con %s" % DatosCfg.valor("res://datos/bandos.cfg", bando, "guia", "quien te la dio") if lista_para_entregar(ficha) else ""
	return "%s\n%d/%d %s%s" % [m.get("title", ""), avance(ficha), int(m.get("count", 1)), objetivo, listo]


## Entrega la misión: quita lo recolectado y pasa a la siguiente. Devuelve la misión entregada.
func entregar(ficha: Ficha) -> Dictionary:
	if not lista_para_entregar(ficha):
		return {}
	var m := actual()
	if String(m.get("type", "")) == "collect":
		ficha.quitar(String(m.get("target", "")), int(m.get("count", 1)))
	completadas.append(String(m["id"]))
	indice += 1
	aceptada = false
	progreso = 0
	cambio.emit()
	return m


func a_diccionario() -> Dictionary:
	return {"bando": bando, "indice": indice, "aceptada": aceptada, "progreso": progreso, "completadas": completadas.duplicate()}


func desde_diccionario(d: Dictionary) -> void:
	cargar(String(d.get("bando", bando)))
	indice = int(d.get("indice", 0))
	aceptada = bool(d.get("aceptada", false))
	progreso = int(d.get("progreso", 0))
	completadas.assign(d.get("completadas", []))
	cambio.emit()
