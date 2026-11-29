class_name Quality
extends Node
## Render QUALITY: LOW / MED / HIGH (numbers in res://settings/quality.tres), or AUTO (default),
## which starts at MED on the web, measures the FPS for a few seconds and steps down when it is too
## low (or tries one level up once when there is room). What a level changes:
##   - 3D render scale (the UI stays sharp): render_scale, capped by max_mpix (a DPR 2 laptop screen
##     is 5 million pixels; integrated GPUs choke on that), MSAA,
##   - sun shadow map size and filter cost,
##   - goo drops per burst, goo splats on the ground, flying debris pieces, drips.
## Other code reads the static values (Quality.max_debris ...). main.gd adds one Quality node.
## Web: window.scraplineStats = {fps, draw_calls, triangles, quality, scale} is refreshed every second.

enum { LOW, MED, HIGH }
const NAMES := ["LOW", "MED", "HIGH"]

static var tier := HIGH
static var auto := true
static var max_debris := 18
static var max_splats := 36
static var goo_scale := 1.0
static var drip := 10
static var scale := 1.0
static var fps_avg := 0.0
static var tiers: QualityTiers

var _t := 0.0
var _frames := 0
var _probed_up := false
var _probing := false
var _locked := false
var _stats_t := 0.0
var _warmup := 1.0


static func settings() -> QualityTiers:
	if tiers == null:
		tiers = load("res://settings/quality.tres") as QualityTiers
		if tiers == null:
			tiers = QualityTiers.new()
	return tiers


static func label() -> String:
	return ("AUTO " if auto else "") + NAMES[tier]


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var q := settings()
	auto = true
	apply(q.web_start if OS.has_feature("web") else q.native_start)
	get_viewport().size_changed.connect(func() -> void: apply(tier))


## Pick a level by hand (the SLASH panel). auto_on = true goes back to AUTO from this level.
func choose(level: int, auto_on := false) -> void:
	auto = auto_on
	_locked = false
	_probed_up = false
	_probing = false
	_reset_sample()
	apply(level)


func apply(level: int) -> void:
	var q := settings()
	tier = clampi(level, LOW, HIGH)
	var vp := get_viewport()
	var px := float(vp.get_visible_rect().size.x * vp.get_visible_rect().size.y)
	if vp.get_window() != null:
		var ws := vp.get_window().size
		px = float(ws.x * ws.y)
	var cap := sqrt(q.max_mpix[tier] * 1e6 / maxf(1.0, px))
	scale = clampf(minf(q.render_scale[tier], cap), 0.25, 1.0)
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = scale
	vp.msaa_3d = Viewport.MSAA_2X if q.msaa[tier] == 1 else Viewport.MSAA_DISABLED
	RenderingServer.directional_shadow_atlas_set_size(q.shadow_size[tier], true)
	RenderingServer.directional_soft_shadow_filter_set_quality(q.shadow_filter[tier] as RenderingServer.ShadowQuality)
	max_debris = q.max_debris[tier]
	max_splats = q.max_splats[tier]
	goo_scale = q.goo_scale[tier]
	drip = q.drip[tier]


func _reset_sample() -> void:
	_t = 0.0
	_frames = 0
	_warmup = 0.6


func _process(delta: float) -> void:
	var real := delta / maxf(Engine.time_scale, 0.0001) if Engine.time_scale > 0.0 else delta
	_stats_t += real
	if _stats_t >= 1.0:
		_stats_t = 0.0
		_publish()
	if not auto or _locked:
		return
	if _warmup > 0.0:
		_warmup -= real
		return
	_t += real
	_frames += 1
	var q := settings()
	if _t < q.sample_time:
		return
	fps_avg = float(_frames) / _t
	_reset_sample()
	if _probing:
		# one level up was tried: keep it only if it still runs near the top
		_probing = false
		_locked = true
		if fps_avg < q.up_fps - 5.0:
			apply(tier - 1)
		return
	if fps_avg < q.down_fps and tier > LOW:
		apply(tier - 1)
	elif fps_avg >= q.up_fps and tier < HIGH and not _probed_up:
		_probed_up = true
		_probing = true
		apply(tier + 1)
	elif fps_avg >= q.down_fps:
		_locked = true


func _publish() -> void:
	if not OS.has_feature("web"):
		return
	var dc := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var tri := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	JavaScriptBridge.eval("window.scraplineStats={fps:%d,draw_calls:%d,triangles:%d,quality:'%s',scale:%.2f,auto_avg:%.1f}" % [Engine.get_frames_per_second(), dc, tri, label(), scale, fps_avg], true)
