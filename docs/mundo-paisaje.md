# Prueba de paisaje (mundo.1)

## Qué es

Una zona de prueba con un **paisaje abierto de verdad**: una loma donde
empiezas, un camino que baja a un valle con aldea en ruinas y agua, colinas al
norte, un castillo lejano, árboles, antorchas con fuego animado, brasas en el
aire, cielo de atardecer y niebla. Es para contestar una pregunta: *¿se siente
bien un mundo así, con pixel art, en tu celular?* Todavía no es una zona del
juego final.

Tiene 5 enemigos comunes (carroñeros y gólems, sin rivales) repartidos junto al
camino en la bajada y en el valle, para probar el combate al aire libre. No hay
mapa de navegación: en campo abierto te persiguen en línea recta.

## Cómo llegar

**Ajustes > Zona > "Prueba de paisaje".** Hay un botón por zona (Hondonada de
ceniza, Campo de pruebas, Prueba de paisaje); el de la zona donde estás aparece
apagado. El juego sigue empezando en la Hondonada.

## Terreno con relieve vs. GridMap

El resto de las zonas se arman con **GridMap** (bloques de 2 m, como piezas de
Lego): cómodo para ruinas y pasillos, pero todo es escalones y rampas.

El paisaje usa un **terreno por fórmula**: una función `height_at(x, z)` dice
qué tan alto es el suelo en cada punto. De ella salen dos cosas:

- la **malla** que ves (una rejilla de puntos cada 2 m, unidos en triángulos), y
- la **colisión** que pisas (un `HeightMapShape3D`, que es la misma rejilla de
  alturas).

Como las dos salen de la misma lista de alturas, lo que ves es lo que pisas.
Analogía web: en vez de pegar una imagen, generas el `<canvas>` desde una
función. Todo se arma por código en `world/zones/paisaje/paisaje_builder.gd`
cuando entras a la zona (nada pesado guardado en el repo). Cuatro paredes
invisibles en los bordes impiden caerse del mundo.

El color del suelo lo pinta un shader (`terrain.gdshader`) con parches de
32x32 píxeles (pasto, camino, roca, ceniza) y luz por bandas, sin degradados,
para que parezca pixel art. Los árboles son carteles que giran hacia ti, todos
dibujados en una sola llamada (MultiMesh); eso es lo que permite tener 600
sin que el celular sufra.

## Paleta por zona (LUT)

Después de pixelar la imagen, una zona puede forzar una **paleta fija** de 38
colores (el look "juego de 16 bits"). Cómo funciona:

1. `ZoneData.palette_lut` (en el `.tres` de la zona) apunta a una imagen. Si es
   vacío, la zona no cambia (como la Hondonada).
2. Al cargar la zona, `World` llama a `Graphics.set_palette_lut(...)`.
3. `Graphics` activa un shader (`core/graphics/palette_lut.gdshader`) sobre la
   imagen chiquita: le suma un tramado de puntitos (dither Bayer) y busca cada
   color en la LUT.

La **LUT** es una tabla precalculada: "para este color, el color más parecido
de la paleta". Está guardada como imagen de 1024x32 (32 rebanadas de 32x32).
Analogía web: un `Map` precalculado en vez de buscar en 38 colores en cada
píxel de cada cuadro.

Si cambias la paleta, edita la lista en `tools/art/build_palette_lut.gd` y corre:

```
godot --headless --path . -s tools/art/build_palette_lut.gd
```

La paleta solo se aplica con el 3D pixelado (en "Nativa" no).

## Antorchas y créditos

El fuego de las antorchas es un sprite animado de **pixelfx** (licencia MIT):
`assets/fx/torch.png`, con su licencia en `assets/fx/LICENSE-pixelfx.txt`.
Son 60 cuadros a 30 por segundo. Hay que conservar ese archivo de licencia en
el repo. El suelo cerca de cada antorcha brilla (el shader recibe sus
posiciones).

## Qué probar en el celular

1. ¿Se siente **pixel art**? Bordes cuadrados, tramado, colores de la paleta.
2. **FPS** en el monitor de rendimiento (arriba a la izquierda): intenta ver
   si se mantiene fluido, mirando al valle (lo más pesado) y de espaldas.
   Prueba con otras alturas de píxel en Ajustes > Gráficos.
3. **Camina el camino** de la loma al valle y hasta las colinas.
4. **Sube y baja lomas**: que no te atores, no flotes ni te hundas, y que los
   bordes del mundo te frenen.
5. Acércate a un enemigo: ¿te persigue por la pendiente y entra el duelo?
6. ¿Aparecen las brasas y el fuego animado de las antorchas?

Si algo va lento, dinos el modelo del celular y los FPS: hay palancas fáciles
(menos árboles, menos brasas, sin luces de antorcha, sin sombras).
