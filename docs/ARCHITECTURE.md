# Arquitectura — Operación Halcón

Describe el juego tal como está; los cambios previstos están en `docs/ROADMAP.md`.

## Escena

`main.tscn` es un único `Node3D` con `scripts/main.gd` (`Main`). Todo lo demás se crea por código:

```
Main (Node3D)                    raíz: crea todo, reparte el input y llama a los sistemas en orden
├── World (Node3D)               cielo, relieve, ciudad, edificios, farolas, árboles, base, aeródromo, haz del objetivo
├── Sfx (Node)                   efectos, bucles y música
├── Effects (Node3D)             trazadoras, explosiones, bengalas
├── Driving (Node)               subir y bajar de vehículos; `vehicle` es el que conduces
├── Combat (Node)                disparo del jugador, daño recibido, bajas y marcas del HUD
├── AirDefense (Node)            baterías antiaéreas y misiles en vuelo
├── HalconMission (Node)         la misión: objetivo, haz de luz y mensajes de `MissionState`
├── GameAudio (Node)             bucles según el juego (motores, alarma, aviso de misil)
├── DevTools (Node)              argumentos de desarrollo (--play, --at, --shot…)
├── Player (CharacterBody3D)
├── Car × 5 (Vehicle)
├── Jet × 2 (Vehicle)
├── Soldier × 18 (CharacterBody3D)
├── Missile (Node3D)             se crean al disparar una batería
├── CameraRig (Camera3D)         orbital a pie y en coche, persecución en el caza, sacudida
├── Gps (Node)                   ruta por las calles al objetivo o al destino marcado
├── RailTraffic (Node)           cercanías: los trenes y las barreras de los pasos a nivel
│   └── Train × 2 (Node3D)       tres coches (`AnimatableBody3D`) que siguen la vía
├── DayNight (Node)              hora del juego: sol, luna, cielo, ventanas y luces de farolas
├── CanvasLayer → Hud (Control)  incluye el radar (`Radar`)
├── CanvasLayer (capa 10) → Menu, MapScreen  menús y mapa a pantalla completa
└── LoadingScreen (CanvasLayer)  solo mientras se construye la isla
```
- El norte es **-Z** y el frente de todos los actores también. Un giro (yaw) positivo gira a la izquierda.
- Tipado estático obligatorio: `project.godot` trata `untyped_declaration` como error, así que `./tools/check.sh` falla si falta un tipo.

## Tres piezas por actor

| Actor | Nodo (aplica) | Lógica pura (decide, con tests) | Datos (`.tres`, se ajustan en el editor) |
|---|---|---|---|
| Jugador | `Player` | `PlayerLogic` | `PlayerData` → `data/player.tres` |
| Coche | `Car` (hereda de `Vehicle`) | `CarLogic` | `CarData` → `data/car.tres` |
| Caza | `Jet` (hereda de `Vehicle`) | `JetLogic` | `JetData` → `data/jet.tres` |
| Soldado | `Soldier` | `SoldierLogic` | `SoldierData` → `data/soldier.tres` |
| Misil y baterías | `Missile` (y `AirDefense`) | `MissileLogic` | `MissileData` → `data/missile.tres` |
| Tren | `Train` (y `RailTraffic`) | `TrainLogic` | `TrainData` → `data/train.tres` |
| Misión | `HalconMission` | `MissionState` | constantes en `MissionState` |
| Mundo | `World` | funciones estáticas de `World` (`in_base`, `dest_distance`, `clear_spot`) | constantes en `World` |

- `Vehicle` (`scripts/vehicle.gd`) es la base de coche y caza: `is_jet`, `driver`, `dead`, `hp`, `speed`, `enter_range`, `can_exit()`, `hurt()`, `controlled()` y `resolve_bumps()` (atropellos y choques).
- `Build` (`scripts/build.gd`): ayudas estáticas para crear mallas primitivas, materiales (con caché) y colisiones. `Build.extrude` hace un prisma a partir de un polígono convexo (alas, derivas, perfil del coche, tejados) y `Build.windows_mat` es el material de fachada con ventanas (textura generada, triplanar en coordenadas del mundo, una ventana cada 3 m).
- `Humanoid` (`scripts/humanoid.gd`): persona con esqueleto (`assets/models/person.glb`) del jugador y de los soldados (`build(soldado)`). `animate(velocidad, dt, apuntando)` coloca los huesos por código, sin animaciones grabadas: las piernas según la distancia andada (`Humanoid.swing`, con tests) y los brazos, al apuntar, con un codo calculado para que las manos lleguen al arma. El modelo del coche (`assets/models/car.glb`) son dos mallas, `Body` y `Wheel`; `Car` les pone los materiales por el nombre (`M_Paint`, `M_Glass`…). Los dos se regeneran con `tools/models/`.

