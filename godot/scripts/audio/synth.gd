## Síntesis de sonido en código (sin archivos de audio). Portado del sintetizador del juego Oathless del
## usuario (scripts/presentation/sound_synth.gd), con unas pocas herramientas más para este juego (tonos
## aditivos, campanas FM, filtros con barrido, bucles sin costura y un eco sencillo).
extends RefCounted
## Builds sounds out of nothing: voices, steel, thuds, strings and crowds,
## sample by sample, into mono float buffers at rate. sfx.gd turns them into
## AudioStreamWAVs. Nothing here touches the scene or the audio server, so
## a tool can call it headless and write the results to files.
##
## A voice is a glottal pulse train (a Rosenberg pulse, differentiated for
## the lips, with jitter, shimmer and a pitch contour) plus breath noise,
## through a cascade of four formant resonators that glide between vowels.
## Rasp halves every other pulse and widens the jitter (a growl or a torn
## scream); drive soft-clips the result.
##
## Everything runs in tight loops over packed arrays with the filter
## coefficients recomputed every BLOCK samples: GDScript is slow, and this
## runs in a browser.

## Samples per second for sounds with highs to them (steel, swings), and for
## voices, which have little above 8 kHz and cost the most to build.
const FULL_RATE := 22050
const VOICE_RATE := 16000
## Samples between updates of pitch, loudness and filter coefficients.
const BLOCK := 32

## Formant frequencies F1..F4 (Hz) of an adult male voice, after Peterson
## and Barney. A formant scale above 1 shortens the vocal tract.
const VOWELS := {
	&"a": [730.0, 1090.0, 2440.0, 3400.0],    # "ah", father
	&"ae": [660.0, 1720.0, 2410.0, 3400.0],   # "aa", cat: the scream vowel
	&"e": [530.0, 1840.0, 2480.0, 3400.0],    # "eh"
	&"o": [570.0, 840.0, 2410.0, 3400.0],     # "oh/aw"
	&"u": [640.0, 1190.0, 2390.0, 3400.0],    # "uh"
	&"i": [270.0, 2290.0, 3010.0, 3600.0],    # "ee"
	&"oo": [300.0, 870.0, 2240.0, 3400.0],    # "oo"
}
## Formant bandwidths (Hz).
const BANDWIDTHS: Array[float] = [80.0, 100.0, 140.0, 200.0]

## How to_stream asks the engine to read a clip: as it is, 16-bit, unchanged.
const WAV_OPTIONS := {
	"force/8_bit": false, "force/mono": false, "force/max_rate": false, "edit/trim": false,
	"edit/normalize": false, "edit/loop_mode": 0, "compress/mode": 0,
}

## Points in the table of one glottal period.
const PULSE := 1024
## White noise is read from a shared table this long (a power of two)...
const NOISE_SIZE := 65536
const NOISE_MASK := NOISE_SIZE - 1

static var _noise := PackedFloat32Array()

var rng := RandomNumberGenerator.new()
## The rate the next clip is built at.
var rate := FULL_RATE:
	set(value):
		rate = value
		inv_rate = 1.0 / value
var inv_rate := 1.0 / FULL_RATE


## ...made once: calling the random generator per sample costs too much.
static func noise_table() -> PackedFloat32Array:
	if _noise.is_empty():
		var gen := RandomNumberGenerator.new()
		gen.seed = 12345
		_noise.resize(NOISE_SIZE)
		for k in NOISE_SIZE:
			_noise[k] = gen.randf() * 2.0 - 1.0
	return _noise


# --- Voices -------------------------------------------------------------------

