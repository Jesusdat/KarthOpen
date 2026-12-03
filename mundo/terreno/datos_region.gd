@tool
class_name DatosRegion
extends Resource
## Todo lo que el editor de terreno guarda de una región, en un solo archivo .res:
## las alturas, la pintura de capas (una imagen RGBA: cada canal es una capa) y los props.

## Casillas por lado (las alturas tienen (lado + 1)² valores, 1 m entre cada uno).
@export var lado := 512
@export var tamano_bloque := 64
## Alturas en metros, fila por fila (z), (lado + 1)² valores.
@export var alturas := PackedFloat32Array()
## Pintura: (lado + 1)² píxeles RGBA8; R, G, B y A son el peso de cada capa (datos/terreno.cfg [capas]).
@export var pintura: Image
## Props colocados: [{"m": ruta .glb, "x", "z", "r": giro (rad), "e": escala}]. La altura sale del terreno.
@export var props: Array[Dictionary] = []


func indice(x: int, z: int) -> int:
	return z * (lado + 1) + x


func copia() -> DatosRegion:
	var d := DatosRegion.new()
	d.lado = lado
	d.tamano_bloque = tamano_bloque
	d.alturas = alturas.duplicate()
	d.pintura = pintura.duplicate() if pintura else null
	d.props = props.duplicate(true)
	return d
