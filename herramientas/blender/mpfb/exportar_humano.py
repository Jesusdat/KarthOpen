# Exporta el humano base de MPFB2 (MakeHuman para Blender) para el creador de personajes
# de Karth Open: malla con esqueleto "game_engine", formas (shape keys) para cada control
# del creador, zonas de color (piel, pelo, ojos, camisa, pantalón, botas; esclerótica y pupila
# fijas) y animaciones
# básicas (quieto, caminar, golpe, apuntar).
#
# Necesita MPFB2 instalado y activado en Blender (4.2 o más nuevo). Los modelos y targets de
# MakeHuman son CC0.
#
# Uso, desde la carpeta del repo:
#   blender -b -P herramientas/blender/mpfb/exportar_humano.py
#   blender -b -P herramientas/blender/mpfb/exportar_humano.py -- --salida otra/ruta.glb
# O ábrelo en el editor de texto de Blender y dale "Ejecutar".
#
# Qué formas se hornean: herramientas/blender/mpfb/formas_humano.json. Si agregas una, el
# creador de Godot la muestra sola si también está en datos/apariencia.cfg.

import bpy
import sys
import os
import json
import math
import importlib
import addon_utils
from mathutils import Vector, Matrix

try:
    AQUI = os.path.dirname(os.path.abspath(__file__))
except NameError:
    AQUI = os.path.dirname(bpy.path.abspath("//"))
REPO = os.path.normpath(os.path.join(AQUI, "..", "..", ".."))
SALIDA = os.path.join(REPO, "modelos", "humano", "humano.glb")
FORMAS = os.path.join(AQUI, "formas_humano.json")

BASE = {"gender": 0.5, "age": 0.5, "muscle": 0.5, "weight": 0.5, "height": 0.5, "proportions": 0.5,
        "african": 1.0 / 3.0, "asian": 1.0 / 3.0, "caucasian": 1.0 / 3.0}

# Zonas de color (el juego colorea cada material por su nombre): manos, cuello y cara = piel;
# pies = botas; de la cintura abajo = pantalón; el resto del cuerpo = camisa; pelo rapado y cejas
# pintados en la cabeza.
COLORES = {
    "piel": (0.70, 0.52, 0.42), "pelo": (0.18, 0.12, 0.08), "pelo_cejas": (0.18, 0.12, 0.08),
    "ojos": (0.25, 0.35, 0.45), "esclerotica": (0.92, 0.9, 0.86), "pupila": (0.02, 0.02, 0.02),
    "camisa": (0.35, 0.33, 0.30), "pantalon": (0.22, 0.22, 0.24), "botas": (0.12, 0.10, 0.09),
}


def _argumentos():
    global SALIDA
    if "--" in sys.argv:
        resto = sys.argv[sys.argv.index("--") + 1:]
        if "--salida" in resto:
            SALIDA = os.path.abspath(resto[resto.index("--salida") + 1])


def _mpfb(nombre, clave):
    """MPFB es una extensión: su módulo puede llamarse distinto en cada instalación."""
    for amod in list(sys.modules):
        if amod.endswith(nombre):
            return getattr(importlib.import_module(amod), clave)
    raise ImportError(nombre)


def preparar_mpfb():
    try:
        _mpfb("mpfb.services.humanservice", "HumanService")
    except ImportError:
        for modulo in ("bl_ext.user_default.mpfb", "bl_ext.blender_org.mpfb", "mpfb"):
            try:
                addon_utils.enable(modulo, default_set=True)
                _mpfb("mpfb.services.humanservice", "HumanService")
                break
            except Exception:
                continue
    global HumanService, TargetService, Props, LocationService
    HumanService = _mpfb("mpfb.services.humanservice", "HumanService")
    TargetService = _mpfb("mpfb.services.targetservice", "TargetService")
    Props = _mpfb("mpfb.entities.objectproperties", "HumanObjectProperties")
    LocationService = _mpfb("mpfb.services.locationservice", "LocationService")


# ================================================================ formas

def mezcla(h):
    """Posiciones de los vértices con todas las shape keys activas, como lista de Vector."""
    k = h.shape_key_add(name="__mezcla", from_mix=True)
    pos = [v.co.copy() for v in k.data]
    h.shape_key_remove(k)
    return pos


