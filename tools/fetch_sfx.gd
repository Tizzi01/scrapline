extends SceneTree
# pulls sound candidates into res://audio/raw, skips what is already there

const RAW_DIR := "res://audio/raw"
const SFX_DIR := "res://audio/sfx"

const SOURCES := [
	# the player's steps
	{"name": "gen_step_a", "url": "https://ai-music-tracks.s3.us-east-1.amazonaws.com/sound-effects/sfx_prmi4m65evoricffnfpzlcef.wav"},
	{"name": "gen_step_b", "url": "https://ai-music-tracks.s3.us-east-1.amazonaws.com/sound-effects/sfx_h9h248ozc3sxpwy82r17jn17.wav"},
	{"name": "gen_step_c", "url": "https://ai-music-tracks.s3.us-east-1.amazonaws.com/sound-effects/sfx_mjgvqigdqo8x0634kg4jiogo.wav"},
	{"name": "gen_step_d", "url": "https://ai-music-tracks.s3.us-east-1.amazonaws.com/sound-effects/sfx_xnruglnq6cc3nu2m04m5etfn.wav"},
	# blade loop, pitched by tip speed
	{"name": "gen_blade_loop_1", "url": "https://ai-music-tracks.s3.us-east-1.amazonaws.com/sound-effects/sfx_rxo0nxd2mck59wz2r9e068sm.wav"},
	{"name": "gen_blade_loop_2", "url": "https://ai-music-tracks.s3.us-east-1.amazonaws.com/sound-effects/sfx_tft8ilibmk03yu9sh1w7hcm3.wav"},
	# tizzi's own file
	{"name": "extra_life", "ext": "mp3", "dir": SFX_DIR, "src": "D:/TOKYO TRIP!/ZERO.mp3"},
	{"name": "gen_swing_1", "url": "https://ai-music-tracks.s3.us-east-1.amazonaws.com/sound-effects/sfx_amd5julywc66374wf95idwzq.wav"},
	{"name": "gen_swing_2", "url": "https://ai-music-tracks.s3.us-east-1.amazonaws.com/sound-effects/sfx_taok9zxj0cnvchwuhxd6rvtg.wav"},
	{"name": "gen_swing_3", "url": "https://ai-music-tracks.s3.us-east-1.amazonaws.com/sound-effects/sfx_id5s2ge45pxel0e7vkd6jkxb.wav"},
	{"name": "gen_swing_4", "url": "https://ai-music-tracks.s3.us-east-1.amazonaws.com/sound-effects/sfx_p4ettdstp2x616knuahaf9v9.wav"},
	{"name": "gen_cut_1", "url": "https://ai-music-tracks.s3.us-east-1.amazonaws.com/sound-effects/sfx_rssdm85c64ls6j7rvq59grjg.wav"},
	{"name": "gen_cut_2", "url": "https://ai-music-tracks.s3.us-east-1.amazonaws.com/sound-effects/sfx_ap9pu44bnz4b1jgco3myycjh.wav"},
	{"name": "gen_cut_3", "url": "https://ai-music-tracks.s3.us-east-1.amazonaws.com/sound-effects/sfx_u1asqubyasgk0tkkkcquam1g.wav"},
	{"name": "gen_cut_4", "url": "https://ai-music-tracks.s3.us-east-1.amazonaws.com/sound-effects/sfx_mxr5g5143b2zdyeg40zxzrt9.wav"},
	{"name": "gen_kill_1", "url": "https://ai-music-tracks.s3.us-east-1.amazonaws.com/sound-effects/sfx_s13c7ud3eq7tgo30wpiz2q7l.wav"},
	{"name": "gen_kill_2", "url": "https://ai-music-tracks.s3.us-east-1.amazonaws.com/sound-effects/sfx_dcw923478estdtlq9dvel9ue.wav"},
	{"name": "gen_kill_3", "url": "https://ai-music-tracks.s3.us-east-1.amazonaws.com/sound-effects/sfx_d6l5osxsjbgjp6xqx73rw521.wav"},
	{"name": "gen_hurt_1", "url": "https://ai-music-tracks.s3.us-east-1.amazonaws.com/sound-effects/sfx_t2hp5v0de4e9xz60kngvm4h6.wav"},
	{"name": "gen_hurt_2", "url": "https://ai-music-tracks.s3.us-east-1.amazonaws.com/sound-effects/sfx_ehhljfutk15f5uaz0wbwbp90.wav"},
	{"name": "gen_hurt_3", "url": "https://ai-music-tracks.s3.us-east-1.amazonaws.com/sound-effects/sfx_l30qyh97h7ny1lc8zfm3fpdw.wav"},
	{"name": "gen_spawn_1", "url": "https://ai-music-tracks.s3.us-east-1.amazonaws.com/sound-effects/sfx_c9la3rcnpxrjndooa1t1rwd2.wav"},
	{"name": "gen_spawn_2", "url": "https://ai-music-tracks.s3.us-east-1.amazonaws.com/sound-effects/sfx_b3z45u6dmbzq3pmgyxf45rxu.wav"},
	{"name": "gen_clang_1", "url": "https://ai-music-tracks.s3.us-east-1.amazonaws.com/sound-effects/sfx_lctwtq90jxbdirinm4uyh6ll.wav"},
	{"name": "gen_clang_2", "url": "https://ai-music-tracks.s3.us-east-1.amazonaws.com/sound-effects/sfx_lmwvnxpepl5ela0p1yx9sqdp.wav"},
	{"name": "gen_stop_1", "url": "https://ai-music-tracks.s3.us-east-1.amazonaws.com/sound-effects/sfx_zsnw45pq301fzl49obg53gqo.wav"},
	{"name": "gen_stop_2", "url": "https://ai-music-tracks.s3.us-east-1.amazonaws.com/sound-effects/sfx_q365bb8ylz2lnstfg66a5yav.wav"},
	{"name": "gen_step_1", "url": "https://ai-music-tracks.s3.us-east-1.amazonaws.com/sound-effects/sfx_lco7sbx25hmazg8fnzv08wru.wav"},
	{"name": "gen_step_2", "url": "https://ai-music-tracks.s3.us-east-1.amazonaws.com/sound-effects/sfx_busr4btfitn10tpj1z62iq96.wav"},
	{"name": "gen_vortex_1", "url": "https://ai-music-tracks.s3.us-east-1.amazonaws.com/sound-effects/sfx_zf08sc865dxqbjivr43p00cg.wav"},
	{"name": "gen_vortex_2", "url": "https://ai-music-tracks.s3.us-east-1.amazonaws.com/sound-effects/sfx_fekg4pi0abq2a5jizo75ghf7.wav"},
	{"name": "gen_nuke_1", "url": "https://ai-music-tracks.s3.us-east-1.amazonaws.com/sound-effects/sfx_ocqrfos6qkttqtlkluzfyy4r.wav"},
	{"name": "gen_nuke_2", "url": "https://ai-music-tracks.s3.us-east-1.amazonaws.com/sound-effects/sfx_r3iwqopc7uwu59tjf1avyeqp.wav"},
	{"name": "gen_slam_1", "url": "https://ai-music-tracks.s3.us-east-1.amazonaws.com/sound-effects/sfx_d4vzwuv1txk99w96ucawsr4c.wav"},
	{"name": "gen_slam_2", "url": "https://ai-music-tracks.s3.us-east-1.amazonaws.com/sound-effects/sfx_v1lz3nxry3x585gfc11g9x64.wav"},
	{"name": "gen_bolt_1", "url": "https://ai-music-tracks.s3.us-east-1.amazonaws.com/sound-effects/sfx_eoxwy8ed568q1iidjlarsnvy.wav"},
	{"name": "gen_bolt_2", "url": "https://ai-music-tracks.s3.us-east-1.amazonaws.com/sound-effects/sfx_v8ldprpnxhvph6hk4dl4ggsy.wav"},
	{"name": "gen_rage_1", "url": "https://ai-music-tracks.s3.us-east-1.amazonaws.com/sound-effects/sfx_zyg6em9f1q7xiaqwx0uyg26k.wav"},
	{"name": "gen_rage_2", "url": "https://ai-music-tracks.s3.us-east-1.amazonaws.com/sound-effects/sfx_rwi9zhb7wpk9wt9jine59r0o.wav"},
	{"name": "gen_warp_1", "url": "https://ai-music-tracks.s3.us-east-1.amazonaws.com/sound-effects/sfx_j73mw8ihd3tujhoa1v6cerhz.wav"},
	{"name": "gen_warp_2", "url": "https://ai-music-tracks.s3.us-east-1.amazonaws.com/sound-effects/sfx_w6i0hesrbd00snbowupo1hf9.wav"},
	{"name": "gen_void_1", "url": "https://ai-music-tracks.s3.us-east-1.amazonaws.com/sound-effects/sfx_goyf5wxrpabdfwb9bwpn63e8.wav"},
	{"name": "gen_void_2", "url": "https://ai-music-tracks.s3.us-east-1.amazonaws.com/sound-effects/sfx_sgrpgbxvlo6hqdcqx9ofhjd2.wav"},
	{"name": "gen_shield_1", "url": "https://ai-music-tracks.s3.us-east-1.amazonaws.com/sound-effects/sfx_c9f2z78yyfki9sdh1m6f5pow.wav"},
	{"name": "gen_shield_2", "url": "https://ai-music-tracks.s3.us-east-1.amazonaws.com/sound-effects/sfx_jg6p1mhxnm0c8oycf8g67n2k.wav"},
	{"name": "gen_vent_blast", "url": "https://ai-music-tracks.s3.us-east-1.amazonaws.com/sound-effects/sfx_akr3s7b5ryi4yc6ny4wdrljs.wav"},
	{"name": "gen_vent_warn", "url": "https://ai-music-tracks.s3.us-east-1.amazonaws.com/sound-effects/sfx_cuoh6pr0l3adzsxnqtcwciii.wav"},
	{"name": "gen_molten", "url": "https://ai-music-tracks.s3.us-east-1.amazonaws.com/sound-effects/sfx_mszgsvpzy4tlrcq0am3ejfwf.wav"},
	{"name": "gen_hook", "url": "https://ai-music-tracks.s3.us-east-1.amazonaws.com/sound-effects/sfx_le5tlngl9rk0k1adapn09hpe.wav"},
	{"name": "gen_orb", "url": "https://ai-music-tracks.s3.us-east-1.amazonaws.com/sound-effects/sfx_lom5gclyvqh11a1im0qboohn.wav"},
	{"name": "gen_combo", "url": "https://ai-music-tracks.s3.us-east-1.amazonaws.com/sound-effects/sfx_e6zh9l6ynyfwj09qu760cx9g.wav"},
	{"name": "gen_overdrive", "url": "https://ai-music-tracks.s3.us-east-1.amazonaws.com/sound-effects/sfx_hmdco2j9fpxiiwc2bgspfl2x.wav"},
	{"name": "gen_callout", "url": "https://ai-music-tracks.s3.us-east-1.amazonaws.com/sound-effects/sfx_s7dwpio8cvb7depx342ifkwm.wav"},
	{"name": "gen_powerlevel", "url": "https://ai-music-tracks.s3.us-east-1.amazonaws.com/sound-effects/sfx_ae1qlsuxm30pqtgtg7ejojzl.wav"},
	{"name": "gen_tap", "url": "https://ai-music-tracks.s3.us-east-1.amazonaws.com/sound-effects/sfx_xavgdu5tcn2m8pb1bjrmdiks.wav"},
	# epidemic picks, links die in 10 min so fetched by hand: es_swing_1 0777d9b6, es_swing_2 fa77255b,
	# es_swing_pole b802c18b, es_kill_shutoff f2bd1c84, es_nuke_blast 3c6c1b29, es_slam_hit 13b7690c,
	# es_bolt_zap 54591cdf, es_shield_powerup bf7f287c
]

