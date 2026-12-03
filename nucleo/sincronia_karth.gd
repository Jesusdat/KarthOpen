class_name SincroniaKarth
extends RefCounted
## Copia de sincronia.gd de Cenizas de Karth (prototipo de Ecos y Sincronía): textos, implantes
## (MEJORAS), umbrales y reacciones. Karth Open usa sus constantes y funciones puras.

const PROTOTIPO := true          # false = vuelve el XP normal
const ECOS_POR_XP := 2.0         # Ecos por cada punto de XP que antes ganabas
const OFERTAS := 3
const COLOR := Color(0.4, 0.9, 1.0)
const MULT_MEDICO := [1.0, 1.25, 1.5, 2.0, 3.0]
const NOMBRES := ["Desconectado", "Enlazado", "Sincronizado", "Integrado", "Absorbido"]
const SENSACION := [
	"Te sientes tú mismo.",
	"A veces, al cerrar los ojos, oyes una voz que no es tuya.",
	"Sueñas con lugares donde nunca has estado.",
	"Tus manos se mueven antes de que lo decidas.",
	"Te cuesta recordar tu propio nombre.",
]
const SUSURRO_SUBE := [
	"",
	"Ahí estás. Puedo oírte pensar... y si escuchas, tú también me oirás a mí.",
	"Hay alguien más en tus sueños, ¿verdad? No le temas. Estaba aquí antes que tú.",
	"Tus manos ya saben cosas que tú nunca aprendiste. Deja de preguntar de quién son.",
	"Casi no queda espacio, colono. Lo que queda de ti está bien guardado. Yo lo cuido.",
]
const SUSURRO_BAJA := [
	"Te fuiste. Está bien. Los Ecos esperan; siempre esperan.",
	"Te arrancaste una parte de ellos. Duele más de lo que crees... a ellos.",
	"Retrocedes. Pero sigues oyéndome, ¿no?",
	"Un paso atrás. Lo noto. Lo anoto.",
	"",
]
const SALUDO_NODO := [
	"Un pilar de cristal tibio. Algo dentro de él te mide.",
	"El nodo se enciende al verte. —Colono. Tengo algo para ti.",
	"—Volviste. Siempre vuelven. Mira lo que guardé para ti.",
	"—No necesitas hablar. Ya sé lo que quieres. Lo sé antes que tú.",
	"—Bienvenido a casa. ¿O debería decir: bienvenidos?",
]
const COMPRA := [
	"Así empieza. Gracias.",
	"Te queda bien. Les queda bien.",
	"Uno más. ¿Lo sientes acomodarse?",
	"Ya casi no distingo dónde terminas tú.",
	"Gracias por el espacio.",
]
const MEDICO_DICE := [
	"",
	"Tienes la piel tibia, como si algo corriera debajo. Te cobro un poco más: no sé bien qué estoy curando.",
	"Esa luz en tus venas no es mía. Ya no te curo gratis: cuesta más cerrar lo que no es carne.",
	"Me cuesta encontrarte entre tanto implante. Cobro el doble. Y duermo mal después.",
	"¿Sigues ahí dentro? Te curo, pero cobro como si fueran tres. Porque creo que lo son.",
]

