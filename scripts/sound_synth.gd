extends RefCounted

# Layered sound design, built from noise, thumps and short resonant rings
# rather than pitch sweeps. Original synthesis, not recordings of real
# weapons. Every cue is deterministic (seeded by its name) and is built once.

const RATE := 32000
const Baked = preload("res://scripts/baked.gd")

static var cache: Dictionary = {}

static func stream(key: String) -> AudioStreamWAV:
	if not cache.has(key):
		var ready_made := Baked.sound(key)
		cache[key] = ready_made if ready_made != null else to_stream(build(key))
	return cache[key]

static func keys() -> Array:
	return ["fire_kyonshang_2000", "fire_harlan_22", "fire_rossetti_38", "fire_service_pistol", "fire_suppressed_pistol", "fire_compact_smg", "fire_field_mg", "fire_marksman_rifle", "fire_rocket_launcher",
		"guard_fire", "whiz", "hit", "headshot", "plate", "impact", "damage", "ringing", "reload", "reload_done", "load_rounds", "holster", "latch", "dry", "takedown", "objective",
		"failure", "distraction", "glass", "squelch", "warning", "heal", "splinter", "step0", "step1", "step2", "siren", "police_siren", "explosion", "firework", "firework_rise", "bells", "tarantella", "growl", "bark"]