var _left := 0
var _started := false


# root isnt in the tree until the first frame
func _process(_delta: float) -> bool:
	if _started:
		return false
	_started = true
	_start()
	return false


func _start() -> void:
	for it in SOURCES:
		var dir: String = it.get("dir", RAW_DIR)
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
		var path := "%s/%s.%s" % [dir, it["name"], it.get("ext", "wav")]
		if FileAccess.file_exists(path):
			continue
		if it.has("src"):
			var bytes := FileAccess.get_file_as_bytes(String(it["src"]))
			if bytes.is_empty():
				push_error("could not read " + String(it["src"]))
				continue
			var out := FileAccess.open(path, FileAccess.WRITE)
			out.store_buffer(bytes)
			out.close()
			print("copied  ", path)
			continue
		if not it.has("url"):
			continue
		_left += 1
		var http := HTTPRequest.new()
		root.add_child(http)
		http.download_file = ProjectSettings.globalize_path(path)
		http.request_completed.connect(_done.bind(path, http))
		var err := http.request(String(it["url"]))
		if err != OK:
			push_error("request failed for %s: %d" % [path, err])
			_done(-1, 0, PackedStringArray(), PackedByteArray(), path, http)
	if _left == 0:
		print("nothing to fetch")
		quit(0)


func _done(result: int, code: int, _h: PackedStringArray, _b: PackedByteArray, path: String, http: HTTPRequest) -> void:
	if result == HTTPRequest.RESULT_SUCCESS and code == 200:
		print("fetched ", path)
	else:
		push_error("failed  %s (result %d, http %d)" % [path, result, code])
	http.queue_free()
	_left -= 1
	if _left <= 0:
		quit(0)
