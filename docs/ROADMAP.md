# Roadmap — Operación Halcón

Hito actual: **M9** (mapa nuevo, rama `puerto-brisa`; antes, **M7** (sonido y efectos hechos; falta el arte y la validación del humano). M6 con el código hecho, también pendiente de validar). M1–M5 hechos y validados por el humano (lo probaron también sus alumnos). M0 es el prototipo completo que se hizo de una vez; a partir de aquí se revisa por fases, cada una validada jugando.

Regla: no empezar un hito hasta que el anterior pase `./tools/check.sh` y el humano haya validado lo que hay que probar jugando.

## M0 — Esqueleto y prototipo
- [x] Proyecto Godot 4.7, escena única y mundo generado por código
- [x] Prototipo de toda la misión: a pie, coche, base con soldados, caza, misiles, victoria y derrota
- [x] HUD: objetivo, estrellas, salud, minimapa, aviso de misil
- [x] `CLAUDE.md`, `docs/GDD.md`, `docs/ARCHITECTURE.md`, `docs/ROADMAP.md`
- [x] `./tools/check.sh` en verde (carga, arranque y despegue automático)
- [x] Repositorio git y primer commit

## M1 — A pie: moverse, cámara y disparar
- [x] `Player` con movimiento, sprint, salto y regeneración (prototipo)
- [x] Cámara orbital con colisión y mira (prototipo)
- [x] Pistola con trazadora (prototipo)
- [x] Acciones del InputMap en `project.godot` (incluida `shoot`)
- [x] Tipado estático en `player.gd`; `class_name` en `Main`, `Player` y `Build`; ajustes en `PlayerData` (`data/player.tres`)
- [x] GUT instalado; `PlayerLogic` (lógica pura) con 11 tests
- [x] Ayuda de puntería (`aim_assist_degrees`), marca de impacto y contador de bajas (el humano disparaba y no abatía a nadie)
- [x] **Humano:** se mueve, apunta y dispara bien

## M2 — Coche
- [x] Coche arcade: acelerar, frenar, girar, daño por choque, explosión (prototipo)
- [x] Subir y bajar con E; la cámara se recoloca detrás al conducir (prototipo)
- [x] `Vehicle` (base de coche y caza), `CarData` (`data/car.tres`) y `CarLogic` con tests
- [x] **Humano:** se conduce bien

## M3 — La base y los soldados
- [x] Recinto con valla, puerta con barrera, hangares, torre y barracones (prototipo)
- [x] Soldados: alerta, persecución, disparo con línea de visión, atropello (prototipo)
- [x] Alarma y estrellas (prototipo)
- [x] `MissionState` (fases, estrellas y alarma) como lógica pura con señales y tests; `SoldierData`, `SoldierLogic` con tests
- [x] `World` separado de `Main`, con tests de la geometría
- [x] Test de integración del disparo (`tests/test_shooting.gd`)
- [x] Capas de física (`Layers`) definidas en ARCHITECTURE
- [x] **Humano:** se llega al caza y se abate a los soldados

## M4 — El caza
- [x] Rodaje, despegue, vuelo arcade, pérdida, aterrizaje y choque (prototipo)
- [x] Cámara de persecución e indicadores de velocidad, altura y potencia (prototipo)
- [x] W acelera en tierra y el caza despega solo (el humano no consiguió despegar con Shift + S)
- [x] `JetData` (`data/jet.tres`) y `JetLogic` con tests
- [x] **Humano:** despega con W; giro y morro bien

## M5 — Misiles y huida
- [x] Baterías, misiles guiados, bengalas, aviso en pantalla (prototipo)
- [x] Victoria al llegar al aeródromo; pantalla con tiempo y bajas (prototipo)
- [x] `MissileData` (`data/missile.tres`) y `MissileLogic` (guiado y baterías) con tests
- [x] **Humano:** llega al aeródromo y ve «Misión cumplida»
- [x] **Humano:** dificultad y duración del vuelo bien
- [x] Tipado estático en todo el proyecto; `untyped_declaration` es error

## M6 — Menús
- [x] `Menu`: menú principal, pausa (Esc), controles (leídos del InputMap) y opciones
- [x] Opciones: sensibilidad del ratón y dificultad (daño de los soldados y recarga de las baterías); el volumen llega con el sonido en M7
- [x] `Settings`: opciones y récord de tiempo guardados en `user://settings.cfg`, con tests
- [x] Reiniciar (R o desde la pausa) no vuelve a pasar por el menú principal
- [x] **Humano:** recorrer todos los menús con ratón y con teclado; pausar en coche y en vuelo; cambiar sensibilidad y dificultad y notar la diferencia; ganar y ver el récord en el menú principal