static func build(key: String) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)
	match key:
		"tarantella":
			return tarantella(rng)
		"bells":
			# Four slow strokes of a church bell: a low hum under uneven partials.
			var b := blank(6.0)
			for stroke in 4:
				var first := int(stroke * 1.25 * RATE)
				for part in [[196.0, 0.30, 2.2], [392.0, 0.42, 1.4], [470.0, 0.28, 1.0], [588.0, 0.20, 0.8], [784.0, 0.22, 0.6], [1046.0, 0.10, 0.35]]:
					for i in mini(int(2.6 * RATE), b.size() - first):
						var t := float(i) / RATE
						b[first + i] += sin(TAU * float(part[0]) * t) * float(part[1]) * exp(-t / float(part[2])) * minf(1.0, t * 500.0)
				noise(b, rng, stroke * 1.25, 0.03, 0.5, 0.008, 5000.0, 700.0)
			return finish(b, 0.6)
		"firework":
			# A dull bang high up, then the crackle falling from it.
			var b := blank(1.4)
			thump(b, 0.0, 0.5, 0.9, 0.14, 130.0, 40.0)
			noise(b, rng, 0.0, 0.5, 0.6, 0.12, 1600.0, 90.0)
			for i in 26:
				var at := 0.18 + rng.randf() * 0.9
				noise(b, rng, at, 0.02, 0.35 * (1.3 - at), 0.005, 9000.0, 2600.0)
			echo(b, 0.11, 0.3)
			return finish(b, 0.8)
		"firework_rise":
			# Three rockets whistling up, one after another.
			var b := blank(2.4)
			for i in 3:
				var first := int((0.45 * i) * RATE)
				var turn := 0.0
				for k in int(1.2 * RATE):
					var t := float(k) / RATE
					turn += TAU * lerpf(700.0 + 90.0 * i, 2100.0 + 90.0 * i, t / 1.2) / RATE
					b[first + k] += sin(turn) * 0.22 * sin(PI * t / 1.2)
				noise(b, rng, 0.45 * i, 1.2, 0.08, 0.8, 6000.0, 2000.0)
			return finish(b, 0.45)
		"explosion":
			# A hard crack, a long low body and debris coming down after.
			var b := blank(1.5)
			noise(b, rng, 0.0, 0.08, 1.0, 0.02, 7000.0, 500.0)
			noise(b, rng, 0.01, 1.2, 0.9, 0.30, 700.0, 30.0)
			thump(b, 0.0, 0.7, 1.0, 0.22, 110.0, 28.0)
			noise(b, rng, 0.35, 0.9, 0.22, 0.30, 4200.0, 1400.0)
			return finish(b, 0.95)
		"fire_kyonshang_2000":
			# Cheap export pistol: a thin, rattly crack over a soft body.
			var b := blank(0.55)
			noise(b, rng, 0.0, 0.03, 0.9, 0.006, 9000.0, 1800.0)
			noise(b, rng, 0.0, 0.14, 0.8, 0.035, 1400.0, 120.0)
			thump(b, 0.0, 0.16, 0.7, 0.05, 190.0, 70.0)
			ring(b, rng, 0.004, 0.12, 2800.0, 0.02)
			noise(b, rng, 0.012, 0.45, 0.22, 0.17, 700.0, 80.0)
			echo(b, 0.028, 0.28)
			return finish(b, 0.9)
		"fire_harlan_22":
			# A small, sharp snap with hardly any body to it.
			var b := blank(0.4)
			noise(b, rng, 0.0, 0.02, 0.8, 0.004, 12000.0, 3500.0)
			noise(b, rng, 0.0, 0.08, 0.45, 0.022, 3200.0, 400.0)
			thump(b, 0.0, 0.08, 0.3, 0.03, 260.0, 130.0)
			echo(b, 0.024, 0.22)
			return finish(b, 0.65)
		"fire_rossetti_38":
			# A revolver's flat boom, with a long tail off the walls.
			var b := blank(0.75)
			noise(b, rng, 0.0, 0.04, 1.0, 0.007, 8000.0, 1500.0)
			noise(b, rng, 0.0, 0.2, 0.95, 0.06, 1100.0, 70.0)
			thump(b, 0.0, 0.26, 1.0, 0.08, 130.0, 45.0)
			noise(b, rng, 0.015, 0.6, 0.3, 0.22, 600.0, 60.0)
			echo(b, 0.034, 0.34)
			return finish(b, 0.95)
		"fire_service_pistol":
			var b := blank(0.55)
			noise(b, rng, 0.0, 0.03, 1.0, 0.005, 11000.0, 2500.0)
			noise(b, rng, 0.0, 0.12, 0.8, 0.04, 1800.0, 120.0)
			thump(b, 0.0, 0.16, 0.8, 0.05, 160.0, 60.0)
			noise(b, rng, 0.01, 0.45, 0.25, 0.16, 800.0, 80.0)
			echo(b, 0.026, 0.3)
			return finish(b, 0.9)
		"fire_suppressed_pistol":
			# A cough, then the slide working.
			var b := blank(0.3)
			noise(b, rng, 0.0, 0.08, 0.45, 0.028, 900.0, 100.0)
			thump(b, 0.0, 0.1, 0.35, 0.04, 120.0, 60.0)
			ring(b, rng, 0.022, 0.22, 2400.0, 0.012)
			noise(b, rng, 0.02, 0.012, 0.3, 0.004, 9000.0, 3000.0)
			noise(b, rng, 0.02, 0.2, 0.06, 0.09, 500.0, 80.0)
			return finish(b, 0.5)
		"fire_compact_smg":
			var b := blank(0.32)
			noise(b, rng, 0.0, 0.025, 0.8, 0.0045, 11000.0, 3000.0)
			noise(b, rng, 0.0, 0.1, 0.8, 0.03, 2200.0, 150.0)
			thump(b, 0.0, 0.1, 0.6, 0.035, 220.0, 90.0)
			noise(b, rng, 0.008, 0.25, 0.15, 0.11, 900.0, 100.0)
			echo(b, 0.018, 0.25)
			return finish(b, 0.8)
		"fire_field_mg":
			# Heavier and lower than the machine pistol, short enough to stack.
			var b := blank(0.34)
			noise(b, rng, 0.0, 0.03, 0.9, 0.006, 8000.0, 1500.0)
			noise(b, rng, 0.0, 0.14, 0.9, 0.045, 1500.0, 80.0)
			thump(b, 0.0, 0.16, 0.9, 0.055, 140.0, 45.0)
			noise(b, rng, 0.01, 0.3, 0.2, 0.14, 600.0, 60.0)
			echo(b, 0.02, 0.3)
			return finish(b, 0.9)
		"fire_marksman_rifle":
			# One enormous crack and the street giving it back.
			var b := blank(1.1)
			noise(b, rng, 0.0, 0.04, 1.0, 0.007, 12000.0, 2000.0)
			noise(b, rng, 0.0, 0.22, 0.9, 0.06, 1600.0, 90.0)
			thump(b, 0.0, 0.3, 0.9, 0.09, 150.0, 40.0)
			noise(b, rng, 0.02, 0.95, 0.35, 0.40, 900.0, 80.0)
			echo(b, 0.09, 0.45)
			return finish(b, 0.95)
		"fire_rocket_launcher":
			# A thud off the shoulder and the motor tearing away.
			var b := blank(0.9)
			thump(b, 0.0, 0.3, 1.0, 0.09, 100.0, 35.0)
			noise(b, rng, 0.0, 0.8, 0.8, 0.28, 2600.0, 250.0)
			noise(b, rng, 0.05, 0.6, 0.3, 0.30, 7000.0, 2000.0)
			return finish(b, 0.9)
		"guard_fire":
			# Heard from further off: duller, with a longer room tail.
			var b := blank(0.7)
			noise(b, rng, 0.0, 0.04, 0.55, 0.007, 5000.0, 1200.0)
			noise(b, rng, 0.0, 0.15, 0.8, 0.05, 1000.0, 100.0)
			thump(b, 0.0, 0.18, 0.6, 0.06, 130.0, 55.0)
			noise(b, rng, 0.01, 0.6, 0.3, 0.3, 450.0, 60.0)
			echo(b, 0.035, 0.35)
			return finish(b, 0.65)
		"headshot":
			# A hard wet knock, and the body of it dropping away.
			var b := blank(0.4)
			noise(b, rng, 0.0, 0.02, 0.9, 0.004, 8000.0, 900.0)
			thump(b, 0.0, 0.22, 1.0, 0.05, 240.0, 45.0)
			noise(b, rng, 0.01, 0.16, 0.45, 0.05, 1100.0, 120.0)
			return finish(b, 0.85)
		"plate":
			# A round stopped by steel.
			var b := blank(0.35)
			noise(b, rng, 0.0, 0.015, 0.8, 0.003, 10000.0, 2000.0)
			ring(b, rng, 0.0, 0.5, 1850.0, 0.05)
			ring(b, rng, 0.0, 0.3, 3100.0, 0.03)
			thump(b, 0.0, 0.08, 0.4, 0.02, 200.0, 90.0)
			return finish(b, 0.7)
		"impact":
			# Masonry chipped: a dry tick and grit.
			var b := blank(0.3)
			noise(b, rng, 0.0, 0.012, 0.8, 0.003, 9000.0, 1500.0)
			thump(b, 0.0, 0.06, 0.35, 0.015, 320.0, 140.0)
			noise(b, rng, 0.02, 0.2, 0.18, 0.07, 3500.0, 600.0)
			return finish(b, 0.55)
		"whiz":
			var b := blank(0.2)
			var lp := 0.0
			var hp := 0.0
			var n := int(0.16 * RATE)
			for i in range(n):
				var t := float(i) / float(n)
				var cutoff := lerpf(5200.0, 1600.0, t)
				var x := rng.randf() * 2.0 - 1.0
				lp += (1.0 - exp(-TAU * cutoff / RATE)) * (x - lp)
				hp += (1.0 - exp(-TAU * 1400.0 / RATE)) * (lp - hp)
				b[i] += (lp - hp) * sin(PI * t) * 0.9
			return finish(b, 0.35)
		"hit":
			var b := blank(0.14)
			noise(b, rng, 0.0, 0.025, 0.5, 0.005, 9000.0, 2500.0)
			thump(b, 0.0, 0.12, 0.6, 0.04, 120.0, 60.0)
			noise(b, rng, 0.0, 0.08, 0.35, 0.03, 500.0, 90.0)
			return finish(b, 0.45)
		"damage":
			var b := blank(0.3)
			thump(b, 0.0, 0.26, 0.8, 0.09, 85.0, 45.0)
			noise(b, rng, 0.0, 0.2, 0.5, 0.07, 420.0, 70.0)
			noise(b, rng, 0.03, 0.16, 0.15, 0.09, 2400.0, 700.0)
			return finish(b, 0.6)
		"ringing":
			# Ears after a round goes past too close: two close tones beating,
			# over the dull thud of the blow.
			var b := blank(3.2)
			thump(b, 0.0, 0.22, 0.7, 0.07, 95.0, 40.0)
			for i in b.size():
				var t := float(i) / RATE
				b[i] += (sin(TAU * 3900.0 * t) + sin(TAU * 3911.0 * t)) * 0.12 * minf(1.0, t * 60.0) * exp(-t / 1.1) * minf(1.0, (3.2 - t) * 4.0)
			return finish(b, 0.4)
		"reload":
			# Catch, the empty sliding out, a hand at the pouch, the fresh one
			# rammed home. Short of the quickest reload, so the slide comes after.
			var b := blank(0.9)
			metal(b, rng, 0.0, 0.45, 2100.0)
			scrape(b, rng, 0.035, 0.11, 0.22, 3800.0, 700.0)
			metal(b, rng, 0.14, 0.18, 1300.0)
			scrape(b, rng, 0.32, 0.16, 0.07, 1600.0, 300.0)
			scrape(b, rng, 0.62, 0.09, 0.20, 3200.0, 800.0)
			thump(b, 0.72, 0.09, 0.75, 0.020, 210.0, 90.0)
			metal(b, rng, 0.72, 0.75, 1150.0)
			metal(b, rng, 0.757, 0.30, 2500.0)
			return finish(b, 0.55)
		"reload_done":
			# The slide drawn back, then let fly.
			var b := blank(0.34)
			scrape(b, rng, 0.0, 0.085, 0.26, 4600.0, 1100.0)
			metal(b, rng, 0.08, 0.5, 1500.0)
			thump(b, 0.17, 0.08, 0.55, 0.018, 240.0, 110.0)
			metal(b, rng, 0.17, 0.85, 1900.0)
			metal(b, rng, 0.188, 0.35, 3100.0)
			return finish(b, 0.55)
		"load_rounds":
			# Cartridges thumbed in one over another.
			var b := blank(0.3)
			for at in [0.0, 0.1, 0.19]:
				scrape(b, rng, at, 0.035, 0.12, 3000.0, 900.0)
				metal(b, rng, at + 0.035, 0.35, 2700.0 - at * 1500.0)
			return finish(b, 0.35)
		"holster":
			# Cloth and leather, and the strap's stud.
			var b := blank(0.3)
			scrape(b, rng, 0.0, 0.17, 0.30, 2200.0, 350.0)
			thump(b, 0.16, 0.07, 0.25, 0.020, 140.0, 80.0)
			metal(b, rng, 0.2, 0.16, 1800.0)
			return finish(b, 0.3)
		"latch":
			# A lock giving: the pick's tick, then the bolt.
			var b := blank(0.3)
			metal(b, rng, 0.0, 0.25, 3200.0)
			metal(b, rng, 0.09, 0.3, 2600.0)
			thump(b, 0.18, 0.09, 0.5, 0.025, 170.0, 80.0)
			metal(b, rng, 0.18, 0.55, 900.0)
			return finish(b, 0.4)
		"dry":
			var b := blank(0.08)
			click(b, rng, 0.0, 0.6, 1400.0)
			return finish(b, 0.4)
		"takedown":
			var b := blank(0.3)
			thump(b, 0.0, 0.2, 0.7, 0.07, 100.0, 50.0)
			noise(b, rng, 0.0, 0.14, 0.5, 0.06, 350.0, 60.0)
			noise(b, rng, 0.02, 0.2, 0.12, 0.12, 3500.0, 1200.0)
			return finish(b, 0.55)
		"objective":
			var b := blank(0.55)
			chime(b, 0.0, 660.0, 0.25, 0.12)
			chime(b, 0.1, 990.0, 0.25, 0.18)
			return finish(b, 0.3)
		"failure":
			var b := blank(0.75)
			chime(b, 0.0, 220.0, 0.3, 0.2)
			chime(b, 0.22, 165.0, 0.3, 0.26)
			return finish(b, 0.3)
		"splinter":
			# Boxes giving way: a dull crack and pieces coming down.
			var b := blank(0.6)
			noise(b, rng, 0.0, 0.08, 0.9, 0.025, 3200.0, 250.0)
			thump(b, 0.0, 0.14, 0.7, 0.05, 190.0, 70.0)
			for at in [0.07, 0.11, 0.17, 0.26, 0.33, 0.42]:
				noise(b, rng, at, 0.035, rng.randf_range(0.2, 0.4), 0.012, 2400.0, 400.0)
			return finish(b, 0.6)
		"glass":
			# A bulb bursting: a sharp pop, then splinters landing.
			var b := blank(0.5)
			noise(b, rng, 0.0, 0.03, 0.8, 0.006, 12000.0, 3000.0)
			thump(b, 0.0, 0.05, 0.3, 0.02, 320.0, 160.0)
			for at in [0.02, 0.05, 0.09, 0.15, 0.2, 0.24, 0.31]:
				ring(b, rng, at, 0.16, rng.randf_range(4200.0, 7800.0), 0.02)
			return finish(b, 0.5)
		"growl":
			# A low rattle in the throat.
			var b := blank(1.1)
			var turn := 0.0
			for i in b.size():
				var t := float(i) / RATE
				turn += TAU * (78.0 + 9.0 * sin(TAU * 3.0 * t)) / RATE
				var rattle := 0.55 + 0.45 * sin(TAU * 27.0 * t)
				b[i] += (sin(turn) + 0.6 * sin(turn * 2.0) + 0.35 * sin(turn * 3.0) + rng.randf_range(-0.35, 0.35)) * rattle * sin(PI * t / 1.1) * 0.3
			return finish(b, 0.55)
		"bark":
			# Two sharp barks.
			var b := blank(0.55)
			for at in [0.0, 0.24]:
				thump(b, at, 0.13, 0.9, 0.055, 620.0, 300.0)
				thump(b, at + 0.004, 0.13, 0.7, 0.06, 340.0, 190.0)
				noise(b, rng, at, 0.11, 0.75, 0.035, 2600.0, 450.0)
			echo(b, 0.05, 0.25)
			return finish(b, 0.85)
		"distraction":
			# A can skittering across the floor.
			var b := blank(0.45)
			thump(b, 0.0, 0.06, 0.3, 0.03, 200.0, 100.0)
			for at in [0.0, 0.06, 0.13, 0.17, 0.26]:
				ring(b, rng, at, 0.25, rng.randf_range(3200.0, 5200.0), 0.03)
			return finish(b, 0.4)
		"squelch":
			var b := blank(0.08)
			noise(b, rng, 0.0, 0.06, 0.3, 0.03, 3000.0, 1200.0)
			return finish(b, 0.2)
		"warning":
			var b := blank(0.14)
			chime(b, 0.0, 1100.0, 0.2, 0.02)
			chime(b, 0.07, 1100.0, 0.2, 0.02)
			return finish(b, 0.2)
		"heal":
			var b := blank(0.55)
			chime(b, 0.0, 523.0, 0.2, 0.15)
			chime(b, 0.07, 659.0, 0.2, 0.15)
			chime(b, 0.14, 784.0, 0.2, 0.2)
			return finish(b, 0.3)
		"step0", "step1", "step2":
			# A rubber sole: a dull heel, then the foot rolling on to the toe. No
			# bright tick on the front, which is what a hard heel sounds like.
			var variant := int(key.substr(4))
			var b := blank(0.17)
			var tone := 92.0 - 7.0 * float(variant)
			thump(b, 0.0, 0.10, 0.45, 0.022, tone, tone * 0.6)
			noise(b, rng, 0.0, 0.06, 0.55, 0.016, 420.0 + 70.0 * float(variant), 60.0)
			noise(b, rng, 0.040 + 0.006 * float(variant), 0.11, 0.22, 0.034, 1100.0 + 150.0 * float(variant), 220.0)
			# Muffled twice over: what is left of the top end is grit, not a tap.
			for pass_ in 2:
				var held := 0.0
				for i in b.size():
					held += (1.0 - exp(-TAU * 1300.0 / RATE)) * (b[i] - held)
					b[i] = held
			return finish(b, 0.18)
	if key == "siren":
		return siren()
	if key == "police_siren":
		return wail()
	return blank(0.01)

