class_name DummySpawner
extends Node3D
## Keeps one standing CYBORG DUMMY at settings.spawn: when it is destroyed, a new one pops up.
## Respawn_delay seconds later (game time). spawn_walker() adds a slow walking one (the debug.
## WALKER button); walkers do not respawn. Cut parts land in the Debris child.

signal spawned(d: CyborgDummy)

@export var settings: DummySettings
@export var auto_spawn := true

var dummy: CyborgDummy          ## The standing one (null while waiting to respawn).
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
	dummy = _make(settings.spawn)
	dummy.destroyed.connect(_on_standing_destroyed.bind(dummy))
	if pop:
		dummy.pop_in()
	spawned.emit(dummy)
	return dummy


func _on_standing_destroyed(d: CyborgDummy) -> void:
	if d != dummy:
		return
	dummy = null
	get_tree().create_timer(settings.respawn_delay, false).timeout.connect(func() -> void:
		if dummy == null and is_inside_tree():
			respawns += 1
			spawn_standing(true))


## A slow walking dummy a few metres from `near` (the player), facing away to start.
func spawn_walker(near: Vector3) -> CyborgDummy:
	var at := near + Vector3(0, 0, -4.0)
	at.x = clampf(at.x, -8.0, 8.0)
	at.z = clampf(at.z, -9.0, 9.0)
	var w := _make(at)
	w.walking = true
	w.pop_in()
	walkers.append(w)
	w.destroyed.connect(func() -> void: walkers.erase(w))
	spawned.emit(w)
	return w


## Safety: a cut part that ever goes non-finite (a physics blow-up) is removed instead of spamming.
func _physics_process(_d: float) -> void:
	for c in debris.get_children():
		if c is Node3D and not (c as Node3D).global_transform.is_finite():
			c.queue_free()