## One utterance. `spec` keys (all but dur optional):
##   dur      seconds
##   f0       pitch contour: [[t, hz], ...] with t 0..1 through the sound
##   vowels   [[t, &"a"], ...]: the vowel at each point, glided between
##   amp      loudness contour [[t, 0..1], ...]
##   voicing  how much of the source is voiced, contour or number (0 = whisper)
##   breath   aspiration noise, contour or number
##   rasp     0..1, contour or number: subharmonic roughness
##   jitter   period-to-period pitch wobble (fraction)
##   shimmer  period-to-period loudness wobble (fraction)
##   vib      [rate_hz, depth fraction]
##   flutter  [rate_hz, depth 0..1]: a slow amplitude growl (animals)
##   fscale   formant scale (vocal tract length)
##   bw       bandwidth scale
##   oq       open quotient of the glottal pulse (0.3 pressed .. 0.7 breathy)
##   drive    soft clipping after normalising (0 = none)
##   formants how many resonators (2..4); fewer is cheaper
func voice(spec: Dictionary) -> PackedFloat32Array:
	var n := int(float(spec.get("dur", 0.5)) * rate)
	var out := PackedFloat32Array()
	out.resize(n)
	var f0_pts: Array = spec.get("f0", [[0.0, 120.0]])
	var vowel_pts: Array = spec.get("vowels", [[0.0, &"a"]])
	var amp_pts: Array = spec.get("amp", [[0.0, 0.0], [0.05, 1.0], [0.8, 0.8], [1.0, 0.0]])
	var voicing_v: Variant = spec.get("voicing", 1.0)
	var breath_v: Variant = spec.get("breath", 0.12)
	var rasp_v: Variant = spec.get("rasp", 0.0)
	var jitter: float = spec.get("jitter", 0.012)
	var shimmer: float = spec.get("shimmer", 0.06)
	var vib: Array = spec.get("vib", [5.5, 0.012])
	var flutter: Array = spec.get("flutter", [0.0, 0.0])
	var fscale: float = spec.get("fscale", 1.0)
	var bw_scale: float = spec.get("bw", 1.0)
	var oq: float = spec.get("oq", 0.55)
	var nform: int = clampi(int(spec.get("formants", 4)), 2, 4)
	var vib_rate: float = vib[0]
	var vib_depth: float = vib[1]
	var flut_rate: float = flutter[0]
	var flut_depth: float = flutter[1]
	var vib_phase := rng.randf() * TAU
	# One period of the pulse's slope (what the lips radiate), and how open
	# the glottis is, which lets breath noise through.
	var slope := PackedFloat32Array()
	slope.resize(PULSE + 1)
	var open := PackedFloat32Array()
	open.resize(PULSE + 1)
	var tp := oq * 0.72
	var tn := oq * 0.28
	for k in PULSE + 1:
		var p := float(k) / PULSE
		if p < tp:
			slope[k] = 0.5 * PI / tp * sin(PI * p / tp) / 7.0
			open[k] = 0.3 + 0.7 * (0.5 - 0.5 * cos(PI * p / tp))
		elif p < tp + tn:
			slope[k] = -0.5 * PI / tn * sin(0.5 * PI * (p - tp) / tn) / 7.0
			open[k] = 0.3 + 0.7 * cos(0.5 * PI * (p - tp) / tn)
		else:
			open[k] = 0.3
	var noise := noise_table()
	var nk := rng.randi() & NOISE_MASK

	var phase := rng.randf() * 0.5
	var per_mult := 1.0
	var per_amp := 1.0
	var odd := false
	# Resonator states.
	var p1 := 0.0; var q1 := 0.0; var p2 := 0.0; var q2 := 0.0
	var p3 := 0.0; var q3 := 0.0; var p4 := 0.0; var q4 := 0.0
	var a1 := 1.0; var b1 := 0.0; var c1 := 0.0
	var a2 := 1.0; var b2 := 0.0; var c2 := 0.0
	var a3 := 1.0; var b3 := 0.0; var c3 := 0.0
	var a4 := 1.0; var b4 := 0.0; var c4 := 0.0
	var nyq := 0.45 * rate
	# The resonators' bandwidths stay put; only their frequencies move, so
	# the decay terms are worked out once (see _resonator).
	var c1k := -exp(-TAU * (BANDWIDTHS[0] * bw_scale) * inv_rate)
	var c2k := -exp(-TAU * (BANDWIDTHS[1] * bw_scale) * inv_rate)
	var c3k := -exp(-TAU * (BANDWIDTHS[2] * bw_scale) * inv_rate)
	var c4k := -exp(-TAU * (BANDWIDTHS[3] * bw_scale) * inv_rate)
	var r1k := 2.0 * exp(-PI * (BANDWIDTHS[0] * bw_scale) * inv_rate)
	var r2k := 2.0 * exp(-PI * (BANDWIDTHS[1] * bw_scale) * inv_rate)
	var r3k := 2.0 * exp(-PI * (BANDWIDTHS[2] * bw_scale) * inv_rate)
	var r4k := 2.0 * exp(-PI * (BANDWIDTHS[3] * bw_scale) * inv_rate)
	var i := 0
	while i < n:
		var t := float(i) / n
		var sec := float(i) * inv_rate
		var f0: float = _curve(f0_pts, t) * (1.0 + vib_depth * sin(vib_phase + TAU * vib_rate * sec))
		var amp: float = _curve(amp_pts, t)
		if flut_depth > 0.0:
			amp *= 1.0 - flut_depth * (0.5 + 0.5 * sin(TAU * flut_rate * sec))
		var voiced: float = amp * _value(voicing_v, t)
		var breath: float = amp * _value(breath_v, t)
		var rasp: float = _value(rasp_v, t)
		var wob := jitter + rasp * 0.06
		var sub := 1.0 - rasp * 0.5
		# Formants for this block.
		var f := _vowel_at(vowel_pts, t)
		b1 = r1k * cos(TAU * minf(f[0] * fscale, nyq) * inv_rate); c1 = c1k; a1 = 1.0 - b1 - c1
		b2 = r2k * cos(TAU * minf(f[1] * fscale, nyq) * inv_rate); c2 = c2k; a2 = 1.0 - b2 - c2
		if nform > 2:
			b3 = r3k * cos(TAU * minf(f[2] * fscale, nyq) * inv_rate); c3 = c3k; a3 = 1.0 - b3 - c3
		if nform > 3:
			b4 = r4k * cos(TAU * minf(f[3] * fscale, nyq) * inv_rate); c4 = c4k; a4 = 1.0 - b4 - c4
		var step := f0 * inv_rate
		var va := voiced * per_amp
		var end := mini(i + BLOCK, n)
		for j in range(i, end):
			phase += step * per_mult
			if phase >= 1.0:
				phase -= 1.0
				per_mult = 1.0 + wob * (rng.randf() * 2.0 - 1.0)
				per_amp = 1.0 - shimmer * rng.randf()
				odd = not odd
				if odd:
					per_amp *= sub
				va = voiced * per_amp
			var gi := int(phase * PULSE)
			var x := va * slope[gi] + breath * noise[nk] * open[gi]
			nk = (nk + 1) & NOISE_MASK
			var y := a1 * x + b1 * p1 + c1 * q1
			q1 = p1; p1 = y
			var y2 := a2 * y + b2 * p2 + c2 * q2
			q2 = p2; p2 = y2
			var y3 := a3 * y2 + b3 * p3 + c3 * q3
			q3 = p3; p3 = y3
			var y4 := a4 * y3 + b4 * p4 + c4 * q4
			q4 = p4; p4 = y4
			out[j] = y4
		i = end
	normalize(out, 0.95)
	var drive: float = spec.get("drive", 0.0)
	if drive > 0.0:
		saturate(out, drive)
	return out