# A two-tone klaxon, one second long and seamless when looped: both notes end
# on a whole number of cycles.
static func siren() -> PackedFloat32Array:
	var b := blank(1.0)
	var half := b.size() / 2
	for i in b.size():
		var hz := 770.0 if i < half else 610.0
		var turn := TAU * hz * float(i % half) / float(RATE)
		b[i] = 0.36 * (sin(turn) + 0.28 * sin(turn * 3.0) + 0.10 * sin(turn * 5.0))
	return b

# The police wail: one slow rise and fall, closed on a whole cycle so it loops.
static func wail() -> PackedFloat32Array:
	var b := blank(2.4)
	var cycles := 0.0
	for i in b.size():
		cycles += (650.0 + 700.0 * (0.5 - 0.5 * cos(TAU * float(i) / float(b.size())))) / float(RATE)
	var trim := roundf(cycles) / cycles
	var turn := 0.0
	for i in b.size():
		turn += TAU * trim * (650.0 + 700.0 * (0.5 - 0.5 * cos(TAU * float(i) / float(b.size())))) / float(RATE)
		b[i] = 0.34 * (sin(turn) + 0.22 * sin(turn * 2.0) + 0.12 * sin(turn * 3.0))
	return b

# Eight bars in six-eight, seamless when looped: a reedy tune, an oom-pah bass
# and a tambourine. Original, for the feast.
static func tarantella(rng: RandomNumberGenerator) -> PackedFloat32Array:
	const EIGHTH := 0.135
	var tune := [69, 72, 76, 76, 74, 72, 71, 74, 77, 77, 76, 74, 72, 76, 81, 80, 81, 83, 84, 81, 76, 81, 0, 0,
		76, 77, 76, 74, 72, 71, 74, 76, 74, 72, 71, 69, 68, 71, 76, 74, 72, 71, 69, 72, 69, 69, 0, 0]
	var roots := [45, 50, 45, 45, 45, 50, 52, 45]
	var b := blank(EIGHTH * 48)
	for i in tune.size():
		if tune[i] > 0:
			reed(b, i * EIGHTH, EIGHTH * 0.92, note(tune[i]), 0.22)
		var root: int = roots[i / 6]
		if i % 3 == 0:
			reed(b, i * EIGHTH, EIGHTH * 1.3, note(root + (0 if i % 6 == 0 else 7)), 0.20)
		else:
			reed(b, i * EIGHTH, EIGHTH * 0.6, note(root + 12), 0.06)
			reed(b, i * EIGHTH, EIGHTH * 0.6, note(root + 19), 0.06)
		noise(b, rng, i * EIGHTH, 0.05, 0.20 if i % 3 == 0 else 0.09, 0.014, 11000.0, 5000.0)
	return finish(b, 0.55)