## M7 — Pulido
- [x] `Sfx`: 10 efectos, 4 bucles (motor del coche y del caza con tono según la velocidad, alarma según la distancia a la base, aviso de misil) y música; generados con lamb (ver `docs/CREDITS.md`)
- [x] Volumen general y de música en Opciones, guardados
- [x] Efectos: sacudida de cámara y metralla en las explosiones, humo en vehículos tocados, fogonazo rojo al recibir daño
- [x] Arte con primitivas (decisión del humano: sin packs externos): muñecos articulados que andan y apuntan (`Humanoid`), coche y caza con perfiles extruidos (`Build.extrude`), edificios con ventanas y azoteas, farolas, nubes, dos tipos de árbol, hangares abovedados, barracones con tejado, luces de pista
- [x] **Humano:** escuchar cada sonido (yo no puedo oírlos): ¿alguno suena mal, muy alto o muy bajo? ¿se nota el corte de los bucles (motores, alarma, música)? ¿la sacudida marea?
- [ ] **Humano:** mirar el arte nuevo: ¿se ve bien el muñeco al andar y al apuntar? ¿coche, caza y ciudad convencen? ¿va fluido?

## M8 — Publicación
- [x] Exportación a Linux, Windows y macOS (universal, sin firmar) (`tools/export.sh`, `export_presets.cfg`)
- [x] Web estática con descargas (`web/`) desplegada en el servidor
- [x] Contador de descargas por sistema y versión, visible en cada botón (`web/counter/`)
- [ ] **Humano:** dar de alta `halcon.enguillem.es` en el proxy; descargar y probar el `.exe` en un PC del aula y la app en un Mac

