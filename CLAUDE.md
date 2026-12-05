# Karth Open — reglas del proyecto

RPG de mundo abierto 3D en tercera persona (estilo Skyrim / Elden Ring / Crimson Desert)
con el lore de Cenizas de Karth. Un jugador, sin red. Godot 4.7.2, Forward+, Jolt.

## Relación con Cenizas de Karth
- Es un proyecto **aparte**. El repo `Jesusdat/cenizas-de-karth` se usa solo como base y
  **nunca se modifica** desde aquí: se lee y se copia lo que sirva.
- Copiado de Karth: `kit/` (UIBuilder, SFX, FX), `datos/` (tablas .cfg), `addons/editor_datos`,
  `nucleo/datos_juego.gd`, `fonts/`, `sounds/`, `music/`, `icons/`, `modelos/terreno/`
  (props de PropForge), `herramientas/blender/` (PropForge) y `modelos/colono.glb`.
- Lo de Karth que era por casillas (golpes, formas, habilidades, talentos, mapa de zonas)
  se rehace para tiempo real en 3D; los datos se reutilizan.

## Cómo se trabaja
- Claude hace los cambios directo en el repo (commit y push); el usuario prueba en Godot.
- Todo en español: nombres de archivos, variables, comentarios y textos.
- Números de juego en `datos/*.cfg` (se leen con `DatosCfg`), no en el código.
  Los textos en .cfg van entre comillas (`bioma="llanura"`).
- Interfaz con UIBuilder (JSON en `ui/`), enlazada a `UIBuilder.estado`.
- Controles en `datos/controles.cfg` (autoload `Controles`), no en el Mapa de entrada.
- Capas de física: 1 mundo, 2 jugador, 3 criaturas. El combate usa `Golpe.aplicar_en_area`
  y `recibir_golpe(golpe) -> String` (ver `combate/golpe.gd`).
- Personaje: `Ficha` (clase, inventario, equipo y cifras) dentro del `Jugador`; las habilidades
  de Karth se ejecutan con `Habilidades3D` (casillas → metros con `datos/progresion.cfg`).
- Cuerpo humano: el de MPFB2 (`modelos/humano/humano.glb`), hecho con
  `herramientas/blender/mpfb/exportar_humano.py` (formas en `formas_humano.json`). En Godot,
  Animaciones (en el exportador, `animaciones()`): quieto, caminar, correr, esquivar,
  recibir, golpe, golpe_pesado, apuntar, saltar y morir; con armas: quieto_dos, golpe_dos,
  disparar, quieto_rifle y disparar_rifle. `CuerpoHumano` lo viste con una receta del kit de apariencia de Karth (`kit/apariencia`,
  catálogo `datos/apariencia.cfg`). El creador es `ui/creador_personaje.gd`; la receta va en
  `Ficha.apariencia` y se guarda con la partida. Los NPC "humano" usan una receta al azar fija.
- Armas en la mano: cada arma de objetos.cfg tiene `modelo` = JSON de piezas en `modelos/armas/`
  (formato de `modelos/model_builder.gd`, +Y = hoja/cañón, origen = empuñadura). `CuerpoHumano.poner_arma`
  lo pega al hueso hand_r (`AGARRE`); los enemigos humanos usan la clave `arma` de criaturas.cfg.
  `agarre` del arma ("dos_manos", "pistola", "rifle"; vacío = una mano) cambia el agarre (`AGARRES`),
  la postura y el ataque: dos manos usa [ataque_dos_manos]; las de fuego disparan ([disparo_<agarre>],
  pesado = [disparo_cargado], que atraviesa) con `Jugador._disparar`.
- Interfaz del jugador (HUD, elegir clase, mochila, ratón) en el nodo `Interfaz` (`ui/interfaz.gd`).
- Partida (bando, créditos, Ecos, Sincronía, implantes, misiones, guardado en
  `user://karth_open_partida.json`) en el autoload `Partida`. La Sincronía usa la copia de
  `sincronia.gd` de Karth (`nucleo/sincronia_karth.gd`, clase `SincroniaKarth`).
