class_name Contratos
extends RefCounted
## Tablón de contratos (datos/contratos.cfg, los mismos de Karth): encargos repetibles,
## uno a la vez, aparte de la cadena de misiones. Solo se ofrecen los que se pueden hacer
## en Karth Open (la criatura existe o algún enemigo suelta el objeto).

signal cambio

const DATOS := "res://datos/contratos.cfg"

var activo := ""                  # id del contrato tomado ("" = ninguno)
var progreso := 0
var cumplidos := 0


func datos(id: String) -> Dictionary:
	var d := DatosCfg.seccion(DATOS, id)
	if not d.is_empty():
		d["id"] = id
	return d


## Contratos que se pueden tomar (sin el activo).
func disponibles(misiones: Misiones) -> Array:
	var lista := []
	var cfg := DatosCfg.archivo(DATOS)
	var secciones := cfg.get_sections()
	secciones.sort()
	for id in secciones:
		var d := datos(id)
		if id != activo and misiones.disponible(d):
			lista.append(d)
	return lista


func actual() -> Dictionary:
	return datos(activo) if activo != "" else {}


func tomar(id: String) -> void:
	activo = id
	progreso = 0
	cambio.emit()


func abandonar() -> void:
	activo = ""
	progreso = 0
	cambio.emit()


func registrar_baja(tipo: String) -> void:
	var c := actual()
	if not c.is_empty() and String(c.get("type", "")) == "kill" and String(c.get("target", "")) == tipo:
		progreso = mini(progreso + 1, int(c.get("count", 1)))
		cambio.emit()


func avance(ficha: Ficha) -> int:
	var c := actual()
	if c.is_empty():
		return 0
	if String(c.get("type", "")) == "collect":
		return mini(ficha.cantidad(String(c.get("target", ""))), int(c.get("count", 1)))
	return progreso


func listo(ficha: Ficha) -> bool:
	var c := actual()
	return not c.is_empty() and avance(ficha) >= int(c.get("count", 1))


func resumen(ficha: Ficha) -> String:
	var c := actual()
	if c.is_empty():
		return ""
	var objetivo := String(c.get("target", ""))
	if String(c.get("type", "")) == "kill":
		objetivo = String(DatosCfg.valor("res://datos/monstruos.cfg", objetivo, "name", objetivo))
	return "Contrato: %s\n%d/%d %s%s" % [c.get("title", ""), avance(ficha), int(c.get("count", 1)), objetivo,
			"  ✓ cóbralo en el tablón" if listo(ficha) else ""]


## Cobra el contrato: quita lo recolectado. Devuelve el contrato cobrado.
func cobrar(ficha: Ficha) -> Dictionary:
	if not listo(ficha):
		return {}
	var c := actual()
	if String(c.get("type", "")) == "collect":
		ficha.quitar(String(c.get("target", "")), int(c.get("count", 1)))
	cumplidos += 1
	activo = ""
	progreso = 0
	cambio.emit()
	return c


func a_diccionario() -> Dictionary:
	return {"activo": activo, "progreso": progreso, "cumplidos": cumplidos}


func desde_diccionario(d: Dictionary) -> void:
	activo = String(d.get("activo", ""))
	progreso = int(d.get("progreso", 0))
	cumplidos = int(d.get("cumplidos", 0))
	cambio.emit()
