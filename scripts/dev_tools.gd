class_name DevTools
extends Node
## Ayudas de desarrollo por línea de órdenes:
## godot --path . -- [--play] [--at=x,y,z] [--yaw=grados] [--test-jet] [--test-takeoff]
##                   [--menu] [--pause] [--controls] [--options] [--map] [--shot=/ruta/captura.png] [--fps]
##                   [--cine=x,z,radio,altura]  (vista aérea girando alrededor de un punto)  [--hour=21.5]
##                   [--cine-angle=grados] [--cine-speed=rad/s] (0: vista quieta)
##                   [--quality=0|1|2]  (normal, alta o ultra, sin guardarlo)
##                   [--ultra]  (la máxima calidad gráfica, para capturas)  [--shot-delay=segundos]

var main: Main
## Imprime el estado del caza cada segundo (lo usa `tools/check.sh`).
var debug: bool = false
## Imprime los fotogramas por segundo cada segundo.
var show_fps: bool = false


## Lee los argumentos de desarrollo. Devuelve true si hay que saltarse el menú principal.
func parse_args() -> bool:
	var dev: bool = false
	var force_menu: bool = false
	var shot_delay: float = 2.5
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--shot-delay="):
			shot_delay = float(a.trim_prefix("--shot-delay="))
	for a: String in OS.get_cmdline_user_args():
		dev = true
		if a.begins_with("--shot-delay="):
			pass
		elif a.begins_with("--shot="):
			# captura a los 2,5 s (o los de --shot-delay; también con el juego en pausa) y sale
			get_tree().create_timer(shot_delay).timeout.connect(_take_shot.bind(a.trim_prefix("--shot=")))
		elif a.begins_with("--at="):
			var p: PackedFloat64Array = a.trim_prefix("--at=").split_floats(",")
			main.player.position = Vector3(p[0], p[1], p[2])
		elif a.begins_with("--yaw="):
			main.camera.yaw = deg_to_rad(float(a.trim_prefix("--yaw=")))
		elif a.begins_with("--cine="):
			var c: PackedFloat64Array = a.trim_prefix("--cine=").split_floats(",")
			main.camera.cine_center = Vector3(c[0], CityMap.get_default().relief_at(Vector2(c[0], c[1])) + 2.0, c[1])  # la altura, sobre el suelo
			main.camera.cine_radius = c[2]
			main.camera.cine_height = c[3]
			main.camera.cinematic = true
		elif a.begins_with("--cine-angle="):
			main.camera.set("_cine_angle", deg_to_rad(float(a.trim_prefix("--cine-angle="))))
		elif a.begins_with("--cine-speed="):
			main.camera.cine_speed = float(a.trim_prefix("--cine-speed="))
		elif a.begins_with("--quality="):
			Settings.quality = clampi(int(a.trim_prefix("--quality=")), 0, Settings.QUALITY_NAMES.size() - 1)
			main.world.apply_graphics()
			main.day_night.apply()
		elif a == "--ultra":
			_ultra_quality()
		elif a.begins_with("--hour="):
			main.day_night.hour = float(a.trim_prefix("--hour="))
			main.day_night.apply()
		elif a == "--map":
			main.map_screen.open.call_deferred(false)
		elif a == "--fps":
			show_fps = true
		elif a == "--menu":
			force_menu = true
		elif a == "--pause":
			main.menu.open.call_deferred(Menu.Screen.PAUSE)
		elif a == "--controls" or a == "--options":
			main.menu.open.call_deferred(Menu.Screen.PAUSE)
			main.menu.show_screen.call_deferred(Menu.Screen.CONTROLS if a == "--controls" else Menu.Screen.OPTIONS)
		elif a == "--test-takeoff":
			main.driving.enter(main.jets[1])
			Input.action_press("forward")  # lo que hace un jugador nuevo: solo W, sin soltarla
			debug = true
		elif a == "--test-jet":
			var j: Jet = main.jets[0]
			main.driving.enter(j)
			j.position = Vector3(250, 220, -1200) + World.SHIFT
			j.rotation.y = PI / 2.0
			j.grounded = false
			j.gear.visible = false
			j.throttle = 1.0
			j.speed = 120.0
	return dev and not force_menu


## Todo lo que Godot da de sí en calidad (para capturas y vídeos; no para jugar en un equipo normal).
func _ultra_quality() -> void:
	var env: Environment = main.world.env
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.ssao_enabled = true
	env.ssao_radius = 2.0
	env.ssao_intensity = 2.5
	env.ssil_enabled = true
	env.ssr_enabled = true
	env.ssr_max_steps = 128
	env.sdfgi_enabled = true
	env.sdfgi_use_occlusion = true
	env.sdfgi_cascades = 8
	env.sdfgi_min_cell_size = 0.4
	env.fog_density = 0.00004
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.00015
	env.volumetric_fog_length = 600.0
	env.glow_enabled = true
	main.hud.get_parent().visible = false  # sin interfaz en las capturas
	var vp: Viewport = get_viewport()
	vp.msaa_3d = Viewport.MSAA_4X
	vp.use_taa = true
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA
	vp.mesh_lod_threshold = 0.0
	vp.positional_shadow_atlas_size = 8192
	RenderingServer.directional_shadow_atlas_set_size(16384, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_ULTRA)
	RenderingServer.positional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_ULTRA)
	RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_ULTRA, false, 0.5, 2, 50.0, 300.0)
	RenderingServer.environment_set_ssil_quality(RenderingServer.ENV_SSIL_QUALITY_ULTRA, false, 0.5, 4, 50.0, 300.0)
	RenderingServer.environment_set_volumetric_fog_volume_size(256, 128)
	var sun: DirectionalLight3D = main.world.sun
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 4000.0
	sun.shadow_blur = 1.5


func _take_shot(path: String) -> void:
	get_viewport().get_texture().get_image().save_png(path)
	get_tree().quit()


func tick() -> void:
	if show_fps and Engine.get_physics_frames() % 60 == 0:
		print("fps=%d dibujos=%d" % [Engine.get_frames_per_second(), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
	var jet: Jet = main.vehicle as Jet
	if debug and jet != null and Engine.get_physics_frames() % 60 == 0:
		print("t=%.0f pos=%s speed=%.0f grounded=%s hp=%.0f stage=%d over=%s" % [main.elapsed, jet.global_position.round(), jet.speed, jet.grounded, jet.hp, main.mission.stage, main.game_over])
