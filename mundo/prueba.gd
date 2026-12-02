extends Node3D
## Escena de prueba: terreno propio, props de PropForge, el jugador en tercera persona
## y guaridas de Nidales para probar el combate. El HUD, la clase y la mochila los
## maneja el nodo Interfaz.

@onready var terreno: TerrenoKarth = $Terreno
@onready var jugador: Jugador = $Jugador


func _ready() -> void:
	Efectos.usar_mundo(self, jugador)
	jugador.colocar(terreno.centro() + Vector3.UP * 0.5)
	# Las guaridas se colocan relativas al punto de inicio (centro del llano).
	var c := terreno.centro()
	for g in get_tree().get_nodes_in_group("guaridas_prueba"):
		var gu := g as Guarida
		gu.global_position = Vector3(c.x + gu.position.x, c.y, c.z + gu.position.z)
