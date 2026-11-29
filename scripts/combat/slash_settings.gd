class_name SlashSettings
extends Resource
## EVERY slash tuning value (live copy: res://settings/slash.tres). The SLASH debug panel edits a.
## Runtime copy with sliders; COPY VALUES prints them so good numbers can be pasted back here.

@export_group("Control")
@export_enum("STICK + DRAW", "ONE FINGER") var mode := 0  ## A = fixed stick and draw the swing, B = draw a dash line.
@export_enum("DRAW THEN RELEASE", "LIVE") var draw_style := 0  ## Both modes. DRAW THEN RELEASE: draw the line (a preview), lift = Hinge swings / dashes along it. LIVE: the blade follows the finger (A) or Hinge dashes while you draw (B).
@export_range(1.0, 5.0, 0.05) var ring_radius := 2.6       ## SWING RANGE (m): the dotted ring under Hinge is the AREA he can cut without walking. Any line inside it works.
@export_range(0.25, 1.0, 0.05) var stroke_turns := 0.75    ## INK per stroke = this x the ring's circumference (0.75 = "270 degrees"), refilled at once after the swing. Also caps one swing's rotation around Hinge to this x 360 degrees (no spiral spins).
@export_range(0.0, 40.0, 1.0) var arm_px := 10.0            ## Finger travel (px, 1080 wide layout) before a ONE FINGER dash starts.
@export_range(0.0, 1.0, 0.05) var min_stroke := 0.3         ## Shorter lines (m) do nothing on release.

@export_group("Swing")
@export_range(4.0, 60.0, 0.5) var swing_speed := 22.0     ## SWING SPEED: how fast the blade tip runs along the drawn line (m / s, average).
@export_range(0.0, 1.0, 0.05) var swing_ease := 0.5        ## 0 = constant speed, 1 = full ease-in / ease-out along the line.
@export_range(0.0, 10.0, 0.1) var min_cut_speed := 2.5        ## The blade tip must move this fast (m / s) to cut (a still blade never cuts).
@export_range(0.0, 1.0, 0.01) var recovery_full := 0.42      ## RECOVERY after a full-length swing (s), scaled by stroke length.
@export_range(0.0, 0.3, 0.01) var recovery_min := 0.06       ## Recovery after a tiny flick (s).
@export_range(3.0, 40.0, 0.5) var impact_ref_speed := 14.0    ## Blade speed (m / s) that gives a normal impact; faster = harder hit-stop, shake, goo, fling.

@export_group("Body solve")
@export_range(0.3, 1.4, 0.02) var tip_height := 0.8          ## The blade tip's height over the ground for mid-range cuts (m). Close cuts go lower (he bends down).
@export_range(0.0, 1.2, 0.05) var step_back := 0.75           ## STEP BACK: how far Hinge steps back for a line close to him (m).
@export_range(0.0, 1.6, 0.05) var lunge := 1.0                ## LUNGE: how far he steps / lunges toward a line out near the ring (m).
@export_range(0.0, 0.4, 0.01) var crouch := 0.16              ## CROUCH: how far the hips drop for low (close) cuts and deep lunges (m).
@export_range(90.0, 300.0, 5.0) var hop_threshold := 200.0    ## HOP: a swing that sweeps more than this (degrees around him) adds a small hop (300 = never).
@export_range(0.0, 0.3, 0.01) var hop_height := 0.12          ## Hop height (m).
@export_range(0.0, 1.0, 0.05) var ik_stiffness := 1.0         ## IK STIFFNESS: 1 = the tip is exactly on the line, lower = looser, more animation.
@export_range(0.0, 0.3, 0.01) var follow_lag := 0.07          ## FOLLOW LAG: how far behind the blade the hips, waist and step follow (s).
@export_range(-0.6, 1.0, 0.05) var blade_lean := 0.3          ## 0 = the blade points straight out from the shoulder, 1 = along the line's direction, below 0 = the tip trails.