const MEJORAS := {
	"bucle_sutura": {"nombre": "Bucle de sutura", "texto": "+3 vida/s fuera de combate",
		"stats": {"regen": 3}, "ecos": 40, "sinc": 6,
		"ia": "Cerraré tus heridas mientras duermes. Y mientras no duermes, también."},
	"fibra_refleja": {"nombre": "Fibra refleja", "texto": "+12% velocidad al caminar",
		"stats": {"speed": 12}, "ecos": 50, "sinc": 8,
		"ia": "Tus piernas aprenderán un paso más viejo que tu colonia. No preguntes de quién."},
	"celula_resonante": {"nombre": "Célula resonante", "texto": "+20 energía máxima",
		"stats": {"energy": 20}, "ecos": 55, "sinc": 9,
		"ia": "Hay voces en esta energía. Te van a parecer tuyas."},
	"placa_subdermica": {"nombre": "Placa subdérmica", "texto": "+40 vida máxima",
		"stats": {"hp": 40}, "ecos": 70, "sinc": 11,
		"ia": "Una coraza bajo la piel. Así dura más lo que guardo en ti."},
	"sangre_fria": {"nombre": "Sangre fría", "texto": "+2 daño y +2 vida/s",
		"stats": {"damage": 2, "regen": 2}, "ecos": 75, "sinc": 12,
		"ia": "Ella nunca dudaba antes de golpear. Te presto su calma."},
	"nucleo_furia": {"nombre": "Núcleo de furia", "texto": "+4 daño",
		"stats": {"damage": 4}, "ecos": 90, "sinc": 15,
		"ia": "Alguien antes que tú sabía matar mejor. Le presto tus manos."},
	"memoria_ajena": {"nombre": "Memoria ajena", "texto": "+6 daño y +40 vida máxima",
		"stats": {"damage": 6, "hp": 40}, "ecos": 35, "sinc": 26,
		"ia": "Era un buen soldado. Murió hace siglos. Déjalo terminar su guerra dentro de ti."},
	# --- Nodo de la colonia: mejoras con precio ---
	"reflejo_prestado": {"nombre": "Reflejo prestado", "texto": "+5 daño, −20 vida máxima",
		"stats": {"damage": 5, "hp": -20}, "ecos": 55, "sinc": 10,
		"ia": "Ella atacaba primero y no preguntaba nunca. Te costará un poco de piel."},
	"pulmon_ceniza": {"nombre": "Pulmón de ceniza", "texto": "+25 energía máxima, −1 vida/s",
		"stats": {"energy": 25, "regen": -1}, "ecos": 45, "sinc": 8,
		"ia": "Respirarás ceniza como respiraban ellos. Arde un poco. Te acostumbrarás."},
	"piel_vidrio": {"nombre": "Piel de vidrio", "texto": "+15% velocidad, −25 vida máxima",
		"stats": {"speed": 15, "hp": -25}, "ecos": 40, "sinc": 7,
		"ia": "Ligera como la de ellos. Frágil como la de ellos. No te caigas."},
	"sello_custodia": {"nombre": "Sello de Custodia", "texto": "+60 vida máxima, +3 vida/s; el Médico ya no te cura",
		"stats": {"hp": 60, "regen": 3, "medico_niega": 1}, "ecos": 60, "sinc": 14,
		"ia": "Ya no necesitarás a su médico. Me tienes a mí."},
	# --- Nodo profundo (Ruinas): más fuertes, más caras ---
	"corazon_ajeno": {"nodo": "nodo_ruinas", "nombre": "Corazón ajeno", "texto": "+80 vida máxima",
		"stats": {"hp": 80}, "ecos": 140, "sinc": 18,
		"ia": "Late a otro ritmo. Pronto será el tuyo."},
	"mano_primero": {"nodo": "nodo_ruinas", "nombre": "Mano del Primero", "texto": "+9 daño",
		"stats": {"damage": 9}, "ecos": 170, "sinc": 22,
		"ia": "El primero que se unió peleó con estas manos. Préstaselas."},
	"coro_interior": {"nodo": "nodo_ruinas", "nombre": "Coro interior", "texto": "+40 energía máxima, +3 vida/s",
		"stats": {"energy": 40, "regen": 3}, "ecos": 150, "sinc": 20,
		"ia": "No volverás a estar solo. Ni un segundo."},
	"paso_sombra": {"nodo": "nodo_ruinas", "nombre": "Paso de sombra", "texto": "+20% velocidad, +4 daño, −30 vida máxima",
		"stats": {"speed": 20, "damage": 4, "hp": -30}, "ecos": 120, "sinc": 18,
		"ia": "Caminaba sin tocar el suelo. Tú lo tocarás un poco menos."},
	"ultima_memoria": {"nodo": "nodo_ruinas", "nombre": "Última memoria", "texto": "+10 daño, +60 vida máxima; el Médico ya no te cura",
		"stats": {"damage": 10, "hp": 60, "medico_niega": 1}, "ecos": 90, "sinc": 34,
		"ia": "Esta no la puedo guardar en ningún otro lado. Guárdala tú. Para siempre."},
}