def poner_macros(h, valores):
    for clave, valor in valores.items():
        Props.set_value(clave, valor, entity_reference=h)
    TargetService.reapply_macro_details(h)


def delta_macro(h, base, forma):
    clave = forma["macro"]
    datos = dict(BASE)
    datos[clave] = forma["mas"]
    poner_macros(h, datos)
    mas = mezcla(h)
    if "menos" in forma:
        datos[clave] = forma["menos"]
        poner_macros(h, datos)
        menos = mezcla(h)
        delta = [(a - b) * 0.5 for a, b in zip(mas, menos)]
    else:
        delta = [a - b for a, b in zip(mas, base)]
    poner_macros(h, BASE)
    return delta


def _archivos_target(raiz, ruta, sufijo, lados):
    carpeta, nombre = ruta.split("/")
    if lados:
        return [os.path.join(raiz, carpeta, "%s-%s-%s.target.gz" % (lado, nombre, sufijo)) for lado in ("l", "r")]
    return [os.path.join(raiz, carpeta, "%s-%s.target.gz" % (nombre, sufijo))]


def delta_target(h, base, archivo):
    antes = set(k.name for k in h.data.shape_keys.key_blocks)
    TargetService.load_target(h, archivo, weight=1.0)
    nuevas = [k for k in h.data.shape_keys.key_blocks if k.name not in antes]
    pos = mezcla(h)
    for k in nuevas:
        h.shape_key_remove(k)
    return [a - b for a, b in zip(pos, base)]


def delta_objetivo(h, base, forma, raiz):
    rutas = forma["objetivo"] if isinstance(forma["objetivo"], list) else [forma["objetivo"]]
    total = [Vector() for _ in base]
    for ruta in rutas:
        for signo, sufijo in ((1.0, forma.get("incr", "incr")), (-1.0, forma.get("decr", "decr"))):
            for archivo in _archivos_target(raiz, ruta, sufijo, forma.get("lados", False)):
                if not os.path.exists(archivo):
                    print("  (no existe %s)" % archivo)
                    continue
                d = delta_target(h, base, archivo)
                for i in range(len(total)):
                    total[i] += d[i] * (0.5 * signo)
    return total


# ================================================================ zonas de color

def material(nombre, color):
    m = bpy.data.materials.get(nombre) or bpy.data.materials.new(nombre)
    m.use_nodes = True
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = (*color, 1.0)
        bsdf.inputs["Roughness"].default_value = 0.25 if nombre in ("ojos", "esclerotica", "pupila") else 0.8
    return m


def centro_grupo(h, grupo):
    g = h.vertex_groups.get(grupo)
    if g is None:
        return None
    pts = [v.co for v in h.data.vertices if any(e.group == g.index and e.weight > 0.5 for e in v.groups)]
    return sum(pts, Vector()) / len(pts) if pts else None