## Misión

`MissionState` (`RefCounted`, en `Main.mission`) lleva la fase (`Stage`: `GET_CAR → GO_BASE → GET_JET → ESCAPE → WON`), las estrellas (`wanted`), la alarma (`base_alert`) y el final (`over`). `HalconMission` le llama `step(...)` cada fotograma de física con hechos ya calculados (¿vas en vehículo?, ¿en caza?, ¿dentro de la base?, cazas que quedan, distancia al aeródromo) y escucha sus señales (`alert_raised`, `jet_stolen`, `failed(reason)`, `completed`) para mostrar los mensajes. Los actores avisan con `main.mission.raise_alert()` y `main.mission.fail(...)`.

## Sistemas y quién llama a quién

`Main` es la raíz de composición: crea el mundo, los sistemas y los actores y no tiene lógica de juego propia. Cada sistema es un nodo hijo con una referencia `main` y un método `tick(...)` que `Main._physics_process` llama en este orden: `combat` → `driving` → `air_defense` (si la partida sigue) → `halcon` → `gps` → `rail` → `camera` → `day_night` → `game_audio` → `dev`. Los sistemas no tienen `_physics_process` propio, así el orden es explícito.

| Campo en `Main` | Clase | Qué hace |
|---|---|---|
| `camera` | `CameraRig` | `yaw`/`pitch`, `orbit(relativo)`, `snap_behind(v)`, `add_shake(x)` |
| `driving` | `Driving` | `vehicle`, `nearby()`, `interact()`, `enter(v)`, `exit()`, `eject(daño)` |
| `combat` | `Combat` | `player_shoot()`, `hurt_target(datos)`, `on_player_hurt()`, `kills`, `hit_t`, `hurt_t` |
| `effects` | `Effects` | `tracer`, `explosion(pos, radio)`, `flares` |
| `air_defense` | `AirDefense` | baterías, `missiles`, `drop_flares`, `nearest_missile()` |
| `halcon` | `HalconMission` | `objective_pos()`, `objective_text()`, mensajes de fin |
| `day_night` | `DayNight` | `hour`, `apply()` (lógica en `DayNightLogic`, datos en `data/day_night.tres`) |
| `rail` | `RailTraffic` | `trains`, `closed` (pasos a nivel cerrados); mueve las barreras de `World.railway` |
| `gps` | `Gps` | `route`, `set_waypoint(p)`, `clear_waypoint()`, `destination()` (usa `RoadRouter`) |
| `game_audio` | `GameAudio` | bucles de sonido |
| `dev` | `DevTools` | ayudas de desarrollo |

`Main` conserva solo consultas comunes: `vehicle` (atajo a `driving.vehicle`), `game_over`, `elapsed`, `vehicles()`, `target_node()`, `target_pos()`, `heading()`, y las listas `player`, `cars`, `jets`, `soldiers`.

- **Señales hacia arriba:** `MissionState` → `HalconMission` → `Hud`.
- **Llamadas hacia abajo:** `Main` crea los actores y les pasa `main`. Los actores piden efectos y consultas al sistema que toca (`main.effects.explosion`, `main.combat.hurt_target`, `main.driving.eject`, `main.air_defense.drop_flares`…). Es un acoplamiento aceptado mientras haya una sola escena.
- `Main` se ejecuta después de los actores (`process_physics_priority = 10`) para que la cámara vea posiciones ya actualizadas.
- `Hud` lee el estado de `Main` y sus sistemas cada fotograma.

## Día y noche

`DayNight` avanza la hora (un día dura `day_minutes` minutos reales; empieza a `start_hour`) y en cada fotograma ajusta el sol (altura y rumbo), la luna, los colores del cielo y de la niebla, la luz ambiente, el brillo y las ventanas encendidas. De noche, un grupo de `OmniLight3D` (`lamp_lights`) se coloca cada 0,5 s en las farolas más cercanas a la cámara (`World.lamp_positions`); el resto de farolas y los neones solo brillan (material sin luz). El HUD muestra la hora. `--hour=21.5` fija la hora para probar.

