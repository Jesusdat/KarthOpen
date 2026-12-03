class_name Region
extends Node3D
## Una región del mundo (Colonia, Ruinas profundas…): terreno y props desde su archivo de
## región, guaridas, NPC, portales a otras regiones y entradas (Marker3D del grupo
## "entradas"). Si llegas viajando, apareces en la entrada del portal que usaste; si no, en
## el nodo Inicio. El HUD, la clase y la mochila los maneja el nodo Interfaz.

@export var nombre := "Colonia"

@onready var terreno: TerrenoKarth = $Terreno
@onready var jugador: Jugador = $Jugador


func _ready() -> void:
	Efectos.usar_mundo(self, jugador)
	Partida.region_escena = scene_file_path
	Partida.region_nombre = nombre
	if Partida.hay_viaje():
		Partida.terminar_viaje(jugador)
	else:
		var inicio := ($Inicio as Node3D).global_position
		jugador.colocar(Vector3(inicio.x, terreno.altura_en(inicio.x, inicio.z) + 0.5, inicio.z))
