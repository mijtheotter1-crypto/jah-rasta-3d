extends Node3D

enum State { MENU, PLAYING, RITUAL_LIGHTER, RITUAL_BURN, RITUAL_SMOKE, RITUAL_EXHALE, GAMEOVER }
var state: State = State.MENU

var level: int = 1
var score: int = 0
var lives: int = 3
var target_pellets: int = 3
var pellets_in_bowl: Array[RigidBody3D] = []

var roll_progress: float = 0.0
var has_ready_pellet: bool = false
var active_pellet: RigidBody3D = null
var pellet_on_palm: bool = false

var pipe_time: float = 0.0
var hand_target_x: float = 0.65
var hand_current_x: float = 0.65
var ritual_timer: float = 0.0

var pipe_root: Node3D
var bowl_trigger: Area3D
var top_hand: Node3D
var held_pellet_visual: MeshInstance3D
var palm_body: StaticBody3D
var block_mesh: MeshInstance3D
var lighter_node: Node3D
var flame_light: OmniLight3D
var flame_mesh: MeshInstance3D
var smoke_particles: GPUParticles3D
var exhale_particles: GPUParticles3D

var hud_label: Label
var hint_label: Label
var center_banner: Label
var start_button: Button
var scoop_button: Button

func _ready() -> void:
	_setup_environment()
	_build_3d_scene()
	_build_ui()
	_show_menu()

func _setup_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.05, 0.035, 0.025)
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_intensity = 0.9
	env.glow_bloom = 0.25

	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	var cam := Camera3D.new()
	cam.position = Vector3(0.0, 0.2, 4.4)
	cam.fov = 42.0
	add_child(cam)

	var key_light := DirectionalLight3D.new()
	key_light.position = Vector3(-2.5, 4.0, 3.5)
	key_light.look_at(Vector3.ZERO)
	key_light.light_color = Color(1.0, 0.86, 0.68)
	key_light.light_energy = 1.6
	key_light.shadow_enabled = true
	add_child(key_light)

	var rim_light := DirectionalLight3D.new()
	rim_light.position = Vector3(3.0, 2.0, -2.5)
	rim_light.look_at(Vector3.ZERO)
	rim_light.light_color = Color(0.35, 0.55, 1.0)
	rim_light.light_energy = 1.2
	add_child(rim_light)