def pintar_zonas(h, base, rig):
    nombres = list(COLORES.keys())
    h.data.materials.clear()
    for n in nombres:
        h.data.materials.append(material(n, COLORES[n]))
    idx = {n: i for i, n in enumerate(nombres)}
    grupos = {g.index: g.name for g in h.vertex_groups}
    ojo_l = centro_grupo(h, "helper-l-eye")
    ojo_r = centro_grupo(h, "helper-r-eye")
    g_ojos = {h.vertex_groups[n].index for n in ("helper-l-eye", "helper-r-eye") if n in h.vertex_groups}
    huesos = {b.name for b in rig.data.bones}
    cintura = rig.data.bones["spine_01"].head_local.z + 0.01
    cuello = rig.data.bones["neck_01"].head_local.z - 0.035

    def dominante(v):
        mejor, peso = "", 0.0
        for e in v.groups:
            n = grupos.get(e.group, "")
            if e.weight > peso and n in huesos:
                mejor, peso = n, e.weight
        return mejor

    dom = [dominante(v) for v in h.data.vertices]
    en_ojo = [any(e.group in g_ojos for e in v.groups) for v in h.data.vertices]
    # altura de la coronilla: solo vértices del cuerpo que mueve la cabeza (sin la ayuda del pelo)
    ayuda = {g.index for g in h.vertex_groups if g.name in ("HelperGeometry", "JointCubes")}
    alto = max(base[v.index].z for v in h.data.vertices if dom[v.index] == "head" and not any(e.group in ayuda for e in v.groups))
    ojo_z = ojo_l.z if ojo_l else alto - 0.11
    ojo_y = ojo_l.y if ojo_l else -0.1
    print("  coronilla %.3f · ojos z %.3f y %.3f" % (alto, ojo_z, ojo_y))

    for cara in h.data.polygons:
        vs = cara.vertices
        c = sum((base[i] for i in vs), Vector()) / len(vs)
        if all(en_ojo[i] for i in vs):
            ojo = ojo_l if (ojo_l and c.x > 0) else ojo_r
            r = (c - ojo).length if ojo else 0.0
            frente = ojo is not None and (c.y - ojo.y) < 0
            plano = Vector((c.x - ojo.x, 0.0, c.z - ojo.z)).length if ojo else 1.0
            if frente and plano < 0.0042:
                cara.material_index = idx["pupila"]
            elif frente and plano < 0.0085:
                cara.material_index = idx["ojos"]
            else:
                cara.material_index = idx["esclerotica"]
            continue
        votos = {}
        for i in vs:
            votos[dom[i]] = votos.get(dom[i], 0) + 1
        hueso = max(votos, key=votos.get)
        zona = "piel"
        if hueso in ("head", "neck_01"):
            # pelo pintado (rapado) en el cráneo y cejas sobre los ojos
            if c.z > ojo_z + 0.07 or (c.z > ojo_z - 0.01 and c.y > ojo_y + 0.13 and abs(c.x) < 0.06):
                zona = "pelo"
            elif ojo_z + 0.013 < c.z < ojo_z + 0.024 and 0.016 < abs(c.x) < 0.052 and c.y < -0.075:
                zona = "pelo_cejas"
        elif hueso.startswith(("hand", "thumb", "index", "middle", "ring", "pinky")):
            zona = "piel"
        elif hueso.startswith(("foot", "ball")):
            zona = "botas"
        elif c.z < cintura:
            zona = "pantalon"
        elif c.z < cuello:
            zona = "camisa"
        cara.material_index = idx[zona]
    cuenta = {}
    for cara in h.data.polygons:
        cuenta[nombres[cara.material_index]] = cuenta.get(nombres[cara.material_index], 0) + 1
    print("  zonas:", cuenta)


# ================================================================ animaciones

def _rot(eje, grados):
    return Matrix.Rotation(math.radians(grados), 3, eje)


def poses(rig, accion, cuadros):
    """cuadros: [(cuadro, {hueso: Matrix3 rotación total en espacio del rig})]. Los huesos sin
    rotación propia siguen a su padre."""
    rig.animation_data_create()
    act = bpy.data.actions.new(accion)
    act.use_fake_user = True
    rig.animation_data.action = act
    for pb in rig.pose.bones:
        pb.rotation_mode = "QUATERNION"
    pelvis = rig.pose.bones.get("pelvis")
    mueve_pelvis = pelvis is not None       # siempre con clave, para que ninguna animación herede la altura de otra
    for cuadro, totales in cuadros:
        if mueve_pelvis:
            # "_bajar": cuánto baja la cadera (m), en el espacio de reposo de la pelvis
            m = pelvis.bone.matrix_local.to_3x3()
            pelvis.location = m.inverted() @ Vector((0.0, 0.0, -float(totales.get("_bajar", 0.0))))
            pelvis.keyframe_insert("location", frame=cuadro)
        hechos = {}

        def total(bone):
            if bone.name in hechos:
                return hechos[bone.name]
            if bone.name in totales:
                t = totales[bone.name]
            elif bone.parent:
                t = total(bone.parent)
            else:
                t = Matrix.Identity(3)
            hechos[bone.name] = t
            return t

        for pb in rig.pose.bones:
            b = pb.bone
            m = b.matrix_local.to_3x3()
            padre = total(b.parent) if b.parent else Matrix.Identity(3)
            local = m.inverted() @ padre.inverted() @ total(b) @ m
            pb.rotation_quaternion = local.to_quaternion()
            pb.keyframe_insert("rotation_quaternion", frame=cuadro)
    return act


# Cuántos grados bajan los brazos desde la pose de MPFB (más = más pegados al cuerpo).
BAJA = 33.0


