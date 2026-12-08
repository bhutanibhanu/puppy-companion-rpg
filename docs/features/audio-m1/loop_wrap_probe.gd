extends SceneTree
## Scratch probe (audio-m1 T10): start each music loop 1.0 s before its end and watch the playback position for 2.5 s.
## A looping stream keeps `playing` true and the position wraps to near 0. Prints one line per track.

const TRACKS: Array[String] = ["res://assets/audio/music/home_loop.ogg", "res://assets/audio/music/outside_loop.ogg"]


func _initialize() -> void:
	await process_frame
	for path: String in TRACKS:
		var stream: AudioStream = load(path)
		var p := AudioStreamPlayer.new()
		p.bus = &"Music"
		root.add_child(p)
		p.stream = stream
		var length: float = stream.get_length()
		p.play(length - 1.0)
		var t0: int = Time.get_ticks_msec()
		var max_pos: float = 0.0
		var wrapped_at: float = -1.0
		var last: float = -1.0
		var still_playing: bool = true
		while Time.get_ticks_msec() - t0 < 2500:
			await process_frame
			var pos: float = p.get_playback_position()
			if pos < last - 0.5 and wrapped_at < 0.0:
				wrapped_at = (Time.get_ticks_msec() - t0) / 1000.0
			last = pos
			max_pos = maxf(max_pos, pos)
			still_playing = still_playing and p.playing
		print("LOOPWRAP %s length=%.2f max_pos=%.2f wrapped_after_s=%.2f last_pos=%.2f playing=%s" % [path.get_file(), length, max_pos, wrapped_at, last, still_playing])
		p.stop()
		p.stream = null
		root.remove_child(p)
		p.free()
	OS.delay_msec(150)
	quit(0)