## Interfaz

- `UiStyle` (`scripts/ui_style.gd`): colores, fuentes propias (variaciones en negrita y cursiva de la fuente de Godot), iconos dibujados por código (estrella, pistola, coche, avión, flecha, lugares) y el tema de los menús. Sin fuentes ni imágenes externas.
- `Hud` lo dibuja todo en `_draw`: caja de ayuda (consejos y avisos con `flash`), estrellas, arma, tiempo y bajas, salud y vehículo bajo el radar, nombre de la zona y velocímetro (o instrumentos del caza), objetivo como subtítulo, mira dinámica, marca de impacto, indicador de por dónde te disparan (`Combat.hit_from`), aviso de misil y franja de fin de misión (`big`).
- `Radar` (`scripts/radar.gd`): círculo recortado con `clip_children`; gira con la cámara y se aleja con la velocidad. `MapDraw` (`scripts/map_draw.gd`) pinta la isla con una transformación mundo → pantalla; lo comparten el radar y `MapScreen`.
- `MapScreen` (`scripts/map_screen.gd`): mapa a pantalla completa (M o desde la pausa; pausa el juego). Arrastrar/WASD mueve, rueda/± acerca, clic marca destino en `Gps`, clic derecho lo quita.
- `RoadRouter` (`scripts/road_router.gd`, tests en `tests/test_road_router.gd`): A* sobre el grafo de calles con coste por tipo de vía. `Gps` recalcula la ruta cada 0,4 s; en el caza no hay ruta y a pie solo si el destino está a más de 250 m.
- `LoadingScreen`: un consejo al azar mientras `Main._ready` construye la isla (espera dos fotogramas para que se vea; los tests, con `show_menu = false`, no la usan).

## Menús y opciones

- `Menu` (`scripts/menu.gd`) tiene `process_mode = ALWAYS` y es quien pone y quita la pausa del árbol: `open(MAIN | PAUSE)` pausa y suelta el ratón; `close()` reanuda y lo captura. Avisa a `Main` con señales (`play_pressed`, `restart_pressed`, `main_menu_pressed`). La pantalla de controles sale de `Menu.CONTROLS` y lee las teclas del InputMap.
- El menú usa el tema de `UiStyle`: columna a la izquierda sobre un degradado; detrás, `CameraRig.cinematic` sobrevuela la ciudad (su `_process` sigue con el juego en pausa).
- Opciones gráficas en `Settings` (`fullscreen`, `vsync`, `shadows`): `Settings.apply_display()` las aplica a la ventana y `World.apply_graphics()` a las sombras del sol (al cambiar, `Menu.options_changed`).
- `Main` abre el menú principal al arrancar, salvo al reiniciar (`Main.skip_menu`, estático), con argumentos de desarrollo o si `show_menu` es false (tests). Esc durante la partida abre la pausa.
- `Settings` (`scripts/settings.gd`, estático) guarda en `user://settings.cfg` la sensibilidad (`mouse_scale`), la dificultad y el mejor tiempo. La dificultad multiplica el daño de los soldados (`Combat.hurt_target`) y la recarga de las baterías (`AirDefense`).

## Sonido y efectos

- `Sfx` (`scripts/sfx.gd`, `process_mode = ALWAYS`) carga `assets/audio/sfx/*.ogg` y la música. Tres formas de sonar: `play` (sin posición), `play_at` (en un punto del mundo) y `set_loop` (motores, alarma, aviso de misil). `GameAudio.tick` ajusta los bucles cada fotograma; en pausa se detienen solos. Buses `SFX` y `Music` creados por código; `Sfx.apply_volume` aplica los volúmenes de `Settings`.
- Sacudida de cámara: `CameraRig.shake` (lógica en `CameraLogic`) mueve `Camera3D.h_offset`/`v_offset`. La suman las explosiones (según radio y distancia) y el daño al jugador.
- `Effects.explosion(pos, radio)`: bola de fuego y humo siempre; con radio ≥ 3 añade sonido, metralla y sacudida.
- `Vehicle.update_smoke` echa humo por debajo del 40 % de resistencia. `Hud` pinta un fogonazo rojo mientras `Combat.hurt_t` > 0.

## Input

Acciones en `project.godot`: `forward`, `back`, `left`, `right`, `sprint`, `jump`, `shoot`, `interact`, `flare`, `throttle_up`, `throttle_down`, `restart`, `map`. En el caza en tierra, `forward`/`back` son el acelerador; en vuelo, el morro.