## Klatt resonator coefficients [A, B, C] for y = A x + B y1 + C y2.
func _resonator(freq: float, bandwidth: float) -> Array[float]:
	var c := -exp(-TAU * bandwidth * inv_rate)
	var b := 2.0 * exp(-PI * bandwidth * inv_rate) * cos(TAU * freq * inv_rate)
	return [1.0 - b - c, b, c]


## Formant frequencies at t along a vowel contour, glided linearly.
static func _vowel_at(pts: Array, t: float) -> Array:
	if pts.size() == 1 or t <= pts[0][0]:
		return VOWELS[pts[0][1]]
	for k in range(1, pts.size()):
		if t <= pts[k][0]:
			var w: float = (t - pts[k - 1][0]) / maxf(pts[k][0] - pts[k - 1][0], 1e-6)
			var from: Array = VOWELS[pts[k - 1][1]]
			var to: Array = VOWELS[pts[k][1]]
			return [lerpf(from[0], to[0], w), lerpf(from[1], to[1], w),
					lerpf(from[2], to[2], w), lerpf(from[3], to[3], w)]
	return VOWELS[pts[pts.size() - 1][1]]


## Linear interpolation through [[t, value], ...].
static func _curve(pts: Array, t: float) -> float:
	if t <= pts[0][0]:
		return pts[0][1]
	for k in range(1, pts.size()):
		if t <= pts[k][0]:
			var w: float = (t - pts[k - 1][0]) / maxf(pts[k][0] - pts[k - 1][0], 1e-6)
			return lerpf(pts[k - 1][1], pts[k][1], w)
	return pts[pts.size() - 1][1]


