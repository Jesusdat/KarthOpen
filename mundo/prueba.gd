extends Node3D
## Región Colonia (la primera, hecha con el editor de terreno): terreno y props desde
## mundo/regiones/colonia/terreno.res, el jugador aparece en el nodo Inicio y las guaridas
## de Nidales están donde se pusieron en el editor. El HUD, la clase y la mochila los
## maneja el nodo Interfaz.

@onready var terreno: TerrenoKarth = $Terreno
@onready var jugador: Jugador = $Jugador


func _ready() -> void:
	Efectos.usar_mundo(self, jugador)
	var inicio := ($Inicio as Node3D).global_position
	jugador.colocar(Vector3(inicio.x, terreno.altura_en(inicio.x, inicio.z) + 0.5, inicio.z))
