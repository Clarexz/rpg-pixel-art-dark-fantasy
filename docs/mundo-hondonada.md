# La Hondonada con relieve (mundo.3) y sus lugares (mundo.4)

## Qué es

La primera zona "de verdad" del plano aprobado (`plano-hondonada-borrador.png`):
un valle de unos 230 x 320 m armado **por código**, con la misma técnica que la
[prueba de paisaje](mundo-paisaje.md). Es el esqueleto del relieve; los edificios
y los detalles vienen en las siguientes builds.

No reemplaza a nada: la Hondonada vieja (con GridMap) y la prueba de paisaje
siguen igual.

## Cómo llegar

**Ajustes > Zona > "Hondonada (plano nuevo)"** (es el 4º botón). El juego sigue
empezando en la Hondonada de siempre.

## Qué hay (mundo.3)

Medidas en metros. X = este (+) / oeste (-); Z negativo = norte. Las elipses del
plano se dan por sus **radios**.

- **La Loma** (inicio): meseta a +12 m centrada en (0, -12). Apareces en
  (0, -4.5) mirando al norte; desde ahí se ve todo el valle y la Ciudadela.
- **La bajada**: de +12 a 0 entre Z -40 y Z -80, pendiente caminable (máx. ~24°).
- **El pueblo**: zona plana a ~0 cerca de (21, -90). Desde mundo.4 tiene casas (ver abajo).
- **El Otero**: loma de +10 m en (12, -159) con laderas suaves. Tapa la vista de
  la Fundición desde la Loma (regla del triángulo; ver "Dudas" abajo).
- **Bosque quemado** (oeste): suelo irregular (+1 a +3 m) y unos 260 árboles muertos.
- **La Fundición** (este): explanada plana a +4 m con suelo de escoria oscura.
  Desde mundo.4 tiene la nave, las chimeneas y el portón (ver abajo).
- **Estanque de escoria**: hundido 1.5 m en (-39, -90), con agua gris y aceitosa.
- **Paredes del valle**: pasando |X| ≈ 105 m el suelo sube casi vertical hasta
  más de +50 m; no se pueden escalar. En la pared este, cerca de (105, -132), hay
  una **boca de mina cerrada** (un arco oscuro de cajas, sin entrada).
- **Cuesta al norte**: del Otero al muro el suelo sube suave de 0 a +6 m.
- **Muro de ceniza** (norte, Z -250 a -275): pared gris pálida de ~33 m con
  colisión, bruma y ceniza flotando. Es el nodo `AshWall`
  (`ash_wall.gd`); su método `open()` lo esconde y le quita la colisión (se
  usará en mundo.5).
- **Caminos** (4 m de ancho, hundidos ~0.45 m): el principal en zigzag de la
  Loma al muro, la rama al bosque y la rama a la Fundición. Se pintan en el
  shader con la distancia a una polilínea (`polyline_distance` en el builder).
- **La Ciudadela**: muy lejos al norte (Z -1000), una torre-catedral colosal casi
  negra con agujas escalonadas y una campana ámbar tenue en lo alto. Son 2 mallas y
  un resplandor; su material ignora la niebla y se desvanece hacia el cielo por
  abajo. Es el nodo `Citadel`.
- **5 enemigos** reales (`enemies/enemy.tscn`, pelean de verdad) pero dibujados
  como **bloques rojos** (`placeholder_block` en `enemy.gd`): 4 carroñeros y
  un gólem de escoria en el patio de la Fundición. Sin Lobo. Te persiguen en línea
  recta (no hay navmesh).

## Qué añade mundo.4 "lugares"

Todo con formas simples (cajas y prismas), sin arte final. Cada lugar junta su
geometría en **una sola malla** con color por vértice, y las colisiones son cajas
(`StaticBody3D` + `BoxShape3D`). Todo sale de `lugares_builder.gd`.

- **La Plaza**: explanada plana a 0 m en (18, -108), radio 10 m (se funde con el
  terreno en 4 m más), con suelo de **losas** pintado en el shader del terreno.
- **El pueblo en ruinas**: ~14 casas de 5 a 7.5 m de lado y 4 a 6 m de alto, en
  grupo alrededor de la Plaza y en la elipse del pueblo. Un tercio con techo a dos
  aguas casi negro, un tercio con medio techo y muro caído, un tercio sin techo
  y con muros rotos. Las calles entre casas miden 4 m o más; ninguna casa tapa el
  camino, el estanque, los atajos ni a los enemigos (27, -72) y (6, -95) (4 m
  libres). La colocación es determinista (semilla fija). Cada casa es un
  `StaticBody3D` `House01...` en el nodo `Village` con una caja de colisión.
- **La Fundición** (nodo `Foundry`): nave de 30 x 18 m y 12 m de alto con techo
  inclinado (16 m atrás), de ladrillo quemado, sobre la explanada de (78, -201),
  girada para que su fachada mire al patio del gólem (suroeste). Tres chimeneas
  (`Chimney1..3`, de 28, 34 y 31 m) con humo gris (`CPUParticles3D`, 14
  cartelitos cada una). El portón (`FoundryGate`, `foundry_gate.gd`) está cerrado,
  con colisión y `open()` (esconde y quita la colisión; hoy nadie lo llama). Rendijas
  y ventanas altas con un brillo naranja tenue (malla sin luz).
- **El Escorial** (cresta de escoria): 22 m de alto, de x 52 al acantilado este y
  centrada en z -172.5, con laderas casi verticales (no se sube), pintada de escoria
  oscura en el shader. Tapa la nave de la Fundición desde la Loma (medido: ~1% de la
  nave visible desde el inicio; desde la cima del Otero junto al campanario se ve ~68%),
  pero las chimeneas y el humo asoman por encima. Dos tajos la cruzan: el del camino
  a la Fundición, estrecho (5 m) y **en codo** (así no se ve a través), que arranca junto
  al gólem (54, -159); y uno recto en x = 96 para el atajo este. La Fundición se
  puede rodear por el norte del Escorial (sin tajo); el cerro solo la oculta a la vista.
