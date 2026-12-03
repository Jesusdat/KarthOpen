# Apariencia (kit)

Sistema de apariencia de personajes para el creador de personajes. Es genérico: no sabe nada de Karth y se puede copiar a otro juego (por ejemplo, el open world de Karth).

- `receta.gd` (`RecetaApariencia`): valida y resuelve una **receta** (un diccionario chico que dice cómo se ve un personaje) contra un **catálogo** (lo que permite el juego).
- `apariencia.gd` (`Apariencia`): aplica una receta resuelta a un modelo 3D (shape keys, piezas en huesos, parámetros del shader y colores).

## Uso

```gdscript
var cat := {...}                                   # el catálogo del juego (en Karth: datos/apariencia.cfg)
var receta := RecetaApariencia.validar(lo_que_llego, cat)
Apariencia.aplicar(modelo, RecetaApariencia.resolver(receta, cat))
# o, si el juego decide dónde va cada color:
Apariencia.aplicar(modelo, RecetaApariencia.resolver(receta, cat), func(canal, color): ...)
```

## Receta

| Campo | Qué es |
| --- | --- |
| `v` | Versión del formato (hoy 1). |
| `cuerpo` | Malla base (debe estar en `cuerpos` del catálogo). |
| `piezas` | Ranura → opción. Cada opción del catálogo es una ruta a una escena (`.glb`/`.tscn`) o `""` (nada). |
| `formas` | Nombre del shape key → peso, dentro del rango del catálogo. |
| `colores` | Canal → índice en la lista de colores del catálogo. |
| `shader` | Parámetro del material → valor, dentro del rango del catálogo. |
| `semilla` | Número que agrega variaciones chicas (`azar` en el catálogo). La misma semilla da lo mismo en todas las máquinas. |

`validar()` nunca falla: lo que falte toma su valor por defecto y lo que no esté en el catálogo se quita. Por eso un juego puede tener un catálogo con más cosas (el open world) y otro con menos (Karth) usando el mismo formato.

## Catálogo

```gdscript
{
  "cuerpos": ["base"],
  "formas": {"altura": {"min": 0.0, "max": 1.0, "def": 0.5, "azar": 0.04}},
  "piezas": {"cabeza": {"hueso": "Head", "opciones": {"base": "", "c02": "res://.../c02.glb"}}},
  "colores": {"piel": [Color(...), Color(...)]},
  "shader": {"micelio": {"min": 0.0, "max": 1.0, "def": 0.3, "azar": 0.1}},
}
```

## En Blender

- **Formas:** shape keys en la malla del cuerpo, con el mismo nombre que en el catálogo. Godot los importa como blend shapes desde el `.glb`.
- **Piezas:** cada pieza en su propio `.glb`, con el origen donde se pega al hueso. El hueso se nombra en el catálogo (`hueso`). Si el modelo no tiene ese hueso, la pieza se pone en la raíz.
- **Colores:** en Karth, un material cuyo nombre empiece con el canal (por ejemplo `armadura`) toma ese color (ver `modelos/modelo_glb.gd`, `ZONAS`).