func _build_3d_scene() -> void:
	# Левая зона: доска и смолистый брусок
	var board := MeshInstance3D.new()
	var board_box := BoxMesh.new()
	board_box.size = Vector3(1.1, 0.08, 0.9)
	board.mesh = board_box
	board.position = Vector3(-1.05, -0.55, 0.0)
	var wood_mat := StandardMaterial3D.new()
	wood_mat.albedo_color = Color(0.28, 0.17, 0.1)
	wood_mat.roughness = 0.75
	board.material_override = wood_mat
	add_child(board)

	block_mesh = MeshInstance3D.new()
	var block_box := BoxMesh.new()
	block_box.size = Vector3(0.75, 0.34, 0.55)
	block_mesh.mesh = block_box
	block_mesh.position = Vector3(-1.05, -0.34, 0.0)
	var hash_mat := StandardMaterial3D.new()
	hash_mat.albedo_color = Color(0.2, 0.12, 0.06)
	hash_mat.roughness = 0.85
	block_mesh.material_override = hash_mat
	add_child(block_mesh)

	# Стеклянная трубка цвета индиго
	pipe_root = Node3D.new()
	pipe_root.position = Vector3(0.55, 0.05, 0.0)
	add_child(pipe_root)

	var indigo_glass := StandardMaterial3D.new()
	indigo_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	indigo_glass.albedo_color = Color(0.11, 0.22, 0.78, 0.42)
	indigo_glass.roughness = 0.06
	indigo_glass.metallic = 0.05
	indigo_glass.refraction_enabled = true
	indigo_glass.refraction_scale = 0.04
	indigo_glass.rim_enabled = true
	indigo_glass.rim = 0.85
	indigo_glass.rim_tint = 0.6

	var bowl_mesh := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.34
	sphere.height = 0.68
	bowl_mesh.mesh = sphere
	bowl_mesh.material_override = indigo_glass
	pipe_root.add_child(bowl_mesh)

	var stem_mesh := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.055
	cyl.bottom_radius = 0.065
	cyl.height = 1.95
	stem_mesh.mesh = cyl
	stem_mesh.material_override = indigo_glass
	stem_mesh.position = Vector3(1.12, 0.38, -0.15)
	stem_mesh.rotation_degrees = Vector3(0, 0, -72)
	pipe_root.add_child(stem_mesh)

	var bowl_static := StaticBody3D.new()
	pipe_root.add_child(bowl_static)
	var bottom_col := CollisionShape3D.new()
	var bottom_box := BoxShape3D.new()
	bottom_box.size = Vector3(0.45, 0.08, 0.45)
	bottom_col.shape = bottom_box
	bottom_col.position = Vector3(0.0, -0.26, 0.0)
	bowl_static.add_child(bottom_col)

	bowl_trigger = Area3D.new()
	var trig_col := CollisionShape3D.new()
	var trig_sphere := SphereShape3D.new()
	trig_sphere.radius = 0.24
	trig_col.shape = trig_sphere
	bowl_trigger.add_child(trig_col)
	bowl_trigger.body_entered.connect(_on_pellet_entered_bowl)
	pipe_root.add_child(bowl_trigger)

	# Верхняя рука подачи (автоподгрузка top_hand.glb при наличии)
	top_hand = Node3D.new()
	top_hand.position = Vector3(hand_current_x, 1.18, 0.0)
	add_child(top_hand)

	if not _try_attach_custom_glb("res://assets/models/top_hand.glb", 0.65, top_hand):
		top_hand.add_child(_create_stylized_pinch_hand())

	held_pellet_visual = MeshInstance3D.new()
	var p_sphere := SphereMesh.new()
	p_sphere.radius = 0.055
	p_sphere.height = 0.11
	held_pellet_visual.mesh = p_sphere
	held_pellet_visual.material_override = hash_mat
	held_pellet_visual.position = Vector3(0.0, -0.18, 0.0)
	held_pellet_visual.visible = false
	top_hand.add_child(held_pellet_visual)

	# Нижняя открытая ладонь (автоподгрузка palm.glb при наличии)
	palm_body = StaticBody3D.new()
	palm_body.position = Vector3(0.55, -1.05, 0.0)
	add_child(palm_body)

	var palm_col := CollisionShape3D.new()
	var palm_box := BoxShape3D.new()
	palm_box.size = Vector3(1.15, 0.1, 0.85)
	palm_col.shape = palm_box
	palm_body.add_child(palm_col)

	if not _try_attach_custom_glb("res://assets/models/palm.glb", 0.85, palm_body):
		palm_body.add_child(_create_stylized_open_palm())

	_build_lighter_and_smoke()

func _try_attach_custom_glb(path: String, target_size: float, parent_node: Node3D) -> bool:
	if not ResourceLoader.exists(path):
		return false
	var packed := load(path) as PackedScene
	if packed == null:
		return false
	var inst := packed.instantiate()
	var pivot := Node3D.new()
	pivot.add_child(inst)
	parent_node.add_child(pivot)

	# Автоматически выравниваем размер и центр любой скачанной 3D-модели
	var bounds := _get_combined_aabb(inst)
	if bounds.size.length() > 0.001:
		var max_dim := maxf(bounds.size.x, maxf(bounds.size.y, bounds.size.z))
		var scale_factor := target_size / max_dim
		inst.scale = Vector3.ONE * scale_factor
		inst.position = -bounds.get_center() * scale_factor
	return true

func _get_combined_aabb(node: Node) -> AABB:
	var result := AABB()
	var has_box := false
	if node is VisualInstance3D:
		result = (node as VisualInstance3D).get_aabb()
		has_box = true
	for child in node.get_children():
		var child_box := _get_combined_aabb(child)
		if child_box.size.length() > 0.001:
			result = result.merge(child_box) if has_box else child_box
			has_box = true
	return result

func _create_stylized_pinch_hand() -> Node3D:
	var root := Node3D.new()
	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color(0.87, 0.72, 0.6)
	skin.roughness = 0.55
	skin.subsurf_scatter_enabled = true
	skin.subsurf_scatter_strength = 0.35

	var wrist := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.12
	cap.height = 0.55
	wrist.mesh = cap
	wrist.material_override = skin
	wrist.position = Vector3(0, 0.22, 0)
	root.add_child(wrist)

	for offset_x in [-0.055, 0.055]:
		var finger := MeshInstance3D.new()
		var f_cap := CapsuleMesh.new()
		f_cap.radius = 0.036
		f_cap.height = 0.26
		finger.mesh = f_cap
		finger.material_override = skin
		finger.position = Vector3(offset_x, -0.06, 0)
		finger.rotation_degrees = Vector3(0, 0, -14 if offset_x < 0 else 14)
		root.add_child(finger)
	return root