- **El campanario roto** (nodo `BellTower`) en la cima del Otero (12, -159): torre de
  piedra de 4 x 4 m y ~12 m con la cima quebrada (pilares de alturas distintas y una
  losa inclinada), colisión, y una campana caída de lado al pie.
- **Piedras-ancla** (2, solo visuales; `anchor_stone.gd`): monolito de 1.2 x 2.8 m con
  vetas ámbar y un círculo de piedras bajas; grupo `anchor_stone` y `anchor_id`
  (`&"loma"` en (8, -13) y `&"plaza"` en (18, -108)). Sin lógica de descanso. Llevan una
  `OmniLight3D` pequeña y cálida.
- **Relieve de la Loma**: los bordes oeste y este de la Loma y su cara sur ahora caen
  como un **escalón empinado** de 12 m (no se sube). Solo se baja caminando por el
  camino principal en zigzag (`_loma_south` en `hondonada_builder.gd`; su pendiente
  máxima ronda los 30°).

### Cómo funcionan los atajos

La idea: desde la Loma no puedes bajar por ahí; cuando llegas por el valle hasta el
pie del atajo, abres la reja y desde entonces es un camino corto de vuelta a la Loma.

- **Senderos** (1 m de medio ancho, más tenues que el camino principal; se pintan en
  el shader con los uniforms `sc_segs`): el oeste va de (-12, -180) por (-33, -132)
  rodeando el estanque hasta el pie de la escalera en (-24, -62); el este va de
  (88, -192) por el tajo del Escorial (96, -184 a -158) y (66, -108) hasta (44, -62).
- **Escaleras**: la rampa es el propio suelo (sale de `height_at`, así la colisión es
  la del terreno) de 12 m de subida en ~25 m (27° de pendiente), con peldaños de piedra
  solo visuales encima y parapetos con colisión a cada lado. La oeste sube a (-24, -38);
  la este a (36, -38).
- **Rejas** `ShortcutGateWest` y `ShortcutGateEast` (`shortcut_gate.gd`), al pie de
  cada escalera. Su +Z local mira al lado del valle, donde hay un `Area3D`
  (`ValleyTrigger`). Cuando el jugador entra en esa zona la reja se abre sola
  (`open()`: se esconde, pierde la colisión y emite `opened`). `touch_from(pos)`
  solo abre si `pos` está del lado del valle. Desde arriba no hay forma de abrirla.
  Queda abierta mientras dure la sesión (no hay guardado todavía).

## Cómo está hecho

Todo vive en `world/zones/hondonada_plano/`:

| Archivo | Qué hace |
|---|---|
| `hondonada_plano.tscn` | La zona: Builder, PlayerStart y los 5 enemigos. |
| `hondonada_plano_zone.tres` | Ficha (id `hondonada_plano`) con la paleta del paisaje. |
| `hondonada_builder.gd` | `HondonadaBuilder` (hereda de `PaisajeBuilder`): fórmula del relieve `height_at`, malla + colisión, caminos, árboles, estanque, mina, muro y Ciudadela. |
| `lugares_builder.gd` | `LugaresBuilder` (mundo.4): pueblo, Fundición, campanario, piedras-ancla y atajos. |
| `lugares_geom.gd` | `LugaresGeom`: ayudas para juntar cajas y prismas en una malla. |
| `foundry_gate.gd`, `shortcut_gate.gd`, `anchor_stone.gd` | El portón, las rejas de los atajos y la piedra-ancla. |
| `hondonada_terrain.gdshader` | Pinta el suelo: pasto, camino, roca, ceniza y escoria. |
| `citadel.gdshader` | Color de la Ciudadela (sin niebla, degradado a bruma). |
| `ash_wall.gd` | El muro con `open()`. |

El Builder también pone el `PlayerStart` y a los enemigos sobre el suelo: en la
escena solo importan sus coordenadas (x, z).

Rendimiento: malla de 2 m (~24 mil vértices), árboles en un solo MultiMesh, sin
sombras. Pocas llamadas de dibujo: medido en el renderer Compatibility a 225x480,
entre ~10 y ~40 por vista (la vista aérea alta es la peor).

## Qué falta

- **mundo.5**: más detalle de suelo y el muro de ceniza que se abre (el portón de la
  Fundición y `AshWall.open()` ya existen; falta quien los llame).
- Piedras-ancla con lógica de descanso (otro equipo) y guardar qué rejas están abiertas.

## Dudas / notas

- El Otero solo no tapa la nave desde la Loma (no está en la línea y mide 10 m), por
  eso existe el Escorial. Su borde oeste empieza en x 52 (más al oeste taparía la vista
  desde el Otero). La prueba mide ambas vistas con una rejilla de 75 puntos de la nave.
- El escalón de la Loma es de 12 m (toda su altura), no de 6-8 m, para que no se
  pueda subir por ningún lado; las escaleras quedaron más largas (~25 m) para que
  la rampa sea caminable.
- El sendero oeste rodea el estanque en vez de cruzarlo, y las escaleras empiezan en
  (-24, -62) y (44, -62) (no en z -45 / -36) para tener espacio de rampa.
- El muro mide X ±112 (no ±100) para sellar contra los acantilados.
- Las capturas de referencia están en `/mnt/project-files/mundo/mundo3/` y
  `/mnt/project-files/mundo/mundo4/`.