static func note(midi: int) -> float:
	return 440.0 * pow(2.0, float(midi - 69) / 12.0)

# Two reeds a little out of tune with each other, like an accordion.
static func reed(b: PackedFloat32Array, start: float, length: float, hz: float, amp: float) -> void:
	var first := int(start * RATE)
	var n := mini(int(length * RATE), b.size() - first)
	for i in range(n):
		var t := float(i) / RATE
		var env := minf(1.0, t * 80.0) * minf(1.0, (length - t) * 40.0)
		var one := TAU * hz * t
		var two := one * 1.006
		b[first + i] += (sin(one) + 0.45 * sin(one * 2.0) + 0.3 * sin(one * 3.0) + sin(two) + 0.3 * sin(two * 3.0)) * amp * 0.4 * env

static func blank(seconds: float) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(int(seconds * RATE))
	return b

# Filtered noise with an exponential decay.
static func noise(b: PackedFloat32Array, rng: RandomNumberGenerator, start: float, length: float, amp: float, decay: float, low_hz: float, high_hz: float) -> void:
	var first := int(start * RATE)
	var n := mini(int(length * RATE), b.size() - first)
	var lp := 0.0
	var hp := 0.0
	var a_lp := 1.0 - exp(-TAU * low_hz / RATE)
	var a_hp := 1.0 - exp(-TAU * high_hz / RATE)
	for i in range(n):
		var t := float(i) / RATE
		var x := rng.randf() * 2.0 - 1.0
		lp += a_lp * (x - lp)
		hp += a_hp * (lp - hp)
		b[first + i] += (lp - hp) * amp * exp(-t / decay) * minf(1.0, t * 3000.0) * minf(1.0, (length - t) / (length * 0.25))