static func _value(v: Variant, t: float) -> float:
	return _curve(v, t) if v is Array else float(v)


# --- Noise and filters -----------------------------------------------------------

## Noise through a band-pass whose centre and Q follow contours, shaped by an
## amplitude contour: a swing through the air, a whistle, a swish of cloth.
## `centre` and `amp` are [[t, value], ...]; `q` a number.
func swept_noise(dur: float, centre: Array, q: float, amp: Array, lowpass_mix: float = 0.0) -> PackedFloat32Array:
	var n := int(dur * rate)
	var out := PackedFloat32Array()
	out.resize(n)
	var x1 := 0.0; var x2 := 0.0; var y1 := 0.0; var y2 := 0.0
	var lp := 0.0
	var noise := noise_table()
	var nk := rng.randi() & NOISE_MASK
	var i := 0
	while i < n:
		var t := float(i) / n
		var fc: float = minf(_curve(centre, t), 0.45 * rate)
		var a: float = _curve(amp, t)
		var w0 := TAU * fc * inv_rate
		var alpha := sin(w0) / (2.0 * q)
		var a0 := 1.0 + alpha
		var nb0 := alpha / a0
		var na1 := -2.0 * cos(w0) / a0
		var na2 := (1.0 - alpha) / a0
		var lpk := clampf(fc * 1.5 * TAU * inv_rate, 0.0, 1.0)
		var end := mini(i + BLOCK, n)
		for j in range(i, end):
			var x := noise[nk]
			nk = (nk + 1) & NOISE_MASK
			var y := nb0 * (x - x2) - na1 * y1 - na2 * y2
			x2 = x1; x1 = x; y2 = y1; y1 = y
			lp += lpk * (x - lp)
			out[j] = a * (y + lowpass_mix * lp)
		i = end
	normalize(out, 0.9)
	return out


## Band-passes a buffer in place (fixed centre).
func bandpass(buf: PackedFloat32Array, fc: float, q: float) -> void:
	var w0 := TAU * fc * inv_rate
	var alpha := sin(w0) / (2.0 * q)
	var a0 := 1.0 + alpha
	var nb0 := alpha / a0
	var na1 := -2.0 * cos(w0) / a0
	var na2 := (1.0 - alpha) / a0
	var x1 := 0.0; var x2 := 0.0; var y1 := 0.0; var y2 := 0.0
	for j in buf.size():
		var x := buf[j]
		var y := nb0 * (x - x2) - na1 * y1 - na2 * y2
		x2 = x1; x1 = x; y2 = y1; y1 = y
		buf[j] = y


## One-pole low-pass in place.
func lowpass(buf: PackedFloat32Array, fc: float) -> void:
	var k := 1.0 - exp(-TAU * fc * inv_rate)
	var y := 0.0
	for j in buf.size():
		y += k * (buf[j] - y)
		buf[j] = y


## A burst of white noise with an exponential decay (`tau` seconds), from
## `start` seconds, `dur` long, added into `buf`.
func add_noise_burst(buf: PackedFloat32Array, start: float, dur: float, tau: float, gain: float) -> void:
	var s := int(start * rate)
	var e := mini(s + mini(int(dur * rate), int(tau * 9.2 * rate)), buf.size())
	var k := exp(-inv_rate / tau)
	var env := gain
	var noise := noise_table()
	var nk := rng.randi() & NOISE_MASK
	for j in range(s, e):
		buf[j] += env * noise[nk]
		nk = (nk + 1) & NOISE_MASK
		env *= k


# --- Struck things ---------------------------------------------------------------

## A bank of decaying partials (modal synthesis), excited by `excite` (a
## buffer the length of the result: an impulse, a noise burst, a crackle).
## freqs in Hz, t60s in seconds, gains linear.
func modal(excite: PackedFloat32Array, freqs: Array, t60s: Array, gains: Array) -> PackedFloat32Array:
	var n := excite.size()
	var out := PackedFloat32Array()
	out.resize(n)
	# Past the last push and 80 dB of decay there is nothing left to compute.
	var last := n - 1
	while last > 0 and excite[last] == 0.0:
		last -= 1
	for k in freqs.size():
		var fk: float = freqs[k]
		if fk >= 0.45 * rate:
			continue
		var rr := exp(-6.91 / (float(t60s[k]) * rate))
		var c1 := 2.0 * rr * cos(TAU * fk * inv_rate)
		var c2 := -rr * rr
		var gk: float = gains[k] * sin(TAU * fk * inv_rate)
		var y1 := 0.0; var y2 := 0.0
		for j in mini(n, last + 1 + int(float(t60s[k]) * 1.35 * rate)):
			var y := c1 * y1 + c2 * y2 + excite[j]
			y2 = y1; y1 = y
			out[j] += gk * y
	return out


