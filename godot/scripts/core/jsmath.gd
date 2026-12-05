## JavaScript-compatible math helpers so ports of reference/mundo.html stay bit-exact.
## Reference: mundo.html lines ~294-298 (clamp, lerp, smooth, wrapA, mulberry).
extends RefCounted

const U32 := 0xFFFFFFFF
const TWO32 := 4294967296


static func clampf_js(v: float, a: float, b: float) -> float:
	return a if v < a else (b if v > b else v)


static func lerp_js(a: float, b: float, t: float) -> float:
	return a + (b - a) * t


## const smooth=(a,b,x)=>{const t=clamp((x-a)/(b-a),0,1);return t*t*(3-2*t)}
static func smooth(a: float, b: float, x: float) -> float:
	var t := clampf_js((x - a) / (b - a), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


## const wrapA=a=>((a+PI)%(2PI)+2PI)%(2PI)-PI  (JS % = fmod)
static func wrap_a(a: float) -> float:
	return fmod(fmod(a + PI, TAU) + TAU, TAU) - PI


## Math.round: rounds .5 toward +infinity (GDScript round() rounds half away from zero).
static func js_round(v: float) -> float:
	return floorf(v + 0.5)


## Math.hypot (3 args).
static func hypot3(x: float, y: float, z: float) -> float:
	return sqrt(x * x + y * y + z * z)


## Math.hypot (2 args). Uses sqrt(x*x+y*y); may differ from V8 in the last ulp only.
static func hypot(x: float, y: float) -> float:
	return sqrt(x * x + y * y)


## int32 signed view of a 32-bit pattern.
static func i32(x: int) -> int:
	x = x & U32
	return x - TWO32 if x >= 0x80000000 else x


## u32 view (x>>>0)
static func u32(x: int) -> int:
	return x & U32


## Math.imul(a,b): low 32 bits of the product, signed. Split to avoid 64-bit overflow.
static func imul(a: int, b: int) -> int:
	a = a & U32
	b = b & U32
	var lo := (a & 0xFFFF) * b
	var hi := ((a >> 16) * b) & 0xFFFF
	return i32(lo + (hi << 16))


## x>>>n
static func ushr(x: int, n: int) -> int:
	return (x & U32) >> n


## JS `x|0` for a finite double.
static func to_int32(v: float) -> int:
	if is_nan(v) or is_inf(v):
		return 0
	var t := int(v) # truncates toward zero
	return i32(t)


## mulberry32 RNG identical to the reference `mulberry(a)`.
class Mulberry:
	var a: int

	func _init(seed: int) -> void:
		a = (seed & 0xFFFFFFFF)

	func next() -> float:
		# a|=0;a=a+0x6D2B79F5|0;
		a = (a + 0x6D2B79F5) & 0xFFFFFFFF
		var av := a
		# let t=Math.imul(a^a>>>15,1|a);
		var t := _imul(av ^ (av >> 15), 1 | av)
		# t=t+Math.imul(t^t>>>7,61|t)^t;
		var tu := t & 0xFFFFFFFF
		t = ((t + _imul(tu ^ (tu >> 7), 61 | tu)) & 0xFFFFFFFF) ^ tu
		# return((t^t>>>14)>>>0)/4294967296
		var tt := t & 0xFFFFFFFF
		return float((tt ^ (tt >> 14)) & 0xFFFFFFFF) / 4294967296.0

	static func _imul(x: int, y: int) -> int:
		x = x & 0xFFFFFFFF
		y = y & 0xFFFFFFFF
		var lo := (x & 0xFFFF) * y
		var hi := ((x >> 16) * y) & 0xFFFF
		return (lo + (hi << 16)) & 0xFFFFFFFF


static func mulberry(seed: int) -> Mulberry:
	return Mulberry.new(seed)