## M9 — Puerto Brisa (mapa nuevo)
Isla original de ~29 km²: ciudad partida por una ría (casco viejo en una colina, ensanche, torres, barrios obreros, zona roja y zona de droga), valle con embalse en un cañón, sierra, meseta de viñas y pueblos. Rama `puerto-brisa`; el boceto está en `docs/map/boceto_brisa.png`.
- [x] Fase 1: isla, ría, río, embalse con presa, marismas y relieve (`tools/map/brisa.py` → rejilla de alturas en `city.json`); vías principales con su altura y pendiente máxima por tipo; terreno a la altura de las calzadas con taludes; puentes inclinados; misión recolocada (aeropuerto, base en la llanura del oeste, baterías en Peña Negra y el Cabo Oeste, Isla de los Cuervos); árboles en trozos con distancia de dibujo
- [x] **Humano (fase 1):** recorrer la isla vacía en coche y en caza: ¿tamaño, relieve y distancias bien? ¿alguna pendiente o talud raro?
- [x] Boceto 6 (aprobado): AP-0 que rodea la isla con el Puente de la Bocana, Centro moderno (sin casco medieval), Aeródromo de la Meseta (pista de tierra sin vigilancia), 56 puntos de interés; relieve con lomas y barrancos, ciudad en pendiente suave hacia la ría; seis playas y tres urbanizaciones de adosados frente al mar
- [x] Fase 2: calles de cada barrio (Centro en rejilla con avenidas, ensanche con manzanas en chaflán y patio, colina en curvas, bloques, polígono, callejuelas en Las Cañas y el Farol, pueblos alrededor de su plaza, urbanizaciones paralelas a la playa), paseo marítimo de Levante, carriles por tipo de vía (calle, avenida con doble línea, autovía con mediana), rotondas; calles en cuesta asentadas (el terreno ya no asoma por la calzada)
- [x] Red de calles a mano en `data/map/streets.json` (382 calles; el borrador salió de las rejillas y se repasó: calles cortadas unidas, colas recortadas, fondos de saco marcados); test que falla con finales sin salida no marcados; road_audit sin obstáculos
- [x] **Humano (fase 2):** conducir por cada barrio y por las rotondas; ¿quedan calles sin sentido?
- [x] Fase 3: vías a distinto nivel: las autovías solo se unen a avenidas y carreteras (enlaces a nivel) y pasan por encima de las calles (41 pasos elevados con 7 m libres, tablero con colisión y muros; 10 cruces quedan a nivel porque no cabe la rampa); puentes de la ría con su estilo (Nuevo atirantado, de Hierro de celosía, Viejo de piedra, Bocana colgante); túneles artificiales en los desmontes de más de 15 m (60 tramos, sobre todo la AP-1 en los cerros); road_audit mide desde la calzada
- [x] Paseo grabado (`tools/drive_film.gd`, Movie Maker): destapó y se arreglaron el escalón al entrar al Puente Nuevo (rampas en los extremos libres de los tableros), la pila del atirantado en mitad de la autovía (ahora pilono en H por fuera), muros de estribo que asomaban en cruces oblicuos, tableros de paso elevado más cortos que el suelo rebajado (A-7 por San Roque) y el coche que se enganchaba en cantos de 1 cm (bajos achaflanados)
- [x] **Humano (fase 3):** cruzar los pasos elevados por arriba y por abajo (Ronda Sur sobre Las Cañas, A-7 por San Roque y La Fundición), los cuatro puentes y los túneles de la AP-1; road_audit marca 32 sitios sueltos donde el terreno roza una calzada en cuesta (Los Altos, Levante, Cala Morena)
- [x] Calles pegadas al suelo y barrios explanados (el humano: «las carreteras están elevadas, en cada cruce se rompen, hay baches y zonas inundadas»): calzadas, aceras y cruces apoyados en el relieve (lo que se ve es lo que se pisa); cruces como disco de asfalto con las esquinas de acera; manzanas explanadas entre sus calles; rasantes urbanas suavizadas; nada en tierra bajo el nivel del mar; el terreno se construye en 4 s en vez de 18; bajo los pasos elevados ya no hay pared falsa (el borde de la acera de la autovía se descolgaba hasta el suelo rebajado)
- [x] **Humano (calles pegadas al suelo):** andar y conducir por Levante, Los Altos, Las Cañas, el Centro y los pasos elevados de San Roque: ¿se suben las aceras y los cruces sin escalones? ¿algún bache? ¿se ve el terreno asomar por el asfalto? ¿los pies o las ruedas parecen hundidos en el asfalto (si sí, bajar `pull_near` en `shaders/ground_layer.gdshader`)?
- [ ] Pendiente: enlaces de verdad (ramales de entrada y salida) en vez de cruces a nivel con las avenidas
- [x] Fase 4: tren de cercanías que circula: línea de 7,3 km Villalba de la Sierra – La Fundición – Estación Central – El Puerto – Aeropuerto (`tools/map/rail.py`), con 2,3 km a ras, 0,4 km en túnel y 4,5 km en viaducto; cinco estaciones (dos elevadas); tres pasos a nivel en La Fundición con barreras y luces; dos trenes que van y vienen (`Train`, `TrainLogic`, `data/train.tres`); el tren destroza el coche y mata al jugador; vía en el mapa y el radar
- [ ] **Humano (fase 4):** esperar al tren en un paso a nivel de La Fundición (¿bajan las barreras a tiempo, ni muy pronto ni muy tarde? `warn_time`); cruzar por delante en coche y a pie; subir a los andenes de Villalba, La Fundición y el aeropuerto; pasar en coche bajo el viaducto del Ensanche y la ría y por el túnel de la sierra (¿alguna pila molesta?); mirar los trenes de cerca y de lejos (¿se ven bien? ¿velocidad, `max_speed`, y espera, `dwell`?)
- [x] Fase 5: 19 edificios singulares junto a sus lugares (ayuntamiento, Torre Brisa, hospital, comisaría, casino, central térmica con chimeneas, museo, universidad, terminal de ferris…), con la fachada a la calle; Barrio del Farol como zona roja (casas viejas con balcones, bares y clubs con rótulo, neón y farolillos rojos); Las Cañas como zona de droga (coches quemados, hogueras en bidones, colchones, basura, vallas, grafitis y ventanas tapiadas); mobiliario urbano (árboles en las avenidas, bancos, papeleras, contenedores, paradas de autobús); ni farolas ni semáforos a menos de 4 m de la vía del tren
- [ ] **Humano (fase 5):** pasear de día y de noche por el Barrio del Farol (¿se leen los rótulos? ¿demasiado o poco neón?) y por Las Cañas (¿cuánta basura? `SLUM_FILL` en `street_furniture.gd`; ¿se ven las hogueras de noche?); buscar los singulares en el mapa (Torre Brisa, ayuntamiento, central térmica, casino…) y mirar si alguno queda raro o tapado; pasear por una avenida del Ensanche (¿árboles, bancos y paradas bien puestos?); chocar con un coche quemado
- [x] Fase 6: campo por zonas (`Countryside`, `data/countryside.tres`): pinares en la sierra y las laderas empinadas, olivares en filas y viñas en la meseta por parcelas, cañaverales junto al río y las marismas, prado con árboles sueltos, el suelo teñido del color de cada zona; muros de piedra seca por tramos junto a las carreteras del campo y rocas en la costa (más grandes en Cala Negra y Cala Morena), los dos con colisión. Rendimiento: las 1864 piezas sueltas (puentes, pilas, base…) juntadas en 76 mallas (`MeshMerger`); edificios en trozos de 500 m con distancia de dibujo para los detalles. Llamadas de dibujo al empezar: 1624 → 670; volando sobre la sierra: 2494 → 890. No se hizo versión de lejos de los edificios ni se troceó `CityFlat`: los edificios ya son cajas y la malla de calles es plana y barata
- [ ] **Humano (fase 6):** volar sobre la sierra, la meseta y el valle (¿se distinguen pinar, olivar y viña? ¿se nota dónde dejan de dibujarse, `tree_range` y `low_range`?); conducir por una carretera de la meseta (¿los muros molestan o se ven como bordillos?) y chocar con uno; bajar a las calas; mirar la ciudad de lejos de día y de noche (¿desaparece algo raro al alejarse?); decir si va más fluido que antes y cuánto tarda en cargar (~21 s aquí)
- [ ] Fase 7: misión ajustada, mapa y GPS, tests y documentación al día