## Capas de física (`Layers`)

| Bit | Nombre | Quién está |
|---|---|---|
| 1 | `WORLD` | suelo, edificios, valla, colinas |
| 2 | `PLAYER` | jugador |
| 4 | `VEHICLES` | coches y cazas |
| 8 | `SOLDIERS` | soldados |

Por ahora todos colisionan con todos (`Layers.ALL`). Los rayos (disparos, línea de visión, cámara) excluyen a quien los lanza. Los árboles no tienen colisión.

## Mundo (metros)

El mapa es una **isla** descrita como datos en `data/map/city.json`, que genera `tools/map/brisa.py` (Python; también dibuja `docs/map/plano.png`; reutiliza el grafo y la limpieza de calles de `tools/map/layout.py`, que generaba el mapa anterior). Vías a distinto nivel: `brisa.py` pone las autovías en su propio nivel del grafo; solo se unen a avenidas y carreteras (enlaces) y a las vías que acaban en ellas; en los demás cruces la autovía sube hasta dejar 7 m libres (`overpasses` en `city.json`: punto y tramos de arriba y abajo; `CityBuilder` pone tablero con colisión y muros, y `Terrain` baja el suelo bajo el paso). Los tramos que van más de 15 m bajo el terreno natural llevan `tunnel` (muros y techo). `city.json` no se edita a mano: se cambia el script y se vuelve a generar. La **red de calles** sí es a mano: `data/map/streets.json` lleva cada calle (id, nombre, tipo, barrio, puntos y si puede cruzar agua); `brisa.py` solo la cruza (cruces donde se tocan), le da altura y la comprueba: un final sin salida tiene que estar marcado como fondo de saco (`"end": "saco"` o `"start": "saco"`; van a `city.json` como `dead_ends` y lo vigila un test) y avisa si algún tramo pisa agua o un recinto o queda suelto. Además de calles y barrios, `city.json` lleva el relieve natural (rejilla de 20 m en base64, `CityMap.relief_at`), la altura de cada cruce (`node_y`, con la pendiente de cada tramo limitada según su tipo, nunca bajo el nivel del mar y, en los barrios, siguiendo la media del relieve a 100 m y suavizada entre cruces vecinos para que las rasantes no tengan jorobas; `CityMap.road_y`), los embalses y la posición de la base, el destino y las baterías (`World` desplaza la base, diseñada con su centro en (0, -1000), a donde diga el mapa).