def brazos_abajo(lado_l=BAJA, lado_r=-BAJA, extra_l=None, extra_r=None):
    Y = Vector((0, 1, 0))
    t = {"upperarm_l": _rot(Y, lado_l), "upperarm_r": _rot(Y, lado_r)}
    if extra_l is not None:
        t["upperarm_l"] = extra_l @ t["upperarm_l"]
    if extra_r is not None:
        t["upperarm_r"] = extra_r @ t["upperarm_r"]
    return t


def animaciones(rig):
    X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))
    acciones = []

    # quieto: respira, brazos abajo (2 s)
    cuadros = []
    for f, resp in ((1, 0.0), (31, 1.0), (61, 0.0)):
        t = brazos_abajo(BAJA, -BAJA)
        t["lowerarm_l"] = _rot(X, -8) @ t["upperarm_l"]
        t["lowerarm_r"] = _rot(X, -8) @ t["upperarm_r"]
        t["spine_02"] = _rot(X, -1.5 * resp)
        t["head"] = _rot(X, 1.0 * resp)
        cuadros.append((f, t))
    acciones.append(poses(rig, "quieto", cuadros))

    # caminar: un ciclo en 1 s
    cuadros = []
    for k in range(9):
        fase = k / 8.0
        s = math.sin(2 * math.pi * fase)
        c = math.cos(2 * math.pi * fase)
        t = {}
        for lado, signo in (("l", 1.0), ("r", -1.0)):
            muslo = -26.0 * s * signo                       # negativo = pierna adelante
            rodilla = 8.0 + 42.0 * max(0.0, c * signo)      # dobla al pasar adelante
            t["thigh_" + lado] = _rot(X, muslo)
            t["calf_" + lado] = _rot(X, muslo + rodilla)
            t["foot_" + lado] = _rot(X, (muslo + rodilla) * 0.25)
        brazo_l = 20.0 * s
        brazo_r = -20.0 * s
        b = brazos_abajo(BAJA, -BAJA, _rot(X, brazo_l), _rot(X, brazo_r))
        t.update(b)
        t["lowerarm_l"] = _rot(X, brazo_l - 22) @ _rot(Y, BAJA)
        t["lowerarm_r"] = _rot(X, brazo_r - 22) @ _rot(Y, -BAJA)
        t["spine_02"] = _rot(Z, 4.0 * s)
        cuadros.append((1 + k * 30 / 8.0, t))
    acciones.append(poses(rig, "caminar", cuadros))

    # golpe: golpe con el brazo derecho (0.7 s)
    reposo = brazos_abajo(BAJA, -BAJA)
    guardia_l = _rot(X, -45) @ _rot(Y, 30)
    cuadros = [
        (1, dict(reposo)),
        (6, {**brazos_abajo(BAJA, -BAJA, _rot(X, -45), _rot(X, 35)), "lowerarm_l": _rot(X, -125) @ _rot(Y, BAJA),
             "lowerarm_r": _rot(X, -10) @ _rot(Y, -BAJA), "spine_02": _rot(Z, 18)}),
        (11, {**brazos_abajo(BAJA, -BAJA, _rot(X, -45), _rot(X, -85)), "lowerarm_l": _rot(X, -125) @ _rot(Y, BAJA),
              "lowerarm_r": _rot(X, -90) @ _rot(Y, -BAJA), "spine_02": _rot(Z, -22)}),
        (21, dict(reposo)),
    ]
    acciones.append(poses(rig, "golpe", cuadros))

    # apuntar: guardia alta para bloquear (se repite)
    t = brazos_abajo(BAJA, -BAJA, _rot(Z, -25) @ _rot(X, -55), _rot(Z, 25) @ _rot(X, -55))
    t["lowerarm_l"] = _rot(Z, -40) @ _rot(X, -125) @ _rot(Y, BAJA)
    t["lowerarm_r"] = _rot(Z, 40) @ _rot(X, -125) @ _rot(Y, -BAJA)
    t["spine_02"] = _rot(X, -6)
    acciones.append(poses(rig, "apuntar", [(1, t), (31, t)]))
    # ---------------------------------------------------------------- más animaciones
    def piernas(t, muslo_l, rodilla_l, muslo_r, rodilla_r, pie=0.25):
        for lado, muslo, rodilla in (("l", muslo_l, rodilla_l), ("r", muslo_r, rodilla_r)):
            t["thigh_" + lado] = _rot(X, muslo)
            t["calf_" + lado] = _rot(X, muslo + rodilla)
            t["foot_" + lado] = _rot(X, (muslo + rodilla) * pie)
        return t

    def brazos(t, ade_l, codo_l, ade_r, codo_r, abre=BAJA):
        """ade: brazo hacia adelante (negativo); codo: cuánto se dobla el antebrazo (negativo)."""
        t.update(brazos_abajo(abre, -abre, _rot(X, ade_l), _rot(X, ade_r)))
        t["lowerarm_l"] = _rot(X, ade_l + codo_l) @ _rot(Y, abre)
        t["lowerarm_r"] = _rot(X, ade_r + codo_r) @ _rot(Y, -abre)
        return t

    # correr: ciclo en 0.67 s, inclinado hacia adelante
    cuadros = []
    for k in range(9):
        fase = k / 8.0
        s = math.sin(2 * math.pi * fase)
        c = math.cos(2 * math.pi * fase)
        t = {}
        for lado, signo in (("l", 1.0), ("r", -1.0)):
            muslo = -42.0 * s * signo
            rodilla = 18.0 + 85.0 * max(0.0, c * signo)
            t["thigh_" + lado] = _rot(X, muslo)
            t["calf_" + lado] = _rot(X, muslo + rodilla)
            t["foot_" + lado] = _rot(X, (muslo + rodilla) * 0.3)
        brazos(t, 38.0 * s, -75.0, -38.0 * s, -75.0, BAJA - 6)
        t["spine_02"] = _rot(X, 12.0) @ _rot(Z, 6.0 * s)
        t["_bajar"] = 0.04 + 0.03 * abs(c)
        cuadros.append((1 + k * 20 / 8.0, t))
    acciones.append(poses(rig, "correr", cuadros))

    # esquivar: agacharse y lanzarse (0.45 s)
    reposo = brazos_abajo(BAJA, -BAJA)
    agachado = piernas({}, -62, 105, -50, 95, 0.3)
    brazos(agachado, -45, -80, -35, -80, BAJA + 8)
    agachado["spine_02"] = _rot(X, 38)
    agachado["_bajar"] = 0.30
    estirado = piernas({}, -20, 30, 25, 40, 0.3)
    brazos(estirado, -20, -60, 20, -60, BAJA + 12)
    estirado["spine_02"] = _rot(X, 22)
    estirado["_bajar"] = 0.12
    acciones.append(poses(rig, "esquivar", [(1, dict(reposo)), (5, agachado), (10, estirado), (14, dict(reposo))]))

    # recibir: el golpe empuja el torso hacia atrás (0.4 s)
    golpeado = piernas({}, -15, 25, 8, 15)
    brazos(golpeado, -25, -40, -15, -50, BAJA + 18)
    golpeado["spine_02"] = _rot(X, -16) @ _rot(Z, 6)
    golpeado["head"] = _rot(X, -22)
    golpeado["_bajar"] = 0.05
    acciones.append(poses(rig, "recibir", [(1, dict(reposo)), (4, golpeado), (12, dict(reposo))]))

    # golpe_pesado: con las dos manos desde arriba (1 s)
    arriba = brazos({}, -165, -35, -165, -35, 12)
    arriba["spine_02"] = _rot(X, -12)
    piernas(arriba, -10, 15, 12, 10)
    abajo = brazos({}, -40, -15, -40, -15, 10)
    abajo["spine_02"] = _rot(X, 32)
    piernas(abajo, -45, 60, 20, 25)
    abajo["_bajar"] = 0.12
    acciones.append(poses(rig, "golpe_pesado", [(1, dict(reposo)), (11, arriba), (16, abajo), (22, abajo), (30, dict(reposo))]))

    # saltar: piernas recogidas en el aire
    aire = piernas({}, -45, 75, -20, 55, 0.3)
    brazos(aire, -40, -60, -20, -60, BAJA + 20)
    aire["spine_02"] = _rot(X, 6)
    acciones.append(poses(rig, "saltar", [(1, aire), (31, aire)]))

    # morir: se doblan las rodillas y cae de espaldas (1.2 s)
    flojo = piernas({}, -25, 50, -15, 40)
    brazos(flojo, -20, -30, -10, -30, BAJA + 10)
    flojo["spine_02"] = _rot(X, -10)
    flojo["head"] = _rot(X, -30)
    flojo["_bajar"] = 0.10

    def tumbado(angulo):
        r = _rot(X, angulo)
        t = piernas({}, -10, 20, 5, 15)
        brazos(t, -10, -20, 0, -10, BAJA + 30)
        t["spine_02"] = _rot(X, -10)
        t["head"] = _rot(X, -15)
        t = {k: r @ v for k, v in t.items()}
        t["Root"] = r
        t["_bajar"] = 0.0
        return t
    acciones.append(poses(rig, "morir", [(1, dict(reposo)), (9, flojo), (22, tumbado(-60)), (30, tumbado(-88)), (36, tumbado(-88))]))

    # ---------------------------------------------------------------- armas de dos manos y disparo
    def con(t, **extra):
        t = dict(t)
        t.update(extra)
        return t

    def juntas(t, ade_l, codo_l, ade_r, codo_r, cierra_l=24.0, cierra_r=24.0, ante=1.7):
        """Brazos al frente que se cierran hacia el centro (para agarrar algo con las dos manos).
        cierra: grados que el brazo gira hacia el centro; el antebrazo gira 'ante' veces eso."""
        t["upperarm_l"] = _rot(Z, -cierra_l) @ _rot(X, ade_l) @ _rot(Y, BAJA)
        t["upperarm_r"] = _rot(Z, cierra_r) @ _rot(X, ade_r) @ _rot(Y, -BAJA)
        t["lowerarm_l"] = _rot(Z, -cierra_l * ante) @ _rot(X, ade_l + codo_l) @ _rot(Y, BAJA)
        t["lowerarm_r"] = _rot(Z, cierra_r * ante) @ _rot(X, ade_r + codo_r) @ _rot(Y, -BAJA)
        return t

    # quieto_dos: lanza, pico o vara agarrados con las dos manos frente a la cintura
    dos = juntas({}, -28, -52, -24, -58)
    dos["spine_02"] = _rot(X, 3)
    acciones.append(poses(rig, "quieto_dos", [(1, dos), (31, con(dos, spine_02=_rot(X, 4.5))), (61, dos)]))

    # golpe_dos: echar el arma atrás y clavarla al frente con las dos manos (0.7 s)
    atras = juntas({}, 8, -100, 14, -105, 14, 18)
    atras["spine_02"] = _rot(X, -6) @ _rot(Z, -16)
    piernas(atras, -8, 14, 14, 12)
    estocada = juntas({}, -78, -10, -72, -14, 18, 14, 1.3)
    estocada["spine_02"] = _rot(X, 16) @ _rot(Z, 10)
    piernas(estocada, -42, 55, 22, 22)
    estocada["_bajar"] = 0.1
    acciones.append(poses(rig, "golpe_dos", [(1, dos), (7, atras), (11, estocada), (15, estocada), (21, dos)]))

    # disparar: pistola con el brazo derecho estirado al frente; culatazo hacia arriba (0.4 s)
    apunta = brazos({}, -10, -15, -84, -4)
    apunta["upperarm_r"] = _rot(Z, 8) @ apunta["upperarm_r"]
    apunta["lowerarm_r"] = _rot(Z, 8) @ apunta["lowerarm_r"]
    apunta["spine_02"] = _rot(Z, 8)
    retroceso = con(apunta)
    retroceso["upperarm_r"] = _rot(Z, 8) @ _rot(X, -96) @ _rot(Y, -BAJA)
    retroceso["lowerarm_r"] = _rot(Z, 8) @ _rot(X, -114) @ _rot(Y, -BAJA)
    retroceso["spine_02"] = _rot(X, -4) @ _rot(Z, 8)
    acciones.append(poses(rig, "disparar", [(1, apunta), (3, retroceso), (12, apunta)]))

    # quieto_rifle y disparar_rifle: el rifle cruzado; al disparar, al hombro con la izquierda en el cañón
    rifle_bajo = juntas({}, -38, -42, -18, -70, 30, 10, 1.5)
    rifle_bajo["spine_02"] = _rot(X, 3)
    acciones.append(poses(rig, "quieto_rifle", [(1, rifle_bajo), (31, con(rifle_bajo, spine_02=_rot(X, 4.5))), (61, rifle_bajo)]))
    rifle_arriba = juntas({}, -70, -14, -40, -80, 30, 16, 1.2)
    rifle_arriba["spine_02"] = _rot(Z, 12)
    rifle_golpe = juntas({}, -74, -18, -36, -88, 30, 16, 1.2)
    rifle_golpe["spine_02"] = _rot(X, -7) @ _rot(Z, 12)
    acciones.append(poses(rig, "disparar_rifle", [(1, rifle_arriba), (3, rifle_golpe), (15, rifle_arriba)]))

    rig.animation_data.action = None
    return acciones