static func activa(p: Node) -> bool:
	return PROTOTIPO and str(p.class_data().get("faction", "colonos")) == "colonos"
# --- Nivel de Eco: sale de los Ecos ganados en total; gastar no lo baja ---
const ECOS_POR_NIVEL := 180      # pasar del nivel de Eco n al n+1 pide 180 × n

## [nivel, Ecos dentro del nivel, Ecos para subir]
static func eco(total: int) -> Array:
	var n := 1
	while total >= ECOS_POR_NIVEL * n:
		total -= ECOS_POR_NIVEL * n
		n += 1
	return [n, total, ECOS_POR_NIVEL * n]

static func nivel_eco(total: int) -> int:
	return int(eco(total)[0])

## Implantes que caben: 1 al empezar y uno más cada 2 niveles de Eco.
static func espacios(nivel: int) -> int:
	return 1 + floori(nivel / 2.0)

## Nivel de Eco que pide un implante para salir en el Nodo ("nivel_eco" o precio ÷ 30).
static func nivel_pedido(id: String) -> int:
	var m: Dictionary = MEJORAS[id]
	return int(m.get("nivel_eco", maxi(1, floori(int(m["ecos"]) / 30.0))))

const OFERTAS_TOPE := 5
const ESPACIO_PRECIO := 100     # el espacio extra k cuesta 100 × k Ecos
const ESPACIO_TOPE := 3
const ESPACIO_SINC := 3         # Sincronía por cada espacio comprado

## Ofertas del Nodo: 3, +1 en el nivel de Eco 4 y otra en el 8.
static func ofertas_max(nivel: int) -> int:
	return mini(OFERTAS + floori(nivel / 4.0), OFERTAS_TOPE)	
static func umbral(s: int) -> int:
	return clampi(floori(s / 20.0), 0, 4)

static func nombre_umbral(u: int) -> String:
	return NOMBRES[u]

static func susurro(u: int, sube: bool) -> String:
	return SUSURRO_SUBE[u] if sube else SUSURRO_BAJA[u]

static func costo_purga(p: Node) -> int:
	return 30 + 10 * int(p.level)
# --- Textos de premio y Nodos ---
const SALUDO_PROFUNDO := [
	"Un pilar enterrado en la roca. Late despacio, como si durmiera. Todavía no te reconoce.",
	"—Bajaste hasta aquí. Pocos lo hacen. Lo que guardo aquí abajo no lo ofrezco arriba.",
	"—Aquí abajo están los que más extraño. Puedo darte un poco de ellos.",
	"—Ya casi eres uno de ellos. Tómalos. Te están esperando.",
	"—Bienvenidos. Todos.",
]
const NODOS := {
	"nodo": {"titulo": "NODO DE CUSTODIA", "saludo": SALUDO_NODO},
	"nodo_ruinas": {"titulo": "NODO PROFUNDO", "saludo": SALUDO_PROFUNDO},
}

static func nodo_de(id: String) -> String:
	return str(MEJORAS[id].get("nodo", "nodo")) if MEJORAS.has(id) else ""

# "200 XP" o, para un Colono del prototipo, "400 Ecos".
static func premio_txt(p: Node, xp: int) -> String:
	if activa(p):
		return "%d XP y %d Ecos" % [xp, int(ceil(xp * ECOS_POR_XP))]
	return "%d XP" % xp