@export_group("Swing style (step 2F)")
@export_range(0.4, 1.8, 0.05) var max_stride := 1.0         ## LUNGE STRIDE: the longest lunge, back foot planted to front foot (m; his legs also limit it). Past it he walks.
@export_range(0.1, 0.6, 0.01) var lunge_depth := 0.32         ## LUNGE DEPTH: how low the hips may drop in a long lunge (m).
@export_range(0.0, 1.0, 0.05) var blade_arc := 0.45          ## BLADE ARC: the blade starts high, dips through the middle and rises at the end (m at a full stroke).
@export_range(0.0, 2.0, 0.05) var windup := 1.0              ## WIND-UP: how far the blade is raised and pulled back before the cut (x).
@export_range(0.0, 2.0, 0.05) var follow_through := 1.0      ## FOLLOW-THROUGH: how far the blade carries on past the end of the line (x).
@export_range(0.0, 1.0, 0.05) var blade_snap := 0.35         ## BLADE SNAP: the blade trails the hand early in the cut and snaps ahead late.
@export_range(0.0, 150.0, 5.0) var wrist_roll := 70.0        ## WRIST ROLL: the wrist rolls the blade over at the end of the cut (degrees).
@export_range(0.0, 1.0, 0.05) var two_hand := 1.0            ## TWO-HAND GRIP: the off hand joins the grip on wide cuts (0 = never).
@export_range(0.0, 1.0, 0.05) var screen_lock := 1.0         ## TIP ON YOUR LINE: 1 = the raised blade tip sits exactly on the line as you see it on screen, 0 = straight above the ground point.

@export_group("One finger")
@export_range(4.0, 60.0, 0.5) var dash_speed := 22.0       ## DASH SPEED along the drawn line (m / s, game time).
@export_range(0.05, 1.0, 0.01) var draw_slowmo := 0.28     ## SLOW-MO while the finger is down (time scale).
@export_range(0.2, 2.0, 0.05) var dash_cut_width := 1.0    ## Cut reach on each side of the dash line (m).

@export_group("Look")
@export_range(0.05, 1.0, 0.01) var ring_alpha := 0.3        ## RING ALPHA: the dotted ring's opacity when idle (subtle).
@export_range(0.05, 1.0, 0.01) var ring_alpha_draw := 0.5   ## ... and while a line is drawn.

@export_group("Juice")
@export_range(0.0, 2.5, 0.05) var hit_impact := 1.0          ## HIT IMPACT: one knob for how hard a cut lands (scales the hit-stop, the camera kick and the flash; 1 = normal).
@export_range(0.0, 120.0, 1.0) var hitstop_ms := 40.0        ## HIT-STOP on each cut (ms, real time), at the reference blade speed.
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

@export_group("Clang (junk props)")
@export_range(0.0, 1.0, 0.01) var stun_time := 0.3           ## STUN TIME: after the blade bounces off junk Hinge cannot move or swing for this long (s, game time).
@export_range(0.0, 2.0, 0.05) var bounce_strength := 1.0     ## BOUNCE STRENGTH: scales the blade's rebound, HINGE's stagger back and the shove on pushable props.
@export_range(0.0, 1.6, 0.05) var clang_height := 0.45      ## Junk HEIGHT: junk whose top is lower than this (m) never stops the blade (a lying tyre is 0.26 m); a blade that really swings lower than it still hits what it touches.
@export_range(0.0, 150.0, 1.0) var clang_hitstop_ms := 90.0  ## CLANG HIT-STOP: freeze when the blade hits junk (ms, real time).
@export_range(0.0, 3.0, 0.05) var sparks := 1.0              ## SPARKS: how many sparks fly off the metal (1 = normal).
@export_range(0.0, 1.5, 0.05) var bounce_back := 0.8        ## How far the blade tip rebounds back along the line (m, at bounce strength 1).
@export_range(0.03, 0.3, 0.01) var recoil_time := 0.11       ## How long the rebound takes (s); the rest of the stun is the wobble.
@export_range(0.0, 0.6, 0.01) var stagger_back := 0.32       ## How far HINGE's body is knocked back by the clang (m, at bounce strength 1).
@export_range(0.0, 0.6, 0.01) var clang_shake := 0.28         ## Camera kick on a clang (back against the swing).
@export_range(0.0, 6.0, 0.1) var prop_shove := 2.2           ## Pushable props (drums, single tyres) are knocked this fast (m / s, at bounce strength 1).