- `CityMap` (`scripts/city_map.gd`, con tests en `tests/test_city_map.gd`): carga el JSON una vez (`CityMap.get_default()`) y responde consultas: `on_land`, `district_at`, `in_zone`, `road_clearance` (con índice espacial), `poi(id)`, `river_polygon()`. Las calles son un grafo: `nodes` (cruces) y `road_a`/`road_b`/`road_type`/`road_bridge`.
- `Terrain` (`scripts/terrain.gd`, tests en `tests/test_terrain.gd`): relieve en una rejilla de 10 m que cubre la isla, hecho como una explanación de obra civil (`build`). En el campo, el relieve natural (`CityMap.relief_at`) y, junto a cada calle, la altura de su calzada con arcén llano y un talud proporcional al desmonte o terraplén. En los barrios, el suelo de cada manzana es una superficie suave entre las calles que la rodean (media de las rasantes de las calles a menos de 70 m, pesada por la distancia a su acera; se funde con el campo en el borde del barrio). Bajo cada calle el suelo no sube de su rasante (salvo el de otra calzada, como el terraplén de una autovía), y la tierra de los barrios y junto a las calles no baja del nivel del mar. Para ir rápido, cada calle se recorre una vez y anota sus vértices cercanos (no se busca la calle más cercana de cada vértice). La tierra se ensancha 7 m hacia el agua para que la pendiente de la orilla quede fuera de calles y barrios. Malla en trozos de 64 celdas con colores por vértice (hierba, roca, arena, golf, marisma, parques, suelo de cada barrio, tierra en laderas) y colisión `HeightMapShape3D`. `surface(p)` es la altura a la que se apoya todo lo demás.
- `CityBuilder` (`scripts/city_builder.gd`): islotes (llanos, con borde y colisión), agua a y = -1 y fondo a y = -2,2. Todo lo plano (aceras, calzadas, cruces, pasos de cebra, marcas, pista del aeropuerto) va en **una sola malla** con colores por vértice, **apoyada en el relieve**: cada banda se trocea cada 4 m a lo largo y a lo ancho y sus puntos toman la altura del terreno, así que lo que se ve es lo que se pisa (la colisión es la del relieve). Solo los tramos sobre tablero (puentes, con 16 m de más, y los pasos elevados con su rampa) y los túneles van a la altura de su calzada. Cada cruce es un disco de asfalto con un anillo de acera alrededor del que se quitan los trozos que caen en alguna calzada (quedan las esquinas); las aceras y marcas de cada calle se cortan donde entran en la calzada de otra calle de sus cruces o en el disco del cruce. El material (`shaders/ground_layer.gdshader`) adelanta cada vértice unos centímetros hacia la cámara, más cuanto más arriba va la capa (acera < calzada < marcas, en el alfa del color): el relieve no asoma entre dos puntos del troceado y las capas no se pelean. Los puentes son cajas con colisión y barandillas, siempre horizontales.
- **Tren de cercanías.** `tools/map/rail.py` traza la línea (Villalba de la Sierra – La Fundición – Estación Central – El Puerto – Aeropuerto, 7,3 km) a partir de puntos de control y le da rasante: pendiente máxima del 4,5 %, andenes llanos de 110 m, pasos a nivel a la altura de la calle, 8,5 m libres sobre autovías y avenidas y 5,5 m sobre las calles; luego clasifica cada punto (cada 10 m) en `viaducto`, `tunel` o `suelo` y quita los edificios que pisa. En `city.json` va como `railway` (`pts` [x, z, y], `kind`, `stations`, `crossings`); `CityMap` lo lee en `rail_pts`/`rail_kind`/`rail_s`/`rail_stations`/`rail_crossings` y da `rail_point(s)`, `rail_segment(s)` y `rail_clearance(p)`. `Terrain` explana la vía a ras y en túnel como una calle más (`beds()`). `RailwayBuilder` (`World.railway`) construye doble vía, viaductos con pilas que no pisan calzadas, túneles artificiales, andenes con marquesina y rótulo y las barreras de los pasos a nivel (`gates`, `gate_crossing`, `gate_lights`), en trozos de ~400 m con distancia de dibujo. `TrainLogic` va y viene entre las cabeceras, para centrado en cada andén y cambia de vía al dar la vuelta; `closes(s)` dice si un paso a nivel tiene que estar cerrado. Cada coche de `Train` es un `AnimatableBody3D` con un `Area3D`: lo que pilla en marcha recibe `hit_damage` (el coche explota, el jugador muere).
- **Edificios.** `brisa.py` coloca primero los singulares (`LANDMARKS`: id, tipo, medidas y punto; los busca en espiral alrededor de su sitio sin pisar calles ni la vía) y luego los edificios de cada barrio según su estilo (`layout.BUILDING_STYLES`: medidas, retranqueo y tipo; el ensanche en manzanas con chaflán). En `city.json` van `landmarks` y `buildings`. `BuildingsBuilder` monta los edificios con `MultiMesh` por pieza (cuerpo con fachada, tejado, balcones, neones, grafitis…) y cada singular con piezas sueltas (`_landmark`), con la fachada girada hacia la calle (`front_yaw`) y los detalles con distancia de dibujo. Zona roja (Barrio del Farol, estilo `zona_roja`): casas viejas con bares y clubs en los bajos (rótulo, neón y farolillos). Zona de droga (Las Cañas): chabolas y bloques pobres con grafitis y ventanas tapiadas.
- **Mobiliario urbano** (`StreetFurniture`, en trozos de 400 m con distancia de dibujo): farolas, semáforos, árboles en las avenidas, bancos, papeleras, contenedores y paradas de autobús; nada a menos de 4 m de la plataforma de la vía ni encima de un poste. En Las Cañas, coches quemados y bidones con fuego (con colisión, en `StreetProps`; uno de cada tres bidones con luz), colchones, neumáticos, basura y vallas. Todo sale igual cada vez (posiciones con un número fijo por hueco).
- **Campo** (`Countryside` + `CountrysideData`/`data/countryside.tres`, `World.countryside`): `Countryside.biome()` (pura, con tests) decide la zona de cada punto fuera de los barrios por altura, pendiente, distancia al río, marismas, la meseta y un número fijo por parcela: `pinar`, `olivar`, `vina`, `canaveral` o `prado`. `Terrain` tiñe el suelo con su color (`ground_tint`) y `build()` lo planta en `MultiMesh` por trozos de 800 m con distancia de dibujo (árboles a 1,5 km, viñas y cañas a 700 m, sin sombra). También pone los muros de piedra seca junto a las carreteras del campo y las rocas de la costa y las calas, con colisión en `CountrySolid`.
- **Piezas juntadas** (`MeshMerger`): al final de `World.build()`, las piezas sueltas sin nombre hechas con `Build.box`/`cyl`/`sphere` (puentes, pasos elevados, pilas, base, baterías) se juntan en mallas por trozos de 400 m con el color en los vértices; sus colisiones se quedan. No se juntan las que tienen brillo, transparencia, textura o distancia de dibujo propia, ni las que se mueven o cambian (se pasan en `skip`: barrera de la base, marcador, barreras y luces del paso a nivel). Si una pieza nueva tiene que moverse o cambiar de color, hay que añadirla a `skip` o darle nombre. Los edificios (`BuildingsBuilder`) van en `MultiMesh` por trozos de 500 m; los detalles pequeños tienen distancia de dibujo (`SMALL_RANGE`).
- `World` lo orquesta (`terrain`, ciudad, edificios, mobiliario, vía del tren) y añade cielo, árboles (`clear_spot`), nubes, base aérea, baterías y el islote del aeródromo.
- Rendimiento medido con `--fps` (RTX 3050 portátil): 120-145 fps en el centro y volando, menos de 300 llamadas de dibujo.
- El minimapa (`Hud.MiniMap`) pinta la isla, el río y las calles de `CityMap`.