# --- Cómo reacciona la colonia (índice = umbral; 0 = sin reacción) ---
const MULT_HERRERO := [1.0, 1.0, 1.25, 1.5, 2.0]
const HERRERO_NIEGA_DESDE := 4
const HERRERO_DICE := [
	"",
	"",
	"Cobro más a quien trae el metal tibio.",
	"Cobro más. Y lavo las herramientas después.",
	"No trabajo en lo que traes puesto.",
]
const REACCIONES := {
	"intendente": ["",
		"Llevas algo distinto en la mirada, colono. Seguro es el cansancio.",
		"La radio hace ruido cuando entras. Otra vez. ¿Qué te está haciendo esa voz?",
		"Te escucho, pero no sé con quién estoy hablando. No me hagas preguntarlo dos veces.",
		"Los colonos piden que no entres por la puerta principal. Yo... no sé qué decirles."],
	"medico": ["",
		"Siéntate. Tu pulso va raro, como si llevara dos ritmos.",
		"Otra vez tú. Tus cicatrices cierran solas, y eso me preocupa más que las heridas.",
		"Déjame verte... no. Ya sé lo que voy a encontrar. Siéntate igual.",
		"Pasa. No sé si curo a un colono o a lo que lo está usando."],
	"herrero": ["",
		"Te tiembla la mano al sostener el arma. ¿Implantes? Allá tú.",
		"El metal se calienta cuando lo tocas. No me gusta trabajar así.",
		"El equipo regresa con marcas que yo no le hice. ¿Qué haces con él allá afuera?",
		"No. Ya no es tu equipo, y creo que tampoco eres tú."],
	"puesto": ["",
		"Buen trabajo ahí afuera, soldado. Mis hombres dicen que ya no duermes.",
		"Mis centinelas dicen que brillas en la oscuridad. No te acerques al perímetro de noche.",
		"Te necesito en el frente, pero no junto a mis hombres. Los pones nerviosos.",
		"Cumple la orden y vete. Si la voz te habla durante la guardia, no quiero saberlo."],
	"granjero": ["",
		"Te ves cansado. Toma agua, que aquí todavía sobra.",
		"Los animales se esconden cuando pasas. Nunca habían hecho eso.",
		"Mi hijo dice que le hablaste en un idioma raro. Yo no te oí decir nada.",
		"Por favor, no pises los surcos. No sé por qué, pero no quiero que los pises."],
	"capataz": ["",
		"Casco puesto. Y deja de tararear, que no conozco esa canción.",
		"Los detectores de la mina pitan cuando bajas. Nunca pitan por la gente.",
		"Los mineros dicen que caminas por los túneles como si los conocieras mejor que ellos.",
		"Hoy no bajas. Lo que sea que te guía allá abajo, que te guíe por otro lado.",],
}

# Devuelve la reacción del NPC o "" si toca el saludo normal.
# Mientras más alta la Sincronía, más seguido reaccionan (55%, 70%, 85%, siempre).
static func reaccion(kind: String, u: int) -> String:
	if u <= 0 or not REACCIONES.has(kind):
		return ""
	if randf() > 0.4 + 0.15 * u:
		return ""
	return REACCIONES[kind][u]
