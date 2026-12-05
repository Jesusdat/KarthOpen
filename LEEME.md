# Karth Open

Karth en mundo abierto 3D: tercera persona, combate de acción y exploración libre,
con el lore, los datos y las herramientas de Cenizas de Karth. Godot 4.7.2.

## Abrir y probar
1. Abre la carpeta en Godot 4.7.2 (la primera vez importa los recursos; tarda un poco).
2. F5 abre la Colonia (`mundo/regiones/colonia/colonia.tscn`): menú principal (Continuar / Nueva partida) → bando → clase →
   crear personaje.

| Control | Acción |
|---|---|
| WASD / stick izquierdo | Moverse (relativo a la cámara) |
| Ratón / stick derecho | Girar la cámara |
| Shift | Correr (gasta estamina) |
| Espacio | Saltar |
| Ctrl o C | Esquivar (sin dirección = paso atrás) |
| Clic izquierdo | Ataque ligero (hasta 3 en combo) |
| Mantener clic izquierdo | Ataque pesado (aturde más) |
| Clic derecho | Bloquear (cobra estamina; si se acaba, te rompen la guardia) |
| Q / clic de la rueda | Fijar al enemigo (otra vez = soltar) |
| 1 a 4 | Habilidades de la clase (las que cargan se lanzan al soltar) |
| E | Hablar con NPC / recoger botín |
| Esc | Pausa (continuar, guardar, cargar, salir) |
| J | Diario (misión, contrato, historia y lo que dijo Custodia) |
| I o Tab | Mochila (arrastra para equipar, clic para usar, clic derecho = opciones) |
| Rueda | Acercar / alejar la cámara |

## Dónde está cada cosa
- `datos/movimiento.cfg` — velocidades, salto, esquiva, estamina y cámara.
- `datos/terreno.cfg` — capas de pintura, valores iniciales de los pinceles y el relieve con que se genera una región nueva.
- `datos/controles.cfg` — teclas y botones.
- `datos/combate.cfg` — daño, tiempos y costos de los ataques, bloqueo, fijar y la "sensación" (pausa al golpear, sacudida).
- `datos/criaturas.cfg` — criaturas en 3D (vida, aguante, velocidad, visión), sus ataques y su botín.
- `datos/npcs.cfg`, `datos/bandos.cfg` — personajes de la colonia y los tres bandos.
- `datos/misiones_colonos.cfg` — las misiones de Karth.
- `datos/progresion.cfg` — cómo se convierten los números de Karth (casillas a metros, daño de clase y equipo) y con qué empiezas.
- `datos/clases.cfg`, `habilidades.cfg`, `objetos.cfg` — los mismos de Karth.
- `mundo/terreno/` — terreno propio por bloques (malla + colisión), sus datos de región y su shader.
- `mundo/regiones/<region>/` — cada región: su escena y su `terreno.res` (alturas, pintura y props).
- `mundo/region.gd`, `mundo/portal.gd` — región y arcos para viajar entre regiones.
- `addons/editor_terreno/` — el editor de terreno (plugin).
- `herramientas/regiones/crear_colonia.tscn`, `crear_ruinas.tscn`, `crear_colmena.tscn`, `crear_santuario.tscn` — crean desde cero la primera versión de cada región.
- `jugador/` — jugador en tercera persona y cámara orbital.
- `combate/golpe.gd` — cómo se reparten los golpes (lo usan jugador y criaturas).
- `criaturas/` — criatura con IA, guarida que las repone y el modelo de piezas de Karth (`modelos/*.json`).
- `jugador/cuerpo_humano.gd`, `ui/creador_personaje.gd`, `datos/apariencia.cfg` — el humano de MPFB2 y el creador.
- `herramientas/blender/mpfb/` — el script de Blender que exporta el humano de MPFB2.
- `jugador/ficha.gd` — clase, inventario, equipo y las cifras que salen de ellos.
- `combate/habilidades_3d.gd` — las habilidades de Karth en 3D (apunta, forma, efectos, carga).
- `mundo/botin.gd` — objetos tirados que se recogen con E.
- `ui/interfaz.gd` y `ui/mochila_ui.gd` — HUD, elegir clase y la mochila de Karth.
- `nucleo/partida.gd` — créditos, Ecos, Sincronía, implantes, misiones y guardado.
- `nucleo/misiones.gd`, `nucleo/sincronia_karth.gd` — misiones y la Sincronía de Karth.
- `mundo/npc.gd`, `ui/dialogo_ui.gd` — personajes y sus diálogos.
- `nucleo/efectos.gd` — sonidos, efectos, números de daño, pausa al golpear.
- `ui/` — HUD (vida y estamina), barra del enemigo y aviso de "Has caído".

