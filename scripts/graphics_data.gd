class_name GraphicsData
extends Resource
## Un nivel de calidad gráfica. Se editan en `data/graphics_*.tres`; los valores por defecto son el nivel Normal.

@export_group("Luz y color")
@export var tonemap: Environment.ToneMapper = Environment.TONE_MAPPER_FILMIC
@export var exposure: float = 1.0
@export var contrast: float = 1.0
@export var saturation: float = 1.0
## Multiplicadores sobre la luz que calcula el ciclo de día y noche.
@export var sun_scale: float = 1.0
@export var ambient_scale: float = 1.0
@export var night_ambient_scale: float = 1.0
## Parte de la luz ambiente que toma el color del cielo; el resto es casi gris (1 = todo del cielo).
@export_range(0.0, 1.0) var ambient_sky: float = 1.0
## Oscurece el azul del cielo (1 = igual).
@export var sky_scale: float = 1.0
## Brillo a partir del cual algo deslumbra.
@export var glow_threshold: float = 1.3
@export var fog_density: float = 0.00013
@export_range(0.0, 1.0) var aerial_perspective: float = 0.0

@export_group("Efectos")
## Sombra de contacto en rincones y bajo los objetos.
@export var ssao: bool = false
@export var ssao_radius: float = 1.5
@export var ssao_intensity: float = 2.0
## Luz que rebota entre superficies cercanas.
@export var ssil: bool = false
## Reflejos de lo que se ve en pantalla.
@export var ssr: bool = false
@export var ssr_steps: int = 48
## Iluminación global en tiempo real (cara).
@export var sdfgi: bool = false
@export var sdfgi_cascades: int = 4
@export var sdfgi_cell: float = 0.4

@export_group("Bordes y sombras")
@export var msaa: Viewport.MSAA = Viewport.MSAA_DISABLED
@export var screen_aa: Viewport.ScreenSpaceAA = Viewport.SCREEN_SPACE_AA_DISABLED
@export var shadow_atlas: int = 4096
@export var shadow_filter: RenderingServer.ShadowQuality = RenderingServer.SHADOW_QUALITY_SOFT_LOW