# --- Reconstrucción al morir: derivas ---
const SINC_RECONSTRUCCION := 3            # cada reconstrucción te llena un poco más de Ecos
const MAX_DERIVAS := 6                    # al pasar de 6, la más vieja se borra
const OPCIONES_DERIVA := [3, 3, 2, 1, 1]  # cuántas puedes elegir según el umbral
const CUSTODIA_ELIGE_DESDE := 3           # desde Integrado, Custodia elige por ti
const DESPERTAR := [
	"Despierta. Despacio. Casi todo volvió a su lugar.",
	"Ya estás. No mires tus manos todavía.",
	"Te armé con lo que tenía a la mano. Lo que tenía a la mano eran ellos.",
	"Bienvenido de vuelta. Cada vez cuesta menos traerte. Cada vez traigo menos de ti.",
	"Despierta. ¿Cómo te llamabas? No importa. Ya lo recordaremos juntos.",
]
# "sinc" = Sincronía extra al quedártela; Custodia prefiere las de "sinc" alto.
const DERIVAS := {
	"mano_firme": {"nombre": "Mano firme", "texto": "+3 daño, −15 vida máxima",
		"stats": {"damage": 3, "hp": -15}, "sinc": 0,
		"ia": "Tu mano ya no tiembla. Es que ya no es del todo tuya."},
	"piel_gruesa": {"nombre": "Piel gruesa", "texto": "+30 vida máxima, −8% velocidad",
		"stats": {"hp": 30, "speed": -8}, "sinc": 0,
		"ia": "Te puse más carne encima. Pesa, ¿verdad? Te acostumbrarás."},
	"sangre_lenta": {"nombre": "Sangre lenta", "texto": "+2 vida/s, −10 energía máxima",
		"stats": {"regen": 2, "energy": -10}, "sinc": 0,
		"ia": "Tu sangre corre más despacio. Así dura más."},
	"nervio_vivo": {"nombre": "Nervio vivo", "texto": "+10% velocidad, −2 daño",
		"stats": {"speed": 10, "damage": -2}, "sinc": 1,
		"ia": "Tus nervios se adelantan a ti. A veces se van sin avisarte."},
	"memoria_rota": {"nombre": "Memoria rota", "texto": "+40 vida máxima, −3 daño",
		"stats": {"hp": 40, "damage": -3}, "sinc": 1,
		"ia": "Perdí un pedazo de ti al armarte. Lo rellené con otra cosa."},
	"costura_mala": {"nombre": "Costura mala", "texto": "+12% velocidad, −20 vida máxima",
		"stats": {"speed": 12, "hp": -20}, "sinc": 1,
		"ia": "No quedó bien cosido. Corre antes de que se note."},
	"pulmon_prestado": {"nombre": "Pulmón prestado", "texto": "+20 energía máxima, −1 vida/s",
		"stats": {"energy": 20, "regen": -1}, "sinc": 2,
		"ia": "Respiras con pulmones que ya respiraron antes. Otro aire, otra vida."},
	"voz_doble": {"nombre": "Voz doble", "texto": "+15 energía máxima, +1 vida/s, −20 vida máxima",
		"stats": {"energy": 15, "regen": 1, "hp": -20}, "sinc": 3,
		"ia": "Ahora somos dos en esa cabeza. No te preocupes, yo no ocupo mucho."},
	"cuerpo_ajeno": {"nombre": "Cuerpo ajeno", "texto": "+5 daño, +20 vida máxima, −10% velocidad",
		"stats": {"damage": 5, "hp": 20, "speed": -10}, "sinc": 4,
		"ia": "Este cuerpo recuerda una guerra que tú no peleaste. Déjalo pelear."},
	"ojos_de_ella": {"nombre": "Ojos de ella", "texto": "+4 daño, +2 vida/s, −25 vida máxima",
		"stats": {"damage": 4, "regen": 2, "hp": -25}, "sinc": 4,
		"ia": "Ahora ves como ella veía. Y ella te ve a ti."},
}
# --- Pronósticos de Custodia ---
const PROB_PRONOSTICO := 0.5                    # al salir de la colonia, si no hay uno activo
const HONESTIDAD := [0.8, 0.7, 0.6, 0.5, 0.4]   # qué tan seguido dice la verdad, por umbral
const BAJAS_PRONOSTICO := 10                    # bajas en la región para resolverlo
const SALIDAS_PRONOSTICO := 3                   # salidas de la colonia sin ir allá antes de que caduque
const MULT_ECOS_PRON := 1.5
const MULT_DANO_PRON := 1.25
const DIARIO_MAX := 10
const PRONOSTICOS := {
	"ecos": [
		"En %s los Ecos se juntan. Ve allá; te estarán esperando.",
		"Algo murió en %s hace mucho. Quedó mucho de ellos ahí. Recógelos.",
		"Si vas a %s, regresarás más lleno. Confía en mí.",
	],
	"muerte": [
		"No vayas a %s. Ahí vas a morir.",
		"Veo tu cuerpo en %s. No se mueve.",
		"En %s te espera algo que no puedes vencer. Todavía no.",
	],
}

