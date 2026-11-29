class_name Quality
extends Node
# Render quality LOW / MED / HIGH (settings/quality.tres) or AUTO from measured fps.
# Other code reads the static values (Quality.max_debris ...), main.gd adds one Quality node.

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

@export var levels: QualityTiers  ## The LOW / MED / HIGH numbers (settings/quality.tres).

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
	if levels != null:
		tiers = levels
	var q := settings()
	auto = true
	var start := q.web_start if OS.has_feature("web") else q.native_start

	# Web debug: ?q=low|med|high fixes the level, ?dpr=1.25 caps pixel ratio, ?noshadow=1.
	var qs := _query()
	for i in NAMES.size():
		if qs.contains("q=" + String(NAMES[i]).to_lower()):
			start = i
			auto = false
	if qs.contains("dpr="):
		_dpr_override = qs.substr(qs.find("dpr=") + 4).split("&")[0].to_float()
	apply(start)
	get_viewport().size_changed.connect(func() -> void: _rescale())
	if qs.contains("noshadow=1"):
		_noshadow.call_deferred()

	# Measuring hook: window.scraplineCmd(cmd, value).
	if OS.has_feature("web"):
		_cb = JavaScriptBridge.create_callback(_js_cmd)
		JavaScriptBridge.get_interface("window").scraplineCmd = _cb


var _cb: JavaScriptObject


# 'q' 0..2, 'shadow' 0|1, 'dpr' x, 'scale' x, 'outline' 0|1.
func _js_cmd(args: Array) -> void:
	var cmd := str(args[0]) if args.size() > 0 else ""
	var v := float(args[1]) if args.size() > 1 else 0.0
	match cmd:
		"q":
			choose(int(v))
		"shadow":
			for n in get_tree().root.find_children("*", "DirectionalLight3D", true, false):
				(n as DirectionalLight3D).shadow_enabled = v > 0.5
		"dpr":
			_dpr_override = v
			_web_dpr(v)
		"scale":
			get_viewport().scaling_3d_scale = v
			scale = v
		"outline":
			Looks.set_outline(v > 0.5)


var _dpr_override := 0.0
var _dpr_applied := -1.0


static func _query() -> String:
	if OS.has_feature("web"):
		var q = JavaScriptBridge.eval("location.search", true)
		return str(q) if q != null else ""
	return ""


func _noshadow() -> void:
	for n in get_tree().root.find_children("*", "DirectionalLight3D", true, false):
		(n as DirectionalLight3D).shadow_enabled = false


# Pick a level by hand (SLASH panel), auto_on goes back to AUTO from here.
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

	# Resolution and shadows.
	_web_dpr(_dpr_override if _dpr_override > 0.0 else q.max_dpr[tier])
	_rescale()
	RenderingServer.directional_shadow_atlas_set_size(q.shadow_size[tier], true)
	RenderingServer.directional_soft_shadow_filter_set_quality(
			q.shadow_filter[tier] as RenderingServer.ShadowQuality)

	# Fx budgets.
	max_debris = q.max_debris[tier]
	max_splats = q.max_splats[tier]
	goo_scale = q.goo_scale[tier]
	drip = q.drip[tier]


# Web: cap the canvas pixel ratio via window.devicePixelRatio, then make the page resize.
func _web_dpr(cap: float) -> void:
	if not OS.has_feature("web") or absf(cap - _dpr_applied) < 0.01:
		return
	_dpr_applied = cap
	JavaScriptBridge.eval("(function(){if(window.__realDPR===undefined){window.__realDPR=window.devicePixelRatio||1;}var c=%.3f;Object.defineProperty(window,'devicePixelRatio',{configurable:true,get:function(){return Math.min(window.__realDPR,c);}});window.dispatchEvent(new Event('resize'));})()" % cap, true)


# 3D render scale for the current window size and level.
func _rescale() -> void:
	var q := settings()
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


func _reset_sample() -> void:
	_t = 0.0
	_frames = 0
	_warmup = 0.6


func _process(delta: float) -> void:
	# Real time, so slow-mo doesn't fake the fps.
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

	# Collect one fps sample.
	_t += real
	_frames += 1
	var q := settings()
	if _t < q.sample_time:
		return
	fps_avg = float(_frames) / _t
	_reset_sample()

	if _probing:
		# One level up was tried: keep it only if it still runs near the top.
		_probing = false
		_locked = true
		if fps_avg < q.up_fps - 5.0:
			apply(tier - 1)
		return

	# Step down, try one up once, or settle.
	if fps_avg < q.down_fps and tier > LOW:
		apply(tier - 1)
	elif fps_avg >= q.up_fps and tier < HIGH and not _probed_up:
		_probed_up = true
		_probing = true
		apply(tier + 1)
	elif fps_avg >= q.down_fps:
		_locked = true


# Web only: window.scraplineStats for checking a real browser.
func _publish() -> void:
	if not OS.has_feature("web"):
		return
	var vp := get_viewport().get_viewport_rid()
	if not _measuring:
		RenderingServer.viewport_set_measure_render_time(vp, true)
		_measuring = true

	# Counters.
	var dc := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var tri := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	var pf := Engine.get_physics_frames()
	var steps := float(pf - _pf_last) / maxf(0.001, float(Engine.get_process_frames() - _f_last))
	_pf_last = pf
	_f_last = Engine.get_process_frames()

	# Push to the page.
	JavaScriptBridge.eval("window.scraplineStats={canvas:(document.querySelector('canvas')||{}).width+'x'+(document.querySelector('canvas')||{}).height,fps:%d,draw_calls:%d,triangles:%d,quality:'%s',scale:%.2f,auto_avg:%.1f,process_ms:%.1f,physics_ms:%.1f,physics_steps_per_frame:%.2f,render_cpu_ms:%.1f,render_gpu_ms:%.1f,bodies:%d}" % [
			Engine.get_frames_per_second(), dc, tri, label(), scale, fps_avg,
			Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
			Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
			steps,
			RenderingServer.viewport_get_measured_render_time_cpu(vp)
					+ RenderingServer.get_frame_setup_time_cpu(),
			RenderingServer.viewport_get_measured_render_time_gpu(vp),
			Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS)], true)


var _measuring := false
var _pf_last := 0
var _f_last := 0