# A low body that falls in pitch.
static func thump(b: PackedFloat32Array, start: float, length: float, amp: float, decay: float, from_hz: float, to_hz: float) -> void:
	var first := int(start * RATE)
	var n := mini(int(length * RATE), b.size() - first)
	var phase := 0.0
	for i in range(n):
		var t := float(i) / RATE
		var hz := lerpf(from_hz, to_hz, minf(1.0, t / decay))
		phase += TAU * hz / RATE
		b[first + i] += sin(phase) * amp * exp(-t / decay) * minf(1.0, t * 2000.0) * minf(1.0, (length - t) / (length * 0.25))

# A struck metal part: a ringing partial with a tick of noise on the front.
static func ring(b: PackedFloat32Array, rng: RandomNumberGenerator, start: float, amp: float, hz: float, decay: float) -> void:
	var first := int(start * RATE)
	var n := mini(int(decay * 6.0 * RATE), b.size() - first)
	for i in range(maxi(n, 0)):
		var t := float(i) / RATE
		var env := exp(-t / decay)
		b[first + i] += (sin(TAU * hz * t) * 0.7 + sin(TAU * hz * 2.76 * t) * 0.3) * amp * env
		if i < 40:
			b[first + i] += (rng.randf() * 2.0 - 1.0) * amp * 0.5 * (1.0 - float(i) / 40.0)

