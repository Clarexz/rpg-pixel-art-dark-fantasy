# La Hondonada con relieve (mundo.3)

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
- **El pueblo**: zona plana a ~0 cerca de (21, -90). Todavía sin casas.
- **El Otero**: loma de +10 m en (12, -159) con laderas suaves. Tapa la vista de
  la Fundición desde la Loma (regla del triángulo; ver "Dudas" abajo).
- **Bosque quemado** (oeste): suelo irregular (+1 a +3 m) y unos 260 árboles muertos.
- **La Fundición** (este): explanada plana a +4 m con suelo de escoria oscura.
  Todavía sin chimeneas ni edificios.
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

## Cómo está hecho

Todo vive en `world/zones/hondonada_plano/`:

| Archivo | Qué hace |
|---|---|
| `hondonada_plano.tscn` | La zona: Builder, PlayerStart y los 5 enemigos. |
| `hondonada_plano_zone.tres` | Ficha (id `hondonada_plano`) con la paleta del paisaje. |
| `hondonada_builder.gd` | `HondonadaBuilder` (hereda de `PaisajeBuilder`): fórmula del relieve `height_at`, malla + colisión, caminos, árboles, estanque, mina, muro y Ciudadela. |
| `hondonada_terrain.gdshader` | Pinta el suelo: pasto, camino, roca, ceniza y escoria. |
| `citadel.gdshader` | Color de la Ciudadela (sin niebla, degradado a bruma). |
| `ash_wall.gd` | El muro con `open()`. |

El Builder también pone el `PlayerStart` y a los enemigos sobre el suelo: en la
escena solo importan sus coordenadas (x, z).

Rendimiento: malla de 2 m (~24 mil vértices), árboles en un solo MultiMesh, sin
sombras. Pocas llamadas de dibujo.

## Qué falta

- **mundo.4**: casas del pueblo, Fundición (chimeneas y edificios), piedras-ancla,
  atajos que regresan a la Loma.
- **mundo.5**: más detalle de suelo y el muro de ceniza que se abre.

## Dudas / notas

- Probado: desde el punto de inicio solo se ve 2 de 156 puntos de la explanada de la
  Fundición (tapada por la cuesta y el Otero). Si las chimeneas altas de mundo.4
  deben quedar ocultas también, habrá que revisarlo entonces.
- El muro mide X ±112 (no ±100) para sellar contra los acantilados.
- Las capturas de referencia están en `/mnt/project-files/mundo/mundo3/`.