## Creador de personajes (MPFB2)
Después de elegir la clase, la cámara se pone frente a tu personaje y a la derecha están:
**Cuerpo** (estatura, sexo, edad, músculo, peso, proporciones, hombros, pecho, cintura…),
**Rostro** (cabeza, nariz, boca, labios, mentón, mandíbula, pómulos, ojos, cejas, orejas) y
**Colores** (piel, pelo y cejas, ojos, camisa, pantalón, botas), más *Girar*, *Al azar*,
*Volver* y *Aceptar*. La apariencia se guarda con la partida. Los NPC también son humanos de
MPFB2, cada uno con su apariencia.

El cuerpo es el humano base de MakeHuman/MPFB2 (CC0). Para rehacerlo o agregar formas:
1. Agrega la forma en `herramientas/blender/mpfb/formas_humano.json` (un macro de MPFB o
   targets de `data/targets`, con sus lados izquierdo y derecho si los tiene).
2. Con MPFB2 instalado en Blender: `blender -b -P herramientas/blender/mpfb/exportar_humano.py`
   (sale `modelos/humano/humano.glb`, con esqueleto *game_engine*, formas, zonas de color y las
   animaciones quieto, caminar, golpe y apuntar).
3. Agrega la forma a `datos/apariencia.cfg` (rango, nombre y pestaña en `grupos`).

Pelo de verdad, ropa y pieles con textura salen de los paquetes de assets de MPFB2 (no vienen
con el addon): cuando los tengas, se pueden colgar como piezas (`piezas` del catálogo).

## En la colonia
- **Intendente**: las misiones de los Colonos (las de Karth, en orden) y la tienda.
- **Médica Varga**: te cura por créditos (cobra más con Sincronía alta).
- **Herrero Dovak**: compra lo que te sobra.
- **Tablón de contratos**: los contratos de Karth, repetibles, uno a la vez (solo los que se
  pueden hacer con las criaturas que ya existen).
- **Nodo de Custodia**: con los Ecos compras implantes de Custodia; cada uno sube tu Sincronía
  (el prototipo de Karth: los Ecos reemplazan a la XP y suben tu nivel de Eco).

Las misiones 000 a 005 se hacen en la Colonia (Nidales, Corredores, Escupidores y el Guardián
de Nidal en las Grietas) y las 006 a 009 en las Ruinas profundas. Las siguientes llevan a
regiones que todavía no existen.

## Regiones
- **Colonia**: la colonia, las Llanuras de ceniza, las Grietas y unas ruinas al noreste, donde
  está el arco para **descender a las Ruinas profundas**.
- **Ruinas profundas**: más oscura. Llegas al sur; al oeste las Cuevas de Nidal (cañones con
  Zánganos), al noreste la plaza de las ruinas (Centinelas y el **Nodo profundo**, con los
  implantes más fuertes de Custodia) y al norte el santuario del **Eco de las Ruinas** (jefe).
  El arco del sur regresa a la Colonia.
- **La Colmena** (inicio de la Progenie): niebla verde. En el centro la colmena con el **Señor de
  la Prole** (misiones), el **Simbionte** (cura) y el **Moldeador** (compra); al este el puesto y
  las granjas de los colonos (Milicianos), en la loma del noreste Francotiradores y al sur el
  fortín con Guardias y el **Capitán** (jefe que llama milicianos).
- **El Santuario Velado** (inicio de los Antiguos): luz violeta. En el centro la plaza con el **Altar
  de Custodia** (misiones), la **Tejedora Ilen** (cura), el **Forjador Aurel** (compra) y un Nodo. Al
  norte el Claro susurrante (Nidales), al este el Jardín cristalino (Corredores y Vigías de cristal),
  al oeste la Geoda profunda (Excavadores), al suroeste el Valle de brasas (Ascuas y un Guardián), al
  sureste el campamento invasor (Milicianos, Francotiradores y el Capitán) y al noreste, en lo alto,
  la fortaleza del Silencio (Blindados y el **Comandante**). El arco del noroeste baja a las Ruinas
  profundas (y en las Ruinas hay otro arco de vuelta).