# A mechanical click: a tick and a short ring.
static func click(b: PackedFloat32Array, rng: RandomNumberGenerator, start: float, amp: float, hz: float) -> void:
	noise(b, rng, start, 0.012, amp, 0.004, 10000.0, 2000.0)
	ring(b, rng, start, amp * 0.5, hz, 0.012)

# Steel on steel: a tight crack and several clashing partials that die at once,
# so it reads as a knock and not as a note.
static func metal(b: PackedFloat32Array, rng: RandomNumberGenerator, start: float, amp: float, hz: float) -> void:
	noise(b, rng, start, 0.022, amp, 0.0035, 9000.0, 1200.0)
	noise(b, rng, start, 0.045, amp * 0.5, 0.012, hz * 1.6, hz * 0.6)
	var first := int(start * RATE)
	var n := mini(int(0.035 * RATE), b.size() - first)
	for part in [[1.0, 0.0060], [1.47, 0.0045], [2.09, 0.0035], [2.93, 0.0025]]:
		var pitch: float = hz * float(part[0]) * rng.randf_range(0.96, 1.04)
		for i in range(maxi(n, 0)):
			var t := float(i) / RATE
			b[first + i] += sin(TAU * pitch * t) * amp * 0.22 * exp(-t / float(part[1]))

# Something dragged over something: filtered noise that swells and dies, broken
# up into grain.
static func scrape(b: PackedFloat32Array, rng: RandomNumberGenerator, start: float, length: float, amp: float, low_hz: float, high_hz: float) -> void:
	var first := int(start * RATE)
	var n := mini(int(length * RATE), b.size() - first)
	var lp := 0.0
	var hp := 0.0
	var a_lp := 1.0 - exp(-TAU * low_hz / RATE)
	var a_hp := 1.0 - exp(-TAU * high_hz / RATE)
	var grain := 1.0
	for i in range(n):
		if i % 96 == 0:
			grain = rng.randf_range(0.35, 1.0)
		var x := rng.randf() * 2.0 - 1.0
		lp += a_lp * (x - lp)
		hp += a_hp * (lp - hp)
		b[first + i] += (lp - hp) * amp * grain * sin(PI * float(i) / float(n))

