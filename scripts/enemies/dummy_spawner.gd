class_name DummySpawner
extends Node3D
# Keeps one standing dummy at the spawn, respawns it respawn_delay after it dies.
# Spawn_walker() adds a debug WALKER (no respawn), cut parts land in the Debris child.

signal spawned(d: CyborgDummy)

@export var settings: DummySettings
@export var auto_spawn := true
@export var spawn_marker: NodePath  ## Marker3D in the level, empty = settings.spawn.

var dummy: CyborgDummy          # The standing one (null while waiting to respawn).
var walkers: Array[CyborgDummy] = []
var goo: GooFx
var slash: SlashSettings
var debris: Node3D
var respawns := 0


func _ready() -> void:
	if settings == null:
		settings = load("res://settings/dummy.tres") as DummySettings
	debris = Node3D.new()
	debris.name = "Debris"
	add_child(debris)


func start() -> void:
	if auto_spawn and dummy == null:
		spawn_standing(false)


# Where the standing dummy pops up: the level's marker if there is one.
func spawn_point() -> Vector3:
	var m := get_node_or_null(spawn_marker) as Node3D if not spawn_marker.is_empty() else null
	if m != null:
		return m.global_position
	return settings.spawn


func all() -> Array[CyborgDummy]:
	var out: Array[CyborgDummy] = []
	if is_instance_valid(dummy) and dummy.alive:
		out.append(dummy)
	for w in walkers:
		if is_instance_valid(w) and w.alive:
			out.append(w)
	return out


func _make(at: Vector3) -> CyborgDummy:
	var d := CyborgDummy.new()
	d.name = "CyborgDummy"
	d.settings = settings
	d.goo = goo
	d.slash = slash
	d.debris_root = debris
	add_child(d)
	d.global_position = at
	d.rotation.y = 0.0
	return d


func spawn_standing(pop := true) -> CyborgDummy:
	dummy = _make(spawn_point())
	dummy.destroyed.connect(_on_standing_destroyed.bind(dummy))
	if pop:
		dummy.pop_in()
	spawned.emit(dummy)
	return dummy


func _on_standing_destroyed(d: CyborgDummy) -> void:
	if d != dummy:
		return
	dummy = null

	# Respawn later (game time).
	get_tree().create_timer(settings.respawn_delay, false).timeout.connect(func() -> void:
		if dummy == null and is_inside_tree():
			respawns += 1
			spawn_standing(true))


# Slow walking dummy a few metres from `near` (the player).
func spawn_walker(near: Vector3) -> CyborgDummy:
	var at := near + Vector3(0, 0, -4.0)
	at.x = clampf(at.x, -8.0, 8.0)  # Keep it in the yard.
	at.z = clampf(at.z, -9.0, 9.0)
	var w := _make(at)
	w.walking = true
	w.pop_in()
	walkers.append(w)
	w.destroyed.connect(func() -> void: walkers.erase(w))
	spawned.emit(w)
	return w


# Safety: a cut part that goes non-finite (physics blow-up) gets removed instead of spamming.
func _physics_process(_d: float) -> void:
	for c in debris.get_children():
		if c is Node3D and not (c as Node3D).global_transform.is_finite():
			c.queue_free()