# ================================================================ principal

def main():
    _argumentos()
    preparar_mpfb()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    preparar_mpfb()
    bpy.context.scene.render.fps = 30
    config = json.load(open(FORMAS, encoding="utf-8"))
    raiz = LocationService.get_mpfb_data("targets")

    h = HumanService.create_human()
    poner_macros(h, BASE)
    base = mezcla(h)
    print("Humano base: %d vértices" % len(base))

    deltas = {}
    for forma in config["formas"]:
        print("Forma", forma["nombre"])
        if "macro" in forma:
            deltas[forma["nombre"]] = delta_macro(h, base, forma)
        else:
            deltas[forma["nombre"]] = delta_objetivo(h, base, forma, raiz)
    poner_macros(h, BASE)

    rig = HumanService.add_builtin_rig(h, "game_engine")
    rig.name = "Esqueleto"
    h.name = "Humano"

    # Las shape keys de MPFB se reemplazan por las nuestras sobre el cuerpo base
    h.active_shape_key_index = 0
    for k in list(h.data.shape_keys.key_blocks)[::-1]:
        h.shape_key_remove(k)
    for i, v in enumerate(h.data.vertices):
        v.co = base[i]
    h.shape_key_add(name="Basis")
    for nombre, delta in deltas.items():
        k = h.shape_key_add(name=nombre, from_mix=False)
        k.slider_min = -1.0
        k.slider_max = 1.0
        for i, p in enumerate(k.data):
            p.co = base[i] + delta[i]

    pintar_zonas(h, base, rig)

    # Los ojos se mueven con la cabeza
    cabeza = h.vertex_groups.get("head")
    for n in ("helper-l-eye", "helper-r-eye"):
        g = h.vertex_groups.get(n)
        if g and cabeza:
            ids = [v.index for v in h.data.vertices if any(e.group == g.index for e in v.groups)]
            cabeza.add(ids, 1.0, "REPLACE")

    # Fuera la geometría de ayuda (salvo los ojos) y el modificador que la ocultaba
    ayuda = {h.vertex_groups[n].index for n in ("HelperGeometry", "JointCubes") if n in h.vertex_groups}
    ojos = {h.vertex_groups[n].index for n in ("helper-l-eye", "helper-r-eye") if n in h.vertex_groups}
    bpy.context.view_layer.objects.active = h
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="DESELECT")
    bpy.ops.object.mode_set(mode="OBJECT")
    for v in h.data.vertices:
        grupos = {e.group for e in v.groups}
        v.select = bool(grupos & ayuda) and not (grupos & ojos)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.delete(type="VERT")
    bpy.ops.object.mode_set(mode="OBJECT")
    for m in list(h.modifiers):
        if m.type == "MASK":
            h.modifiers.remove(m)
    for g in list(h.vertex_groups):
        if g.name.startswith(("helper", "joint", "Helper", "Joint")) or g.name in ("body", "Left", "Right", "Mid"):
            h.vertex_groups.remove(g)
    for p in h.data.polygons:
        p.use_smooth = True
    print("Humano final: %d vértices, %d formas" % (len(h.data.vertices), len(deltas)))

    animaciones(rig)

    os.makedirs(os.path.dirname(SALIDA), exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    for o in (h, rig):
        o.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=SALIDA, export_format="GLB", use_selection=True,
        export_skins=True, export_morph=True, export_morph_normal=True,
        export_animations=True, export_animation_mode="ACTIONS",
        export_yup=True, export_apply=False)
    print("Exportado:", SALIDA)


main()