func _create_stylized_open_palm() -> Node3D:
	var root := Node3D.new()
	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color(0.87, 0.72, 0.6)
	skin.roughness = 0.55

	var palm := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.75, 0.09, 0.55)
	palm.mesh = box
	palm.material_override = skin
	root.add_child(palm)

	for i in range(4):
		var finger := MeshInstance3D.new()
		var cap := CapsuleMesh.new()
		cap.radius = 0.035
		cap.height = 0.36
		finger.mesh = cap
		finger.material_override = skin
		finger.rotation_degrees = Vector3(0, 0, 90)
		finger.position = Vector3(-0.48, 0.01, -0.18 + i * 0.12)
		root.add_child(finger)
	return root

func _build_lighter_and_smoke() -> void:
	lighter_node = Node3D.new()
	lighter_node.position = Vector3(0.55, -1.6, 0.05)
	lighter_node.visible = false
	add_child(lighter_node)

	var body := MeshInstance3D.new()
	var b_mesh := BoxMesh.new()
	b_mesh.size = Vector3(0.22, 0.52, 0.11)
	body.mesh = b_mesh
	var plastic := StandardMaterial3D.new()
	plastic.albedo_color = Color(0.85, 0.15, 0.12)
	plastic.roughness = 0.25
	body.material_override = plastic
	lighter_node.add_child(body)

	var hood := MeshInstance3D.new()
	var h_mesh := BoxMesh.new()
	h_mesh.size = Vector3(0.21, 0.14, 0.105)
	hood.mesh = h_mesh
	hood.position = Vector3(0, 0.31, 0)
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.85, 0.87, 0.9)
	metal.metallic = 0.92
	metal.roughness = 0.18
	hood.material_override = metal
	lighter_node.add_child(hood)

	flame_mesh = MeshInstance3D.new()
	var f_cone := SphereMesh.new()
	f_cone.radius = 0.055
	f_cone.height = 0.22
	flame_mesh.mesh = f_cone
	flame_mesh.position = Vector3(0, 0.49, 0)
	var f_mat := StandardMaterial3D.new()
	f_mat.albedo_color = Color(1.0, 0.72, 0.2)
	f_mat.emission_enabled = true
	f_mat.emission = Color(1.0, 0.55, 0.1)
	f_mat.emission_energy_multiplier = 4.5
	flame_mesh.material_override = f_mat
	lighter_node.add_child(flame_mesh)

	flame_light = OmniLight3D.new()
	flame_light.position = Vector3(0, 0.52, 0.15)
	flame_light.light_color = Color(1.0, 0.58, 0.18)
	flame_light.light_energy = 2.5
	flame_light.omni_range = 2.5
	lighter_node.add_child(flame_light)

	smoke_particles = _create_smoke_emitter(Vector3(0.55, 0.15, 0.0), Vector3(1.0, 0.35, 0.0), 0.18)
	exhale_particles = _create_smoke_emitter(Vector3(0.0, 0.0, 1.5), Vector3(0.0, 0.2, 0.5), 0.75)