## A dull blow: a sine that drops in pitch from f_start to f_end as it dies
## away (tau seconds), plus a click.
func thud(dur: float, f_start: float, f_end: float, tau: float, click: float = 0.3) -> PackedFloat32Array:
	var n := int(dur * rate)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	var k := exp(-inv_rate / tau)
	var env := 1.0
	var glide := exp(-inv_rate / (tau * 0.6))
	var f := f_start
	for j in mini(n, int(tau * 9.2 * rate)):
		f = f_end + (f - f_end) * glide
		phase += f * inv_rate
		var s := sin(TAU * phase)
		out[j] = env * s
		env *= k
	var clicks := mini(int(0.004 * rate), n)
	for j in clicks:
		out[j] += click * (1.0 - float(j) / clicks) * (1.0 if j % 2 == 0 else -1.0)
	return out


## A plucked string (Karplus-Strong): a bow loosing, or the shaft of an
## arrow quivering where it stuck.
func pluck(dur: float, freq: float, decay: float, brightness: float = 0.5) -> PackedFloat32Array:
	var n := int(dur * rate)
	var out := PackedFloat32Array()
	out.resize(n)
	var length := maxi(int(rate / freq), 2)
	var line := PackedFloat32Array()
	line.resize(length)
	for j in length:
		line[j] = rng.randf() * 2.0 - 1.0
	var b := clampf(brightness, 0.0, 1.0)
	var idx := 0
	for j in n:
		var cur := line[idx]
		var nxt := line[(idx + 1) % length]
		line[idx] = decay * (b * cur + (1.0 - b) * 0.5 * (cur + nxt))
		out[j] = cur
		idx = (idx + 1) % length
	return out