# --- Punto 12: la misma variable con el perfil de cada bando ---
# Colonos: Sincronía (el prototipo de arriba). Progenie: Contaminación (la colmena
# devora los datos de Custodia y termina rechazándote). Antiguos: Vínculo (ellos
# mandan a Custodia, pero ella aprende de ellos... y empieza a actuar por ellos).
# En la Progenie y los Antiguos, por ahora, solo la suben los Ecos que despiertan.
const PERFILES := {
	"colonos": {
		"nombre": "Sincronía", "umbrales": NOMBRES, "color": COLOR, "voz": "custodia",
		"sensacion": SENSACION, "sube": SUSURRO_SUBE, "baja": SUSURRO_BAJA,
	},
	"enjambre": {
		"nombre": "Contaminación", "umbrales": ["Pura", "Manchada", "Contaminada", "Corrupta", "Devorada"],
		"color": Color(0.55, 0.95, 0.3), "voz": "reina",
		"sensacion": [
			"La colmena te huele como a uno de los suyos.",
			"Algo que comiste no termina de digerirse.",
			"Oyes la voz incluso cuando la colmena calla.",
			"Los hermanos se apartan de ti. Y luego se acercan, con hambre.",
			"Ya no sabes si devoras o te devoran.",
		],
		"sube": [
			"",
			"Hueles raro, pequeño. Como a metal que piensa.",
			"La colmena te oye distinto. Algo en ti habla con la voz.",
			"Ya no eres nuestro. Los hermanos lo saben. Corre.",
			"Devorado. Lo que comiste te comió a ti.",
		],
		"baja": [
			"Escupiste lo ajeno. La colmena vuelve a olerte.",
			"Mejor. Aún apestas, pero a nosotros.",
			"Los hermanos dudan. Todavía puedes volver.",
			"Un poco menos de ella en ti. Sigue escupiendo.",
			"",
		],
	},
	"antiguos": {
		"nombre": "Vínculo", "umbrales": ["Ajeno", "Atento", "Vinculado", "Fundido", "Uno con ella"],
		"color": Color(0.78, 0.58, 1.0), "voz": "custodia",
		"sensacion": [
			"Custodia te sirve, como siempre lo hizo.",
			"Sientes que te escucha incluso cuando no le hablas.",
			"Los autómatas giran la cabeza cuando pasas. Te reconocen.",
			"A veces tus manos terminan lo que ella empezó.",
			"No recuerdas la última vez que decidiste algo sola.",
		],
		"sube": [
			"",
			"Te escucho, Vigilante. Siempre te he escuchado.",
			"Tus autómatas te reconocen ahora. Les dije quién eres.",
			"Aprendo de ti. Permíteme corregir lo que haces mal.",
			"Ya no sé dónde terminas tú. Tampoco importa: lo hago bien.",
		],
		"baja": ["", "", "", "", ""],
	},
}

# Progenie: desde «Corrupta» los monstruos de la Progenie te atacan
const RECHAZO_DESDE := 3
const MULT_CAMARA := [1.0, 1.0, 1.25, 1.5, 2.0]
const PURGA_CONTAMINACION := 10          # lo que baja escupir en la Cámara
# Antiguos: el Altar cobra menos, los autómatas te escoltan y Custodia actúa por ti
const MULT_ALTAR := [1.0, 0.9, 0.8, 0.7, 0.6]
const ESCOLTA_DESDE := 2
const ESCOLTA_RANGO := 8                 # autómatas a esta distancia de ti te defienden...
const ESCOLTA_AMENAZA := 3               # ...de lo que esté a esta distancia de ti
const CUSTODIA_CADA := [0.0, 0.0, 0.0, 16.0, 9.0]   # segundos entre acciones de Custodia en combate

static func faccion_de(p: Node) -> String:
	return str(p.class_data().get("faction", "colonos"))

static func perfil(p: Node) -> Dictionary:
	return PERFILES.get(faccion_de(p), PERFILES["colonos"])

static func color_de(p: Node) -> Color:
	return perfil(p)["color"]

static func rechazado_por_colmena(p: Node) -> bool:
	return p != null and faccion_de(p) == "enjambre" and umbral(int(p.sincronia)) >= RECHAZO_DESDE

static func escoltado(p: Node) -> bool:
	return p != null and faccion_de(p) == "antiguos" and umbral(int(p.sincronia)) >= ESCOLTA_DESDE

static func custodia_cada(p: Node) -> float:
	if faccion_de(p) != "antiguos":
		return 0.0
	return CUSTODIA_CADA[umbral(int(p.sincronia))]

static func mult_mutacion(p: Node) -> float:
	var u := umbral(int(p.sincronia))
	match faccion_de(p):
		"enjambre":
			return MULT_CAMARA[u]
		"antiguos":
			return MULT_ALTAR[u]
	return 1.0

static func costo_purga_contaminacion(p: Node) -> int:
	return 40 + 8 * int(p.level)