func _create_smoke_emitter(pos: Vector3, dir: Vector3, scale_val: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.position = pos
	p.emitting = false
	p.amount = 48
	p.lifetime = 1.6

	var proc := ParticleProcessMaterial.new()
	proc.direction = dir.normalized()
	proc.spread = 28.0
	proc.initial_velocity_min = 0.6
	proc.initial_velocity_max = 1.4
	proc.gravity = Vector3(0, 0.25, 0)
	proc.scale_min = scale_val * 0.7
	proc.scale_max = scale_val * 1.6
	p.process_material = proc

	var quad := SphereMesh.new()
	quad.radius = 0.25
	quad.height = 0.5
	var s_mat := StandardMaterial3D.new()
	s_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	s_mat.albedo_color = Color(0.9, 0.92, 0.96, 0.26)
	s_mat.roughness = 1.0
	quad.material = s_mat
	p.draw_pass_1 = quad
	add_child(p)
	return p

func _build_ui() -> void:
	var canvas := CanvasLayer.new()
	add_child(canvas)

	hud_label = Label.new()
	hud_label.position = Vector2(24, 24)
	hud_label.add_theme_font_size_override("font_size", 28)
	canvas.add_child(hud_label)

	hint_label = Label.new()
	hint_label.position = Vector2(24, 72)
	hint_label.add_theme_font_size_override("font_size", 20)
	hint_label.modulate = Color(1.0, 0.88, 0.55)
	canvas.add_child(hint_label)

	center_banner = Label.new()
	center_banner.set_anchors_preset(Control.PRESET_CENTER)
	center_banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	center_banner.grow_vertical = Control.GROW_DIRECTION_BOTH
	center_banner.add_theme_font_size_override("font_size", 46)
	canvas.add_child(center_banner)

	start_button = Button.new()
	start_button.text = "НАЧАТЬ ИГРУ"
	start_button.custom_minimum_size = Vector2(280, 74)
	start_button.set_anchors_preset(Control.PRESET_CENTER)
	start_button.position += Vector2(-140, 80)
	start_button.pressed.connect(_start_game)
	canvas.add_child(start_button)

	scoop_button = Button.new()
	scoop_button.text = "ПОДОБРАТЬ С ЛАДОНИ"
	scoop_button.custom_minimum_size = Vector2(300, 66)
	scoop_button.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	scoop_button.offset_top = -110
	scoop_button.offset_bottom = -34
	scoop_button.visible = false
	scoop_button.pressed.connect(_scoop_from_palm)
	canvas.add_child(scoop_button)

func _show_menu() -> void:
	state = State.MENU
	center_banner.text = "JAH RASTA 3D"
	start_button.visible = true
	scoop_button.visible = false
	_update_hud()

func _start_game() -> void:
	level = 1
	score = 0
	lives = 3
	start_button.visible = false
	center_banner.text = ""
	_setup_level(level)

func _setup_level(lvl: int) -> void:
	for p in pellets_in_bowl:
		if is_instance_valid(p):
			p.queue_free()
	pellets_in_bowl.clear()

	if is_instance_valid(active_pellet):
		active_pellet.queue_free()
	active_pellet = null

	pellet_on_palm = false
	has_ready_pellet = false
	roll_progress = 0.0
	held_pellet_visual.visible = false
	scoop_button.visible = false
	lighter_node.visible = false
	smoke_particles.emitting = false
	exhale_particles.emitting = false

	target_pellets = mini(2 + lvl, 8)
	state = State.PLAYING
	hint_label.text = "1. Потри брусок слева — скатай одну ляпку"
	_update_hud()

func _input(event: InputEvent) -> void:
	if state != State.PLAYING:
		return

	var viewport_size := get_viewport().get_visible_rect().size
	if event is InputEventScreenDrag or (event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)):
		var pos: Vector2 = event.position
		if pos.x < viewport_size.x * 0.45:
			if not has_ready_pellet and not is_instance_valid(active_pellet):
				roll_progress = minf(1.0, roll_progress + event.relative.length() / 220.0)
				block_mesh.scale = Vector3(1.0, 1.0 - roll_progress * 0.06, 1.0)
				if roll_progress >= 1.0:
					has_ready_pellet = true
					held_pellet_visual.visible = true
					hint_label.text = "2. Наведи сверху на колбу и отпусти!"
		else:
			var norm_x := clampf((pos.x - viewport_size.x * 0.45) / (viewport_size.x * 0.55), 0.0, 1.0)
			hand_target_x = lerpf(0.05, 1.15, norm_x)

	if (event is InputEventScreenTouch and not event.pressed) or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed):
		var pos: Vector2 = event.position
		if pos.x >= viewport_size.x * 0.45 and has_ready_pellet:
			_drop_pellet()

func _drop_pellet() -> void:
	has_ready_pellet = false
	roll_progress = 0.0
	held_pellet_visual.visible = false

	var rb := RigidBody3D.new()
	rb.position = top_hand.position + Vector3(0, -0.22, 0)
	rb.mass = 0.15

	var col := CollisionShape3D.new()
	var s := SphereShape3D.new()
	s.radius = 0.055
	col.shape = s
	rb.add_child(col)

	var mesh := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.055
	sm.height = 0.11
	mesh.mesh = sm

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.22, 0.13, 0.07)
	mat.roughness = 0.8
	mesh.material_override = mat
	rb.add_child(mesh)

	add_child(rb)
	active_pellet = rb
	hint_label.text = "Ляпка летит..."