| Qué | Dónde |
|---|---|
| Isla | x de -2300 a 3500, z de -1700 a 1160 (costa sur fija: playa y puerto) |
| Casco viejo (centro) | círculo de 300 m alrededor de (-30, 380) |
| Salida del jugador | aeropuerto civil, (2100, 470); coches en el aparcamiento |
| Base aérea | x de -350 a 350, z de -1300 a -700; puerta en (0, -700), unida a la Gran Vía |
| Pista de la base | z = -1200, de x = -330 a 330; cazas en (160, -1130) y (250, -1130) mirando al norte |
| Baterías | 3 en la base, 2 en la ruta (una en la isla, otra en un islote) |
| Aeródromo de destino | islote en (6000, 5000) |

## Tests

- Lógica pura: un `tests/test_*_logic.gd` por clase, más `test_mission_state.gd`, `test_world.gd`, `test_city_map.gd`, `test_terrain.gd` y `test_humanoid.gd`.
- Integración: `tests/test_shooting.gd` carga `main.tscn` (con `show_menu = false`) y dispara de verdad a los soldados.
- `./tools/check.sh` además arranca el menú, la misión y la pausa, y comprueba que el caza despega solo con W.

## Publicación

- `./tools/export.sh` genera en `build/` los paquetes de Linux (`.tar.gz`), Windows (`.zip`) y macOS (`.zip` con la app universal, sin firmar ni notarizar) y `manifest.json` (versión, tamaños y SHA-256).
- `web/` es una web estática (portada, controles, instrucciones y descargas) servida por nginx: sin cuentas ni cookies. `app.js` lee `downloads/manifest.json` y `/api/stats`.
- Contador de descargas (`web/counter/counter.py`, Python sin dependencias, SQLite en el volumen `counter-data`): los botones van a `/api/download/<windows|macos|linux>`, que suma uno por sistema y versión y entrega el archivo con `X-Accel-Redirect`; `/downloads/` directo da 404. No cuenta las reanudaciones (`Range` que no empieza en 0). Solo guarda números: ni IP ni datos personales. `/api/stats` da los totales y el desglose por versión. Pruebas: `web/counter/test_counter.py` (las lanza `check.sh`).
- `./web/deploy.sh` copia los paquetes a `web/site/downloads/` y sincroniza `web/` con el servidor indicado en `web/.deploy.env` (`HOST` y `DIR`; no se sube al repositorio). El puerto y la subred se fijan en el `.env` de esa carpeta del servidor (`HALCON_PORT`, `HALCON_SUBNET`). El dominio y el HTTPS los gestiona el humano en su proxy.
- El juego usa Forward+ (Vulkan); en equipos sin Vulkan Godot cae a OpenGL 3.3.

## Deuda

- Medidas de los modelos (cajas, colores) como literales en cada actor.