- Guía del HUD (`nucleo/guia_mundo.gd`, `GuiaMundo.indicacion`): bajo la misión y el contrato dice
  hacia dónde ir ("» Nidal ↗ 120 m", o el arco a otra región, o a quién entregar).
- Mapa de la región con M (`ui/mapa.json` + componente "mapa_region" = `ui/mapa_region.gd`): terreno
  desde arriba, jugador, guaridas, NPC, arcos y los destinos de `GuiaMundo.destino`.
- Contratos repetibles de `datos/contratos.cfg` (`Contratos`, en `Partida.contratos`) en el NPC
  tablón; diario con J (`ui/diario.json`, `Interfaz.abrir_diario`).
- Misiones de `datos/misiones_<bando>.cfg` (`Misiones`); NPC de `datos/npcs.cfg` (`NPC`,
  roles intendente/medico/herrero/nodo) con diálogo en `ui/dialogo_ui.gd`.
- Criaturas: ataques "cuerpo" (por defecto), "area_objetivo", "nova", "barrido" e "invocar"
  (criaturas.cfg).
- Sonidos y efectos con el autoload `Efectos` (SfxBanco + FxBanco del kit, datos de Karth).
- Terreno propio (`mundo/terreno/terreno_karth.gd`), sin Terrain3D. Cada región guarda alturas,
  pintura (4 capas) y props en un `DatosRegion` (`mundo/regiones/<region>/terreno.res`).
  Se edita con el plugin `addons/editor_terreno` (pinceles en la vista 3D, deshacer por zona).
  `herramientas/regiones/crear_<region>.tscn` crea la primera versión de cada región (sobrescribe
  el .res: no correrlo si ya se retocó a mano).
- Regiones: cada una es una escena completa (`mundo/regiones/<region>/<region>.tscn`, script
  `Region`) con Terreno, Inicio, Jugador, Camara, Interfaz, guaridas, NPC, portales (`Portal`) y
  entradas (Marker3D del grupo "entradas"). Regiones: colonia (Colonos), ruinas, colmena (inicio de la
  Progenie) y santuario (inicio de los Antiguos). Arcos: colmena ↔ colonia ↔ ruinas ↔ santuario
  (la prueba 12 revisa que cada misión de cada bando tenga sus criaturas en alguna región alcanzable); `bandos.cfg` "region" dice dónde empieza cada bando, `Partida.nueva_en_region`). Viajar: `Partida.viajar(escena, entrada)` guarda todo
  en memoria y cambia de escena; el guardado recuerda la región ("escena").

## Pruebas
- `godot --headless res://pruebas/prueba_pasoN.tscn` para N = 1 (movimiento), 2 (combate) y
  3 (clases, habilidades, objetos, mochila, botín), 4 (terreno y pinceles del editor) y
  5 (menú, bando, misiones, NPC, Sincronía, criaturas nuevas, guardado) y 6 (creador de
  personajes con MPFB2), 7 (contratos y diario), 8 (segunda región y viajes), 9 (bando de la Progenie en La Colmena), 10 (animaciones del humano), 11 (bando de los Antiguos en el Santuario Velado) 
  12 (mundo conectado: arcos entre regiones y todas las misiones alcanzables), 13 (guía del HUD),
  14 (mapa de la región), 15 (armas en la mano) y 16 (armas de dos manos y de fuego) — deben terminar
  en "TODO BIEN".
  Redirigir la salida a un archivo (con `| head` se queda colgado por el búfer).
- Antes de subir: `godot --headless --import` sin errores y las pruebas en verde.

## Bandos
- Los tres bandos jugables: Colonos, Progenie ("enjambre") y Antiguos. Lo propio de cada bando sale de
  `bandos.cfg` (region, guia, bienvenida), `progresion.cfg` ([inicio_<bando>]), `apariencia.cfg`
  ([<bando>]) y el perfil de `SincroniaKarth` (`Partida.perfil()`, nombre de Sincronía y voz).
- Enemigos humanos (miliciano, francotirador, guardia, capitan, blindado, comandante) con modelo="humano" →
  `ModeloHumanoCriatura` (MPFB2).
