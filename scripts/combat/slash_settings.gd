class_name SlashSettings
extends Resource
# Every slash tuning value, live copy is res://settings/slash.tres.
# The SLASH panel edits a runtime copy, COPY VALUES prints it to paste back here.

@export_group("Control")
@export_enum("STICK + DRAW", "ONE FINGER") var mode := 0  ## A = stick and draw the swing, B = draw a dash line.
@export_enum("DRAW THEN RELEASE", "LIVE") var draw_style := 0  ## 0 = go on lift, 1 = follow the finger.
@export_range(1.0, 5.0, 0.05) var ring_radius := 2.6  ## Swing range (m), cut anywhere in it, no walking.
@export_range(0.25, 1.0, 0.05) var stroke_turns := 0.75  ## Ink = this x circumference, also caps the turn.
@export_range(0.0, 40.0, 1.0) var arm_px := 10.0  ## Finger travel (px) before a ONE FINGER dash starts.
@export_range(0.0, 1.0, 0.05) var min_stroke := 0.3  ## Shorter lines (m) do nothing on release.

@export_group("Swing")
@export_range(4.0, 60.0, 0.5) var swing_speed := 22.0  ## How fast the tip runs along the line (m/s, average).
@export_range(0.0, 1.0, 0.05) var swing_ease := 0.5  ## 0 = constant speed, 1 = full ease in / out.
@export_range(0.0, 10.0, 0.1) var min_cut_speed := 2.5  ## Tip must move this fast (m/s) to cut.
@export_range(0.0, 1.0, 0.01) var recovery_full := 0.42  ## After a full swing (s), scaled by length.
@export_range(0.0, 0.3, 0.01) var recovery_min := 0.06  ## Recovery after a tiny flick (s).
@export_range(3.0, 40.0, 0.5) var impact_ref_speed := 14.0  ## Blade speed (m/s) for a normal hit.

@export_group("Body solve")
@export_range(0.3, 1.4, 0.02) var tip_height := 0.8  ## Tip height for mid-range cuts (m), close cuts go lower.
@export_range(0.0, 1.2, 0.05) var step_back := 0.0  ## Last resort step back for close lines (m), 0 = feet stay planted.
@export_range(0.0, 1.0, 0.05) var arm_pull_in := 1.0  ## Close cuts: pull the sword arm in (bent elbow, hands at the chest).
@export_range(0.0, 40.0, 1.0) var waist_lean_back := 18.0  ## Close cuts: how far he arches back from the waist (deg).
@export_range(0.0, 1.6, 0.05) var lunge := 1.0  ## How far he lunges toward a line near the ring (m).
@export_range(0.0, 0.4, 0.01) var crouch := 0.16  ## Hip drop for low close cuts and deep lunges (m).
@export_range(90.0, 300.0, 5.0) var hop_threshold := 200.0  ## Sweeps past this (deg) hop, 300 = never.
@export_range(0.0, 0.3, 0.01) var hop_height := 0.12  ## Hop height (m).
@export_range(0.0, 1.0, 0.05) var ik_stiffness := 1.0  ## 1 = tip exactly on the line, lower = looser.
@export_range(0.0, 0.3, 0.01) var follow_lag := 0.07  ## How far hips, waist and step lag the blade (s).
@export_range(-0.6, 1.0, 0.05) var blade_lean := 0.3  ## 0 = straight out from shoulder, 1 = along the line.

@export_group("Swing style (step 2F)")
@export_range(0.4, 1.8, 0.05) var max_stride := 1.0  ## Longest lunge, foot to foot (m), past it he walks.
@export_range(0.1, 0.6, 0.01) var lunge_depth := 0.32  ## How low the hips may drop in a long lunge (m).
@export_range(0.0, 1.0, 0.05) var blade_arc := 0.6  ## Starts high, dips mid cut, rises at the end (m).
@export_range(0.0, 1.5, 0.05) var stroke_follow := 1.0  ## How much the blade goes up and down with the shape you draw.
@export_range(0.0, 2.0, 0.05) var windup := 1.0  ## How far the blade is raised and pulled back first (x).
@export_range(0.0, 2.0, 0.05) var follow_through := 1.0  ## How far the blade carries on past the line end (x).
@export_range(0.0, 1.0, 0.05) var blade_snap := 0.35  ## Blade trails the hand early, snaps ahead late.
@export_range(0.0, 150.0, 5.0) var wrist_roll := 70.0  ## Wrist rolls the blade over at the end (deg).
@export_range(0.0, 1.0, 0.05) var two_hand := 1.0  ## Off hand joins the grip on wide cuts (0 = never).
@export_range(0.0, 1.0, 0.05) var screen_lock := 1.0  ## 1 = tip sits on the line as seen on screen.