## M10 — Calidad visual (rama `calidad-visual`)
Una calle del Centro con mucho más detalle como prueba; si convence y va fluida, se extiende por barrios. Se aceptan assets externos (preferible CC0).
- [x] Paso 1: niveles de calidad Normal, Alta y Ultra en Opciones (`GraphicsData`, `data/graphics_*.tres`): tono AgX, sombra de contacto, rebote de luz, reflejos y suavizado de bordes; Ultra añade iluminación global
- [ ] **Humano (paso 1):** comparar Normal, Alta y Ultra de día y de noche, a pie, en coche y en el caza (¿colores, oscuridad de noche, fluidez? `exposure`, `ambient_scale`, `night_ambient_scale`)
- [x] Paso 2: materiales CC0 con relieve en asfalto (con charcos), aceras, suelo de los barrios, hierba y fachadas (plantas y ventanas enteras en cada cara, cristales que reflejan, ventanas encendidas al azar de noche, azoteas de hormigón); valen para toda la isla y en las tres calidades
- [ ] **Humano (paso 2):** pasear de día y de noche por el Centro, el Ensanche y una urbanización (¿charcos, `wetness` en `ground_layer.gdshader`? ¿ventanas encendidas, `lit_share` en `facade.gdshader`? ¿alguna fachada rara en casas bajas o edificios singulares?) y mirar si va fluido en coche y en el caza
- [x] Paso 3: locales en los bajos de torres, bloques y hoteles que dan a una calle (escaparate con interior simulado, puerta, rótulo, cornisa, persianas echadas, cada uno a la altura de su acera), toldos, banderolas y carteles grandes; árboles con copa de hojas en las calles y en el campo (`Foliage`)
- [ ] **Humano (paso 3):** pasear por el Centro, el Ensanche y Levante (¿algún local hundido, flotando o tapando una puerta o un paso? ¿demasiados toldos o carteles?, porcentajes en `_shops`), mirar los árboles de cerca y de lejos, y decir si va fluido en la sierra
- [x] Paso 4: coche deportivo con interior, cristales y ruedas que ruedan y giran con la dirección (`assets/models/car.glb`), y personas con esqueleto (`Humanoid`, `assets/models/person.glb`): el jugador con chaqueta y vaqueros y los soldados de camuflaje con casco, mochila y fusil. Solo cambia el aspecto: colisiones, conducción y puntería siguen igual
- [ ] **Humano (paso 4):** andar, correr, saltar, disparar y conducir (¿los pies patinan?, `STRIDE` y `MAX_SWING` en `humanoid.gd`; ¿las manos llegan al arma?; ¿el coche apoya bien en cuestas y bordillos?, ¿las ruedas giran lo justo?, `WHEEL_STEER` en `car.gd`), y mirar a los soldados de cerca y al caer

## Por decidir
- Policía y tráfico en la ciudad, más misiones, armas en el caza, modo online (skill `juego-online`).
- Rendimiento: si hiciera falta más, trocear `CityFlat` y versión de lejos (LOD) de los edificios (en la fase 6 no compensó).