## Sparse random impulses over [start, start + dur): rings of mail, grit.
func crackle(n: int, start: float, dur: float, count: int, gain: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(n)
	var s := int(start * rate)
	var span := maxi(int(dur * rate), 1)
	for k in count:
		var at := s + rng.randi_range(0, span - 1)
		if at < n:
			out[at] += gain * (rng.randf() * 2.0 - 1.0)
	return out


static func impulse(n: int, gain: float = 1.0) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(n)
	if n > 0:
		out[0] = gain
	return out


# --- Buffers -----------------------------------------------------------------------

func silence(dur: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(dur * rate))
	return out


## Adds `src` times `gain` into `dst` from `at` seconds, growing nothing.
func mix(dst: PackedFloat32Array, src: PackedFloat32Array, at: float = 0.0, gain: float = 1.0) -> void:
	var s := int(at * rate)
	var e := mini(dst.size(), s + src.size())
	for j in range(maxi(s, 0), e):
		dst[j] += gain * src[j - s]


## Adds `src` played `speed` times faster (higher and shorter) into `dst`.
func mix_resampled(dst: PackedFloat32Array, src: PackedFloat32Array, at: float, gain: float, speed: float) -> void:
	var s := int(at * rate)
	var count := mini(int((src.size() - 1) / speed), dst.size() - s)
	var pos := 0.0
	for j in count:
		var k := int(pos)
		var w := pos - k
		dst[s + j] += gain * (src[k] + w * (src[k + 1] - src[k]))
		pos += speed


## Multiplies a buffer by an exponential decay from `start` seconds.
func decay(buf: PackedFloat32Array, tau: float, start: float = 0.0) -> void:
	var k := exp(-inv_rate / tau)
	var env := 1.0
	for j in range(int(start * rate), buf.size()):
		buf[j] *= env
		env *= k


## Multiplies a buffer by a contour [[t, gain], ...] (t 0..1).
func shape(buf: PackedFloat32Array, pts: Array) -> void:
	var n := buf.size()
	var i := 0
	while i < n:
		var g0 := _curve(pts, float(i) / n)
		var e := mini(i + BLOCK, n)
		var g1 := _curve(pts, float(e) / n)
		var dg := (g1 - g0) / float(e - i)
		for j in range(i, e):
			buf[j] *= g0
			g0 += dg
		i = e


static func normalize(buf: PackedFloat32Array, peak: float) -> void:
	var top := 0.0
	for j in buf.size():
		top = maxf(top, absf(buf[j]))
	if top < 1e-9:
		return
	var k := peak / top
	for j in buf.size():
		buf[j] *= k


## tanh soft clip at `drive`, keeping the peak where it was.
static func saturate(buf: PackedFloat32Array, drive: float) -> void:
	var k := 1.0 / tanh(drive)
	for j in buf.size():
		buf[j] = tanh(buf[j] * drive) * k


## The last step for every clip: no DC, no clicks at either end, a peak of
## `peak` (below full scale, so nothing clips).
func finish(buf: PackedFloat32Array, peak: float = 0.89, fade_in: float = 0.002, fade_out: float = 0.012) -> PackedFloat32Array:
	var n := buf.size()
	# DC blocker: y = x - x1 + R y1, about 20 Hz.
	var x1 := 0.0
	var y1 := 0.0
	for j in n:
		var x := buf[j]
		var y := x - x1 + 0.9943 * y1
		x1 = x
		y1 = y
		buf[j] = y
	var fi := mini(int(fade_in * rate), n)
	for j in fi:
		buf[j] *= float(j) / fi
	var fo := mini(int(fade_out * rate), n)
	for j in fo:
		buf[n - 1 - j] *= float(j) / fo
	normalize(buf, peak)
	return buf


## Packs a buffer as 16-bit PCM. `loop` makes it repeat end to start.
## The conversion is left to the engine's WAV reader (handed the floats as
## they are), which is many times faster than a loop here.
func to_stream(buf: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var data := buf.to_byte_array()
	var wav := PackedByteArray()
	wav.resize(44)
	wav.encode_u32(0, 0x46464952)  # "RIFF"
	wav.encode_u32(4, 36 + data.size())
	wav.encode_u32(8, 0x45564157)  # "WAVE"
	wav.encode_u32(12, 0x20746d66)  # "fmt "
	wav.encode_u32(16, 16)
	wav.encode_u16(20, 3)  # IEEE float
	wav.encode_u16(22, 1)
	wav.encode_u32(24, rate)
	wav.encode_u32(28, rate * 4)
	wav.encode_u16(32, 4)
	wav.encode_u16(34, 32)
	wav.encode_u32(36, 0x61746164)  # "data"
	wav.encode_u32(40, data.size())
	wav.append_array(data)
	var stream := AudioStreamWAV.load_from_buffer(wav, WAV_OPTIONS)
	if stream == null or stream.format != AudioStreamWAV.FORMAT_16_BITS:
		stream = _pcm_stream(buf)
	if loop:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = buf.size()
	return stream


## The same as to_stream's engine path, sample by sample: kept for an engine
## whose WAV reader will not take the buffer.
func _pcm_stream(buf: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(buf.size() * 2)
	for j in buf.size():
		bytes.encode_s16(j * 2, clampi(int(buf[j] * 32767.0), -32767, 32767))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.stereo = false
	stream.data = bytes
	return stream


# --- Added for Arena Elemental --------------------------------------------------------

## A tone of additive partials: `harm` is [[ratio, gain], ...] over a pitch
## contour `f_pts` ([[t, hz], ...]), shaped by `amp_pts`. `vib` = [rate, depth].
## Cheap enough for short sounds and the slow music pads.
func tone(dur: float, f_pts: Array, amp_pts: Array, harm: Array, vib: Array = [0.0, 0.0]) -> PackedFloat32Array:
	var n := int(dur * rate)
	var out := PackedFloat32Array()
	out.resize(n)
	var nh := harm.size()
	var phases := PackedFloat32Array()
	phases.resize(nh)
	for k in nh:
		phases[k] = rng.randf()
	var i := 0
	while i < n:
		var t := float(i) / n
		var sec := float(i) * inv_rate
		var f: float = _curve(f_pts, t) * (1.0 + float(vib[1]) * sin(TAU * float(vib[0]) * sec))
		var a0 := _curve(amp_pts, t)
		var e := mini(i + BLOCK, n)
		var a1 := _curve(amp_pts, float(e) / n)
		var da := (a1 - a0) / float(e - i)
		for k in nh:
			var fk: float = f * float(harm[k][0])
			if fk >= 0.45 * rate:
				continue
			var g: float = harm[k][1]
			var step := fk * inv_rate
			var ph := phases[k]
			var a := a0
			for j in range(i, e):
				out[j] += a * g * sin(TAU * ph)
				ph += step
				a += da
			phases[k] = fmod(ph, 1.0)
		i = e
	return out


## Two-operator FM: a bell, a coin, a chime. `index` is a contour of the
## modulation depth (in multiples of the modulator frequency).
func fm(dur: float, carrier: float, ratio: float, index: Array, amp: Array) -> PackedFloat32Array:
	var n := int(dur * rate)
	var out := PackedFloat32Array()
	out.resize(n)
	var pc := 0.0
	var pm := 0.0
	var fmod_hz := carrier * ratio
	var i := 0
	while i < n:
		var t := float(i) / n
		var idx := _curve(index, t)
		var a := _curve(amp, t)
		var e := mini(i + BLOCK, n)
		for j in range(i, e):
			pm += fmod_hz * inv_rate
			pc += carrier * inv_rate
			out[j] = a * sin(TAU * pc + idx * sin(TAU * pm))
		pc = fmod(pc, 1.0)
		pm = fmod(pm, 1.0)
		i = e
	return out


## One-pole low-pass whose cutoff follows a contour [[t, hz], ...].
func lowpass_sweep(buf: PackedFloat32Array, f_pts: Array) -> void:
	var n := buf.size()
	var y := 0.0
	var i := 0
	while i < n:
		var k := 1.0 - exp(-TAU * minf(_curve(f_pts, float(i) / n), 0.45 * rate) * inv_rate)
		var e := mini(i + BLOCK, n)
		for j in range(i, e):
			y += k * (buf[j] - y)
			buf[j] = y
		i = e


## Band-pass with a centre that follows a contour (in place).
func bandpass_sweep(buf: PackedFloat32Array, f_pts: Array, q: float) -> void:
	var n := buf.size()
	var x1 := 0.0; var x2 := 0.0; var y1 := 0.0; var y2 := 0.0
	var i := 0
	while i < n:
		var fc := minf(_curve(f_pts, float(i) / n), 0.45 * rate)
		var w0 := TAU * fc * inv_rate
		var alpha := sin(w0) / (2.0 * q)
		var a0 := 1.0 + alpha
		var nb0 := alpha / a0
		var na1 := -2.0 * cos(w0) / a0
		var na2 := (1.0 - alpha) / a0
		var e := mini(i + BLOCK, n)
		for j in range(i, e):
			var x := buf[j]
			var y := nb0 * (x - x2) - na1 * y1 - na2 * y2
			x2 = x1; x1 = x; y2 = y1; y1 = y
			buf[j] = y
		i = e


## A buffer `dur + fold` long folded onto `dur` with a crossfade, so it loops
## without a seam (the murmur trick from the crowd).
func loopify(buf: PackedFloat32Array, dur: float) -> PackedFloat32Array:
	var m := int(dur * rate)
	var span := buf.size() - m
	if span <= 0:
		return buf
	var out := PackedFloat32Array()
	out.resize(m)
	for j in m:
		out[j] = buf[j] * (1.0 if j >= span else float(j) / span)
	for j in range(m, buf.size()):
		out[j - m] += buf[j] * (1.0 - float(j - m) / span)
	return out


## A few feedback delays (a cheap room or a far-off echo), mixed in place.
func echo(buf: PackedFloat32Array, delays: Array, feedback: float, wet: float) -> void:
	var dry := buf.duplicate()
	for d in delays:
		var s := maxi(int(float(d) * rate), 1)
		var line := dry.duplicate()
		for j in range(s, line.size()):
			line[j] += line[j - s] * feedback
		for j in range(s, buf.size()):
			buf[j] += wet * line[j - s] / delays.size()


## Peak of a buffer (for tests and checks).
static func peak(buf: PackedFloat32Array) -> float:
	var top := 0.0
	for j in buf.size():
		top = maxf(top, absf(buf[j]))
	return top