@export_group("One finger")
@export_range(4.0, 60.0, 0.5) var dash_speed := 22.0  ## Dash speed along the line (m/s, game time).
@export_range(0.05, 1.0, 0.01) var draw_slowmo := 0.28  ## Slow-mo while the finger is down (time scale).
@export_range(0.2, 2.0, 0.05) var dash_cut_width := 1.0  ## Cut reach each side of the dash line (m).

@export_group("Look")
@export_range(0.05, 1.0, 0.01) var ring_alpha := 0.3  ## Dotted ring opacity when idle.
@export_range(0.05, 1.0, 0.01) var ring_alpha_draw := 0.5  ## ... and while a line is drawn.

@export_group("Juice")
@export_range(0.0, 2.5, 0.05) var hit_impact := 1.0  ## One knob: hit-stop, camera kick and flash (1 = normal).
@export_range(0.0, 120.0, 1.0) var hitstop_ms := 40.0  ## Hit-stop per cut (ms, real time) at the ref speed.
@export_range(0.0, 0.6, 0.01) var shake := 0.14  ## Camera kick along the swing (m).
@export_range(0.02, 0.5, 0.01) var shake_time := 0.16  ## How long the shake lasts (s).
@export_range(0.05, 1.0, 0.01) var kill_slowmo := 0.3  ## Slow-mo on a kill (time scale).
@export_range(0.0, 0.6, 0.01) var kill_slowmo_time := 0.2  ## How long the kill slow-mo lasts (s, real time).
@export_range(0.0, 3.0, 0.05) var goo_amount := 1.0  ## Goo particles and splats per cut (1 = normal).
@export_range(0.0, 12.0, 0.1) var part_fling := 4.5  ## How hard cut parts fly off (m/s).
@export_range(0.0, 30.0, 0.5) var part_spin := 11.0  ## How fast they tumble (rad/s).
@export_range(0.03, 0.4, 0.01) var trail_time := 0.13  ## Cobalt blade trail length in time (s).
@export_range(0.0, 0.3, 0.01) var flash_time := 0.09  ## White impact flash on a cut part (s).
@export_range(1.0, 12.0, 0.5) var debris_life := 5.0  ## Cut parts stay this long, then sink (s).
@export_range(1.0, 15.0, 0.5) var splat_life := 6.0  ## Goo splats on the ground fade after this (s).

@export_group("Clang (junk props)")
@export_range(0.0, 1.0, 0.01) var stun_time := 0.3  ## No move / swing after bouncing off junk (s, game time).
@export_range(0.0, 2.0, 0.05) var bounce_strength := 1.0  ## Scales rebound, stagger and prop shove.
@export_range(0.0, 1.6, 0.05) var clang_height := 0.45  ## Junk lower than this (m) never stops the blade.
@export_range(0.0, 150.0, 1.0) var clang_hitstop_ms := 90.0  ## Freeze on hitting junk (ms, real time).
@export_range(0.0, 3.0, 0.05) var sparks := 1.0  ## Sparks off the metal (1 = normal).
@export_range(0.0, 1.5, 0.05) var bounce_back := 0.8  ## Tip rebound back along the line (m, at strength 1).
@export_range(0.03, 0.3, 0.01) var recoil_time := 0.11  ## Rebound time (s), the rest of the stun is wobble.
@export_range(0.0, 0.6, 0.01) var stagger_back := 0.32  ## Body knock back from the clang (m, at strength 1).
@export_range(0.0, 0.6, 0.01) var clang_shake := 0.28  ## Camera kick on a clang, back against the swing.
@export_range(0.0, 6.0, 0.1) var prop_shove := 2.2  ## Pushables knocked this fast (m/s, at strength 1).

@export_group("Body swing")
@export_range(0.0, 1.5, 0.05) var body_twist := 1.0  ## How much hips, waist and chest twist into the swing.
@export_range(30.0, 180.0, 5.0) var waist_turn := 150.0  ## How far he twists at the waist before his feet turn (deg).
@export_range(0.1, 1.0, 0.05) var settle := 0.45  ## Spring damping: low = wobbly overshoot, 1 = none.
@export_range(4.0, 40.0, 0.5) var body_speed := 18.0  ## How fast the body settles (spring, 1/s).
@export_range(0.0, 2.0, 0.05) var cloth_lag := 1.0  ## Follow-through of hood tip, back flap and sash.