- Arcos: la Colonia tiene uno al suroeste hacia La Colmena (que llega por el norte de la Colmena), y las
  Ruinas uno al lado del de la Colonia hacia el Santuario. En la Colmena hay además Drones en la loma y
  Granaderos en el fortín; en las Ruinas, el **Heraldo del Silencio** espera en el rincón noreste.

## Bandos
- **Colonos**: empiezan en la Colonia; te habla Custodia y subes la Sincronía.
- **La Progenie**: empiezan en La Colmena con Bruto, Lanzador o Acechador, el catálogo de
  apariencia de la Progenie (carne pálida o verdosa, crestas, quitina) y el Espolón injertado;
  te habla **La Reina** y tu Sincronía se llama **Contaminación**.
- **Los Antiguos**: despiertan en el Santuario Velado con Vigilante, Tejedor o Errante, piel pálida y
  túnicas, y la Vara de luz. Les da misiones el **Altar de Custodia** y su Sincronía se llama **Vínculo**.
La partida se guarda sola al entregar una misión y al salir desde la pausa.

## Editor de terreno
Selecciona el nodo **Terreno** en la escena y usa el panel **Terreno** (dock derecho):

| Herramienta | Qué hace |
|---|---|
| Subir / Bajar | Levanta o hunde el suelo (Ctrl+clic hace lo contrario) |
| Aplanar | Deja todo a la altura donde empezaste el trazo (mesetas, caminos) |
| Suavizar | Redondea bordes y picos |
| Ruido | Rompe superficies muy lisas |
| Pintar | Pinta una capa: Pasto, Ceniza, Roca o Camino (Ctrl+clic o "Borrar pintura" la quita) |
| Poner props / Quitar props | Coloca o quita árboles, rocas, cajas… de PropForge (eliges bioma y modelos) |

- **Shift + rueda** cambia el radio; también hay deslizadores de fuerza y dureza del borde.
- **Ctrl+Z** deshace cada trazo.
- **Guardar región** (o Ctrl+S al guardar la escena) escribe el `terreno.res` de esa región.
- Las capas (nombres y colores) se cambian en `datos/terreno.cfg` [capas].
- Las guaridas y el punto de **Inicio** son nodos normales: muévelos en la vista 3D (se pegan al suelo al jugar).

## Plan
1. ✅ Base: terreno, jugador en tercera persona, cámara, estamina, HUD.
2. ✅ Combate cuerpo a cuerpo (ligero, pesado, bloqueo, fijar objetivo) contra Nidales 3D.
3. ✅ Clases, habilidades y objetos desde los .cfg de Karth; mochila con UIBuilder; botín.
4. ✅ Editor de terreno propio (subir, bajar, aplanar, suavizar, pintar, colocar props) y la primera región (Colonia).
5. ✅ Misiones, NPC, elección de bando, Sincronía con la IA, guardado.
6. ✅ Creador de personajes con el cuerpo de MPFB2.
7. ✅ Tablón de contratos y diario (J).
8. ✅ Segunda región (Ruinas profundas) y viajes entre regiones.
9. ✅ Bando de la Progenie: La Colmena y enemigos humanos.
10. ✅ Animaciones del humano: correr, esquivar, recibir, golpe pesado, saltar y morir.
11. ✅ Bando de los Antiguos: El Santuario Velado, Excavadores, Ascuas, Vigías, Blindados y el Comandante.
12. ✅ Mundo conectado: Colmena ↔ Colonia ↔ Ruinas ↔ Santuario; Drones y Granaderos en la Colmena y el
    Heraldo del Silencio (jefe) en el rincón noreste de las Ruinas. Las 16 misiones de cada bando se pueden hacer.
13. ✅ Guía en el HUD: bajo la misión y el contrato, hacia dónde ir (flecha según la cámara y metros):
    la guarida más cercana, el arco hacia la región donde está, o a quién entregar.
14. ✅ Mapa de la región (M): el terreno desde arriba con relieve, tú (flecha), guaridas (los jefes con
    nombre), gente, arcos y un anillo en el destino de la misión y del contrato.
15. ✅ Armas en la mano: pistola, rifle, lanza, pico, dos espadas, el espolón y la vara de luz (modelos
    de piezas en modelos/armas/); cambian al equipar, siguen la animación, y los enemigos humanos van armados.
16. ✅ Armas de dos manos y de fuego: con lanza, pico o vara esperas en guardia y el ataque es una estocada
    larga; con pistola o rifle el ataque dispara al frente (22 / 34 m) y el cargado atraviesa a varios.
    Los milicianos y francotiradores disparan su rifle.