func _on_pellet_entered_bowl(body: Node3D) -> void:
	if state != State.PLAYING or body != active_pellet:
		return

	var rb := active_pellet
	active_pellet = null
	rb.reparent(pipe_root)
	rb.freeze = true
	var idx := pellets_in_bowl.size()
	rb.position = Vector3(-0.1 + (idx % 3) * 0.1, -0.2 + int(idx / 3) * 0.08, ((idx % 2) - 0.5) * 0.08)
	pellets_in_bowl.append(rb)

	score += 100 * level
	_update_hud()

	if pellets_in_bowl.size() >= target_pellets:
		_start_level_ritual()
	else:
		hint_label.text = "Попал! Катай следующую ляпку слева"

func _scoop_from_palm() -> void:
	if not pellet_on_palm or not is_instance_valid(active_pellet):
		return
	active_pellet.queue_free()
	active_pellet = null
	pellet_on_palm = false
	scoop_button.visible = false
	has_ready_pellet = true
	held_pellet_visual.visible = true
	hint_label.text = "Ляпка снова в руке — целься в колбу!"

func _start_level_ritual() -> void:
	state = State.RITUAL_LIGHTER
	ritual_timer = 0.0
	scoop_button.visible = false
	hint_label.text = "Греем колбу снизу..."
	lighter_node.visible = true
	lighter_node.position = Vector3(pipe_root.position.x, -1.35, 0.05)

func _process(delta: float) -> void:
	pipe_time += delta * (0.9 + level * 0.28)
	var sway_amp := minf(0.12 + level * 0.055, 0.52)
	pipe_root.position.x = 0.55 + sin(pipe_time) * sway_amp + cos(pipe_time * 1.7) * (sway_amp * 0.25)

	var responsiveness := maxf(1.8, 11.0 - level * 1.1)
	hand_current_x = lerpf(hand_current_x, hand_target_x, minf(1.0, delta * responsiveness))
	top_hand.position.x = hand_current_x

	if state == State.PLAYING and is_instance_valid(active_pellet):
		if active_pellet.position.y < -0.82 and active_pellet.linear_velocity.length() < 0.25 and not pellet_on_palm:
			pellet_on_palm = true
			scoop_button.visible = true
			hint_label.text = "Упала на ладонь! Нажми кнопку снизу, чтобы подобрать"
		elif active_pellet.position.y < -2.2:
			active_pellet.queue_free()
			active_pellet = null
			lives -= 1
			_update_hud()
			if lives <= 0:
				state = State.GAMEOVER
				center_banner.text = "КОНЕЦ ИГРЫ\nСчёт: %d" % score
				start_button.text = "СЫГРАТЬ ЕЩЁ"
				start_button.visible = true
			else:
				hint_label.text = "Мимо ладони! Осталось попыток: %d" % lives

	match state:
		State.RITUAL_LIGHTER:
			ritual_timer += delta
			lighter_node.position.x = pipe_root.position.x
			lighter_node.position.y = lerpf(-1.35, -0.78, minf(1.0, ritual_timer / 0.8))
			flame_light.light_energy = 2.2 + sin(ritual_timer * 35.0) * 0.5
			if ritual_timer >= 0.9:
				state = State.RITUAL_BURN
				ritual_timer = 0.0

		State.RITUAL_BURN:
			ritual_timer += delta
			lighter_node.position.x = pipe_root.position.x
			var glow := minf(1.0, ritual_timer / 1.3)
			for p in pellets_in_bowl:
				var mesh := p.get_child(1) as MeshInstance3D
				var mat := mesh.material_override as StandardMaterial3D
				mat.emission_enabled = true
				mat.emission = Color(1.0, 0.28, 0.04)
				mat.emission_energy_multiplier = glow * 5.0
			if ritual_timer >= 1.3:
				state = State.RITUAL_SMOKE
				ritual_timer = 0.0
				smoke_particles.position = pipe_root.position + Vector3(0.1, 0.05, 0)
				smoke_particles.emitting = true
				hint_label.text = "Дым пошёл по трубке..."

		State.RITUAL_SMOKE:
			ritual_timer += delta
			if ritual_timer >= 1.5:
				state = State.RITUAL_EXHALE
				ritual_timer = 0.0
				lighter_node.visible = false
				smoke_particles.emitting = false
				exhale_particles.emitting = true
				level += 1
				center_banner.text = "УРОВЕНЬ %d" % level
				hint_label.text = ""

		State.RITUAL_EXHALE:
			ritual_timer += delta
			if ritual_timer >= 1.8:
				center_banner.text = ""
				_setup_level(level)

func _update_hud() -> void:
	hud_label.text = "УРОВЕНЬ: %d   |   КОЛБА: %d/%d   |   ЖИЗНИ: %d" % [level, pellets_in_bowl.size(), target_pellets, lives]
