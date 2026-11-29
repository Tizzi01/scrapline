class_name SlashSettings
extends Resource
## EVERY slash tuning value (live copy: res://settings/slash.tres). The SLASH debug panel edits a.
## Runtime copy with sliders; COPY VALUES prints them so good numbers can be pasted back here.

@export_group("Control")
@export_enum("STICK + DRAW", "ONE FINGER") var mode := 0  ## A = fixed stick and draw the swing, B = draw a dash line.
@export_range(1.0, 5.0, 0.05) var ring_radius := 2.6       ## SWING RANGE (m): the dotted ring under Hinge, about a third of the screen width at the ARCHERO 55 camera. Power-ups can grow it.
@export_range(0.25, 1.0, 0.05) var stroke_turns := 0.75    ## Max stroke = this x the ring's circumference (0.75 = 270 degrees). Same rule for the ONE FINGER dash line.
@export_range(0.0, 1.0, 0.05) var min_reach := 0.7          ## The blade tip stays at least this share of the ring out (the whole blade, hilt to tip, cuts).
@export_range(0.0, 40.0, 1.0) var arm_px := 10.0            ## Finger travel (px, 1080 wide layout) before a stroke starts.

@export_group("Swing")
@export_range(180.0, 3600.0, 10.0) var swing_speed := 1500.0  ## SWING SPEED: fastest the blade can turn (deg / s); a faster finger is clipped to this.
@export_range(0.0, 10.0, 0.1) var min_cut_speed := 2.5        ## The blade tip must move this fast (m / s) to cut (a still blade never cuts).
@export_range(0.0, 1.0, 0.01) var recovery_full := 0.42      ## RECOVERY after a full-length swing (s), scaled by stroke length.
@export_range(0.0, 0.3, 0.01) var recovery_min := 0.06       ## Recovery after a tiny flick (s).
@export_range(0.0, 1.5, 0.05) var lunge := 0.55               ## Hinge leans / steps this far (m, visual only) toward a tip out near the ring.

@export_group("One finger")
@export_range(4.0, 60.0, 0.5) var dash_speed := 22.0       ## DASH SPEED along the drawn line (m / s, game time).
@export_range(0.05, 1.0, 0.01) var draw_slowmo := 0.28     ## SLOW-MO while the finger is down (time scale).
@export_range(0.2, 2.0, 0.05) var dash_cut_width := 1.0    ## Cut reach on each side of the dash line (m).

@export_group("Juice")
@export_range(0.0, 120.0, 1.0) var hitstop_ms := 40.0        ## HIT-STOP on each cut (ms, real time).
@export_range(0.0, 0.6, 0.01) var shake := 0.14              ## SHAKE strength (m of camera kick along the swing).
@export_range(0.02, 0.5, 0.01) var shake_time := 0.16        ## How long the shake lasts (s).
@export_range(0.05, 1.0, 0.01) var kill_slowmo := 0.3        ## SLOW-MO on a kill (time scale).
@export_range(0.0, 0.6, 0.01) var kill_slowmo_time := 0.2    ## How long the kill slow-mo lasts (s, real time).
@export_range(0.0, 3.0, 0.05) var goo_amount := 1.0          ## GOO: particles and splats per cut (1 = normal).
@export_range(0.0, 12.0, 0.1) var part_fling := 4.5          ## How hard cut parts fly off (m / s).
@export_range(0.0, 30.0, 0.5) var part_spin := 11.0          ## How fast they tumble (rad / s).
@export_range(0.03, 0.4, 0.01) var trail_time := 0.13        ## The cobalt blade trail's length in time (s).
@export_range(0.0, 0.3, 0.01) var flash_time := 0.09         ## White impact flash on a cut part (s).
@export_range(1.0, 12.0, 0.5) var debris_life := 5.0          ## Cut parts stay this long, then sink (s).
@export_range(1.0, 15.0, 0.5) var splat_life := 6.0           ## Goo splats on the ground fade after this (s).

@export_group("Body swing")
@export_range(0.0, 1.5, 0.05) var body_twist := 1.0     ## How much hips, waist and chest twist into the swing.
@export_range(0.1, 1.0, 0.05) var settle := 0.45         ## Spring damping: low = more overshoot and wobble, 1 = no overshoot.
@export_range(4.0, 40.0, 0.5) var body_speed := 18.0     ## How fast the body follows the blade (spring stiffness, 1 / s).
@export_range(0.0, 2.0, 0.05) var cloth_lag := 1.0       ## Follow-through of the hood tip, back flap and sash.

## The slider rows for the SLASH debug panel: [key, label, min, max, step, format].
const SLIDERS := [
	["ring_radius", "SWING RANGE", 1.0, 5.0, 0.05, "%.2f m"],
	["stroke_turns", "MAX STROKE", 0.25, 1.0, 0.05, "%.2f turn"],
	["swing_speed", "SWING SPEED", 180.0, 3600.0, 10.0, "%d d/s"],
	["recovery_full", "RECOVERY", 0.0, 1.0, 0.01, "%.2f s"],
	["lunge", "LUNGE", 0.0, 1.5, 0.05, "%.2f m"],
	["dash_speed", "DASH SPEED", 4.0, 60.0, 0.5, "%.1f m/s"],
	["draw_slowmo", "DRAW SLOW-MO", 0.05, 1.0, 0.01, "x%.2f"],
	["hitstop_ms", "HIT-STOP", 0.0, 120.0, 1.0, "%d ms"],
	["shake", "SHAKE", 0.0, 0.6, 0.01, "%.2f"],
	["kill_slowmo", "KILL SLOW-MO", 0.05, 1.0, 0.01, "x%.2f"],
	["kill_slowmo_time", "KILL SLOW TIME", 0.0, 0.6, 0.01, "%.2f s"],
	["goo_amount", "GOO", 0.0, 3.0, 0.05, "x%.2f"],
	["part_fling", "PART FLING", 0.0, 12.0, 0.1, "%.1f"],
	["body_twist", "BODY TWIST", 0.0, 1.5, 0.05, "%.2f"],
	["settle", "SETTLE", 0.1, 1.0, 0.05, "%.2f"],
	["cloth_lag", "CLOTH LAG", 0.0, 2.0, 0.05, "%.2f"],
]


## Max stroke / dash length in metres (the 270 degree rule).
func max_stroke() -> float:
	return stroke_turns * TAU * ring_radius


## Recovery for a stroke of `length` metres.
func recovery_for(length: float) -> float:
	var k := clampf(length / maxf(0.01, max_stroke()), 0.0, 1.0)
	return lerpf(recovery_min, recovery_full, k)


func copy_text() -> String:
	var parts := ["slash mode=%s" % ("A" if mode == 0 else "B")]
	for row in SLIDERS:
		var key: String = row[0]
		var v: float = get(key)
		var fmt: String = row[5]
		parts.append("%s=%s" % [key, ("%d" % roundi(v)) if fmt.contains("%d") else ("%.2f" % v)])
	return " ".join(parts)