# A soft bell-like note.
static func chime(b: PackedFloat32Array, start: float, hz: float, amp: float, decay: float) -> void:
	var first := int(start * RATE)
	var n := mini(int(decay * 5.0 * RATE), b.size() - first)
	for i in range(maxi(n, 0)):
		var t := float(i) / RATE
		var env := exp(-t / decay) * minf(1.0, t * 400.0)
		b[first + i] += (sin(TAU * hz * t) + 0.3 * sin(TAU * hz * 2.0 * t)) * amp * env

# Feedback echo: the room answering.
static func echo(b: PackedFloat32Array, delay: float, gain: float) -> void:
	var d := int(delay * RATE)
	for i in range(d, b.size()):
		b[i] += b[i - d] * gain

# Soft-clip for punch, then scale to the cue's peak.
static func finish(b: PackedFloat32Array, peak: float) -> PackedFloat32Array:
	var top := 0.0001
	for i in range(b.size()):
		b[i] = tanh(b[i] * 1.4)
		top = maxf(top, absf(b[i]))
	var scale := peak / top
	for i in range(b.size()):
		b[i] *= scale
	# Never end on a click.
	var fade := mini(int(0.004 * RATE), b.size())
	for i in range(fade):
		b[b.size() - 1 - i] *= float(i) / float(fade)
	return b

static func to_stream(samples: PackedFloat32Array) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in range(samples.size()):
		data.encode_s16(i * 2, roundi(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.stereo = false
	s.data = data
	return s