# ---- slash panel rows
# [key, label, min, max, step, format, hint, basic], basic = in the short BASIC list.
const SLIDERS := [
	["swing_speed", "SWING SPEED", 4.0, 60.0, 0.5, "%.1f m/s",
		"how fast the blade runs along the line you draw", true],
	["ring_radius", "SWING RANGE", 1.0, 5.0, 0.05, "%.2f m",
		"size of the dotted ring: how far he can cut without walking", true],
	["recovery_full", "RECOVERY", 0.0, 1.0, 0.01, "%.2f s",
		"the short wait after a full swing before the next one", true],
	["stun_time", "STUN TIME", 0.0, 1.0, 0.01, "%.2f s",
		"how long he is dazed after the blade bounces off junk", true],
	["hit_impact", "HIT IMPACT", 0.0, 2.5, 0.05, "x%.2f",
		"how hard a cut lands: freeze, camera kick and flash together", true],
	["goo_amount", "GOO", 0.0, 3.0, 0.05, "x%.2f",
		"how much green goo splashes out of a cut robot", true],
	["stroke_turns", "LINE LENGTH", 0.25, 1.0, 0.05, "%.2f turn",
		"how long one line can be (0.75 = three quarters of the ring)", false],
	["swing_ease", "SMOOTH SWING", 0.0, 1.0, 0.05, "%.2f",
		"0 = the blade moves at one speed, 1 = it speeds up and slows down", false],
	["step_back", "STEP BACK", 0.0, 1.2, 0.05, "%.2f m",
		"last resort: steps back for close cuts (0 = his feet stay planted)", false],
	["arm_pull_in", "ARM PULL-IN", 0.0, 1.0, 0.05, "%.2f",
		"close cuts: he pulls the sword arm in, elbow bent, hands near his chest", false],
	["waist_lean_back", "WAIST LEAN BACK", 0.0, 40.0, 1.0, "%d deg",
		"close cuts: how far he leans back from the waist to make room", false],
	["lunge", "LUNGE", 0.0, 1.6, 0.05, "%.2f m",
		"how far he steps forward when you cut far from him", false],
	["crouch", "CROUCH", 0.0, 0.4, 0.01, "%.2f m",
		"how low he bends for close cuts and deep lunges", false],
	["hop_threshold", "HOP ON BIG SWINGS", 90.0, 300.0, 5.0, "%d deg",
		"a swing turning more than this makes him hop (300 = never)", false],
	["ik_stiffness", "BLADE ON LINE", 0.0, 1.0, 0.05, "%.2f",
		"1 = the blade tip stays exactly on your line, lower = looser", false],
	["follow_lag", "BODY DELAY", 0.0, 0.3, 0.01, "%.2f s",
		"how far his hips and feet lag behind the blade", false],
	["blade_lean", "BLADE LEAN", -0.6, 1.0, 0.05, "%.2f",
		"0 = blade points straight out, 1 = it leans along the line", false],
	["max_stride", "LUNGE STRIDE", 0.4, 1.8, 0.05, "%.2f m",
		"longest lunge step (back foot stays planted); farther points make him walk", false],
	["lunge_depth", "LUNGE DEPTH", 0.1, 0.6, 0.01, "%.2f m",
		"how low his hips may drop in a long lunge", false],
	["blade_arc", "BLADE ARC", 0.0, 1.0, 0.05, "%.2f m",
		"the blade starts high, dips through the cut and rises at the end (0 = flat)", false],
	["windup", "WIND-UP", 0.0, 2.0, 0.05, "x%.2f",
		"how far he raises and pulls back the blade before the cut", false],
	["follow_through", "FOLLOW-THROUGH", 0.0, 2.0, 0.05, "x%.2f",
		"how far the blade carries on after the end of your line", false],
	["blade_snap", "BLADE SNAP", 0.0, 1.0, 0.05, "%.2f",
		"the blade trails his hand early, then whips ahead at the end", false],
	["wrist_roll", "WRIST ROLL", 0.0, 150.0, 5.0, "%d deg",
		"how far his wrist rolls the blade over at the end of a cut", false],
	["two_hand", "TWO-HAND GRIP", 0.0, 1.0, 0.05, "%.2f",
		"his free hand grabs the handle on wide cuts (0 = never)", false],
	["screen_lock", "TIP ON YOUR LINE", 0.0, 1.0, 0.05, "%.2f",
		"1 = the raised tip sits exactly on your line as you see it", false],
	["tip_height", "BLADE HEIGHT", 0.3, 1.4, 0.02, "%.2f m",
		"how high the blade tip swings for normal cuts (close cuts go lower)", false],
	["clang_height", "JUNK HEIGHT", 0.0, 1.6, 0.05, "%.2f m",
		"junk lower than this does not stop the blade (a lying tyre is 0.26 m)", false],
	["ring_alpha", "RING SEE-THROUGH", 0.05, 1.0, 0.01, "%.2f",
		"how visible the dotted ring is", false],
	["impact_ref_speed", "NORMAL HIT SPEED", 3.0, 40.0, 0.5, "%.1f m/s",
		"blade speed that gives a normal hit; faster cuts hit harder", false],
	["dash_speed", "DASH SPEED", 4.0, 60.0, 0.5, "%.1f m/s",
		"ONE FINGER: how fast he dashes along the line", false],
	["draw_slowmo", "DRAW SLOW-MO", 0.05, 1.0, 0.01, "x%.2f",
		"ONE FINGER: game speed while your finger is down", false],
	["hitstop_ms", "HIT-STOP", 0.0, 120.0, 1.0, "%d ms",
		"the short freeze on each cut", false],
	["shake", "SHAKE", 0.0, 0.6, 0.01, "%.2f",
		"how hard the camera kicks on a cut", false],
	["kill_slowmo", "KILL SLOW-MO", 0.05, 1.0, 0.01, "x%.2f",
		"game speed for a moment after a robot is destroyed", false],
	["kill_slowmo_time", "KILL SLOW TIME", 0.0, 0.6, 0.01, "%.2f s",
		"how long that kill slow-mo lasts", false],
	["part_fling", "PART FLING", 0.0, 12.0, 0.1, "%.1f",
		"how hard cut-off parts fly away", false],
	["body_twist", "BODY TWIST", 0.0, 1.5, 0.05, "%.2f",
		"how much his hips, waist and chest turn into the swing", false],
	["stroke_follow", "STROKE FOLLOW", 0.0, 1.5, 0.05, "%.2f",
		"how much the blade goes up and down with the shape you draw", false],
	["waist_turn", "WAIST TURN", 30.0, 180.0, 5.0, "%d deg",
		"how far he twists at the waist before his feet turn", false],
	["settle", "SETTLE", 0.1, 1.0, 0.05, "%.2f",
		"low = his body overshoots and wobbles, 1 = no wobble", false],
	["cloth_lag", "CLOTH LAG", 0.0, 2.0, 0.05, "%.2f",
		"how much the hood tip, back flap and sash trail behind", false],
	["bounce_strength", "BOUNCE STRENGTH", 0.0, 2.0, 0.05, "x%.2f",
		"how hard the blade bounces back off junk", false],
	["clang_hitstop_ms", "CLANG HIT-STOP", 0.0, 150.0, 1.0, "%d ms",
		"the freeze when the blade hits junk", false],
	["sparks", "SPARKS", 0.0, 3.0, 0.05, "x%.2f",
		"how many sparks fly when the blade hits junk", false],
]


# Ink per stroke in metres, refilled after each swing.
func max_stroke() -> float:
	return stroke_turns * TAU * ring_radius


# Most one swing may turn around Hinge (rad), same share of a turn as the ink.
func max_rotation() -> float:
	return stroke_turns * TAU


# Recovery for a stroke of `length` metres.
func recovery_for(length: float) -> float:
	var k := clampf(length / maxf(0.01, max_stroke()), 0.0, 1.0)
	return lerpf(recovery_min, recovery_full, k)


func copy_text() -> String:
	# Header, then key=value for every slider.
	var parts := ["slash mode=%s style=%s quality=%s" % [
		"A" if mode == 0 else "B", "DRAW" if draw_style == 0 else "LIVE", Quality.label()
	]]
	for row in SLIDERS:
		var key: String = row[0]
		var v: float = get(key)
		var fmt: String = row[5]
		parts.append("%s=%s" % [key, ("%d" % roundi(v)) if fmt.contains("%d") else ("%.2f" % v)])
	return " ".join(parts)
