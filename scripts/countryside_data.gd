class_name CountrysideData
extends Resource
## Ajustes del campo (vegetación por zonas). Se editan en `data/countryside.tres`. Metros.

@export_group("Zonas")
## Por encima de esta altura, pinar (la sierra y los cerros).
@export var pine_height: float = 110.0
## En ladera más empinada que esto (componente vertical de la normal), también pinar…
@export var pine_slope: float = 0.88
## …si está a más de esta altura.
@export var pine_slope_height: float = 45.0
## Cañaveral: a menos de esto de la orilla del río y por debajo de `reed_height`.
@export var reed_reach: float = 35.0
@export var reed_height: float = 30.0
## La meseta de las viñas: centro, radio y altura mínima.
@export var meseta_center: Vector2 = Vector2(-200, -1100)
@export var meseta_radius: float = 1000.0
@export var vine_height: float = 40.0
## Lado de las parcelas del campo y cuántas de cada 100 son viña (en la meseta) u olivar (en las lomas).
@export var parcel: float = 160.0
@export var vine_share: int = 55
@export var olive_share: int = 45
## Altura mínima del olivar (no en la vega).
@export var olive_height: float = 12.0

@export_group("Densidad")
## Rejilla con la que se prueban sitios para pinos, árboles del prado y cañas, y cuántos de cada
## 100 sitios se plantan en cada zona.
@export var grid: float = 12.0
@export var pine_fill: int = 70
@export var meadow_fill: int = 6
@export var reed_fill: int = 55
## Separación de los olivos (en filas) y de las filas de las viñas.
@export var olive_step: float = 14.0
@export var vine_row: float = 3.2
## Largo de cada tramo de fila de viña (cada uno se apoya en el terreno).
@export var vine_segment: float = 16.0

@export_group("Dibujo")
## Lado de los trozos y distancias a las que se dejan de dibujar los árboles y lo bajo (viñas, cañas).
@export var chunk: float = 800.0
@export var tree_range: float = 1500.0
@export var low_range: float = 700.0

@export_group("Colores del suelo")
@export var pine_ground: Color = Color(0.2, 0.32, 0.16)
@export var olive_ground: Color = Color(0.55, 0.5, 0.33)
@export var vine_ground: Color = Color(0.56, 0.45, 0.31)
@export var reed_ground: Color = Color(0.42, 0.48, 0.28)