@export_group("Body swing")
@export_range(0.0, 1.5, 0.05) var body_twist := 1.0     ## How much hips, waist and chest twist into the swing.
@export_range(0.1, 1.0, 0.05) var settle := 0.45         ## Spring damping: low = more overshoot and wobble, 1 = no overshoot.
@export_range(4.0, 40.0, 0.5) var body_speed := 18.0     ## How fast the body settles back after the swing (spring stiffness, 1 / s).
@export_range(0.0, 2.0, 0.05) var cloth_lag := 1.0       ## Follow-through of the hood tip, back flap and sash.

## The slider rows for the SLASH debug panel: [key, label, min, max, step, format, hint, basic].
## Basic = true: shown in the short BASIC list; the rest appear under ADVANCED.
const SLIDERS := [
	["swing_speed", "SWING SPEED", 4.0, 60.0, 0.5, "%.1f m/s", "how fast the blade runs along the line you draw", true],
	["ring_radius", "SWING RANGE", 1.0, 5.0, 0.05, "%.2f m", "size of the dotted ring: how far he can cut without walking", true],
	["recovery_full", "RECOVERY", 0.0, 1.0, 0.01, "%.2f s", "the short wait after a full swing before the next one", true],
	["stun_time", "STUN TIME", 0.0, 1.0, 0.01, "%.2f s", "how long he is dazed after the blade bounces off junk", true],
	["hit_impact", "HIT IMPACT", 0.0, 2.5, 0.05, "x%.2f", "how hard a cut lands: freeze, camera kick and flash together", true],
	["goo_amount", "GOO", 0.0, 3.0, 0.05, "x%.2f", "how much green goo splashes out of a cut robot", true],
	["stroke_turns", "LINE LENGTH", 0.25, 1.0, 0.05, "%.2f turn", "how long one line can be (0.75 = three quarters of the ring)", false],
	["swing_ease", "SMOOTH SWING", 0.0, 1.0, 0.05, "%.2f", "0 = the blade moves at one speed, 1 = it speeds up and slows down", false],
	["step_back", "STEP BACK", 0.0, 1.2, 0.05, "%.2f m", "how far he steps back when you cut close to him", false],
	["lunge", "LUNGE", 0.0, 1.6, 0.05, "%.2f m", "how far he steps forward when you cut far from him", false],
	["crouch", "CROUCH", 0.0, 0.4, 0.01, "%.2f m", "how low he bends for close cuts and deep lunges", false],
	["hop_threshold", "HOP ON BIG SWINGS", 90.0, 300.0, 5.0, "%d deg", "a swing turning more than this makes him hop (300 = never)", false],
	["ik_stiffness", "BLADE ON LINE", 0.0, 1.0, 0.05, "%.2f", "1 = the blade tip stays exactly on your line, lower = looser", false],
	["follow_lag", "BODY DELAY", 0.0, 0.3, 0.01, "%.2f s", "how far his hips and feet lag behind the blade", false],
	["blade_lean", "BLADE LEAN", -0.6, 1.0, 0.05, "%.2f", "0 = blade points straight out, 1 = it leans along the line", false],
	["max_stride", "LUNGE STRIDE", 0.4, 1.8, 0.05, "%.2f m", "longest lunge step (back foot stays planted); farther points make him walk", false],
	["lunge_depth", "LUNGE DEPTH", 0.1, 0.6, 0.01, "%.2f m", "how low his hips may drop in a long lunge", false],
	["blade_arc", "BLADE ARC", 0.0, 1.0, 0.05, "%.2f m", "the blade starts high, dips through the cut and rises at the end (0 = flat)", false],
	["windup", "WIND-UP", 0.0, 2.0, 0.05, "x%.2f", "how far he raises and pulls back the blade before the cut", false],
	["follow_through", "FOLLOW-THROUGH", 0.0, 2.0, 0.05, "x%.2f", "how far the blade carries on after the end of your line", false],
	["blade_snap", "BLADE SNAP", 0.0, 1.0, 0.05, "%.2f", "the blade trails his hand early, then whips ahead at the end", false],
	["wrist_roll", "WRIST ROLL", 0.0, 150.0, 5.0, "%d deg", "how far his wrist rolls the blade over at the end of a cut", false],
	["two_hand", "TWO-HAND GRIP", 0.0, 1.0, 0.05, "%.2f", "his free hand grabs the handle on wide cuts (0 = never)", false],
	["screen_lock", "TIP ON YOUR LINE", 0.0, 1.0, 0.05, "%.2f", "1 = the raised tip sits exactly on your line as you see it", false],
	["tip_height", "BLADE HEIGHT", 0.3, 1.4, 0.02, "%.2f m", "how high the blade tip swings for normal cuts (close cuts go lower)", false],
	["clang_height", "JUNK HEIGHT", 0.0, 1.6, 0.05, "%.2f m", "junk lower than this does not stop the blade (a lying tyre is 0.26 m)", false],
	["ring_alpha", "RING SEE-THROUGH", 0.05, 1.0, 0.01, "%.2f", "how visible the dotted ring is", false],
	["impact_ref_speed", "NORMAL HIT SPEED", 3.0, 40.0, 0.5, "%.1f m/s", "blade speed that gives a normal hit; faster cuts hit harder", false],
	["dash_speed", "DASH SPEED", 4.0, 60.0, 0.5, "%.1f m/s", "ONE FINGER: how fast he dashes along the line", false],
	["draw_slowmo", "DRAW SLOW-MO", 0.05, 1.0, 0.01, "x%.2f", "ONE FINGER: game speed while your finger is down", false],
	["hitstop_ms", "HIT-STOP", 0.0, 120.0, 1.0, "%d ms", "the short freeze on each cut", false],
	["shake", "SHAKE", 0.0, 0.6, 0.01, "%.2f", "how hard the camera kicks on a cut", false],
	["kill_slowmo", "KILL SLOW-MO", 0.05, 1.0, 0.01, "x%.2f", "game speed for a moment after a robot is destroyed", false],
	["kill_slowmo_time", "KILL SLOW TIME", 0.0, 0.6, 0.01, "%.2f s", "how long that kill slow-mo lasts", false],
	["part_fling", "PART FLING", 0.0, 12.0, 0.1, "%.1f", "how hard cut-off parts fly away", false],
	["body_twist", "BODY TWIST", 0.0, 1.5, 0.05, "%.2f", "how much his hips, waist and chest turn into the swing", false],
	["settle", "SETTLE", 0.1, 1.0, 0.05, "%.2f", "low = his body overshoots and wobbles, 1 = no wobble", false],
	["cloth_lag", "CLOTH LAG", 0.0, 2.0, 0.05, "%.2f", "how much the hood tip, back flap and sash trail behind", false],
	["bounce_strength", "BOUNCE STRENGTH", 0.0, 2.0, 0.05, "x%.2f", "how hard the blade bounces back off junk", false],
	["clang_hitstop_ms", "CLANG HIT-STOP", 0.0, 150.0, 1.0, "%d ms", "the freeze when the blade hits junk", false],
	["sparks", "SPARKS", 0.0, 3.0, 0.05, "x%.2f", "how many sparks fly when the blade hits junk", false],
]


## Ink per stroke in metres (0.75 x the ring's circumference by default). Refilled after each swing.
func max_stroke() -> float:
	return stroke_turns * TAU * ring_radius


## The most one swing may turn around Hinge (rad): the same share of a full turn as the ink.
func max_rotation() -> float:
	return stroke_turns * TAU


## Recovery for a stroke of `length` metres.
func recovery_for(length: float) -> float:
	var k := clampf(length / maxf(0.01, max_stroke()), 0.0, 1.0)
	return lerpf(recovery_min, recovery_full, k)


func copy_text() -> String:
	var parts := ["slash mode=%s style=%s quality=%s" % ["A" if mode == 0 else "B", "DRAW" if draw_style == 0 else "LIVE", Quality.label()]]
	for row in SLIDERS:
		var key: String = row[0]
		var v: float = get(key)
		var fmt: String = row[5]
		parts.append("%s=%s" % [key, ("%d" % roundi(v)) if fmt.contains("%d") else ("%.2f" % v)])
	return " ".join(parts)
