## Neutral markets and merchants (mercados), sim side.
## Source: WIP site/mundo_razas_wip.html — markets are generated in "territorios de las razas y mercados
## neutrales" (~1175-1286, ported in scripts/world/civs_gen.gd): two markets, one stall per race with a
## merchant `{race, n, x, z, y, ry, stock}` (stock = MST[race]); `inSafe(x,z,m)` (a market is a neutral
## zone); 'moneda' (Moneda de oro) drops from goblins (1-3, rey 15-25) and the race kinds (2-6, leader 30-50);
## `/coins 500` in the console. The WIP refers to the shop ("ver 'mercados' más abajo para la tienda") but
## does NOT contain it yet: no prices, no buy/sell, no window, and inSafe is defined but never called.
## GODOT-ONLY (until the WIP adds its shop): the prices and rules below. Each merchant SELLS its stock for
## coins and BUYS any of the player's items except coins at SELL_K of the price. Buying/selling only touches
## the local player's inventory (P.inv), so in co-op every player trades with their own purse (no messages).
## Window state like interact.gd: w.ui_open + meta "ui" = "market", meta "market_mer" = [market i, merchant i].
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Inv := preload("res://scripts/sim/inventory_ops.gd")

## distance at which E talks to a merchant (the village NPC uses 3.2)
const TALK_R := 3.2
## a merchant buys at 40 % of its selling price (rounded down, at least 1 coin)
const SELL_K := 0.4
## buying price in coins of the items the merchants stock (MST); anything else: BY_RAR[rarity]
const PRICE := {
	"bayas": 2, "madera": 2, "piedra": 2, "carne": 3, "asado": 5, "cuero": 6, "hierro": 8, "seda": 8, "quitina": 10,
	"cristal": 10, "pocion": 12, "veneno": 12, "chispa": 14, "fhielo": 14, "oro": 15, "elixir": 20, "oscura": 25,
	"nrayo": 30, "granpocion": 35, "botas": 45, "h_fuego": 45, "h_hielo": 45, "h_veneno": 45, "h_rayo": 45, "h_oscuro": 45,
	"armcuero": 50, "aprendiz": 30, "baston": 60, "daga": 60, "katana": 60, "lanza": 70, "hacha": 70, "espada": 70,
	"cetro": 110, "armhierro": 110, "mandoble": 120,
}
const BY_RAR := [4, 12, 40, 150]


static func list(w) -> Array:
	return w.get_meta("markets", []) if w != null else []


## const inSafe=(x,z,m=0)=>MARKETS.some(k=>Math.hypot(k.x-x,k.z-z)<k.R+m)
## (defined in the WIP — "nadie ataca ni aparecen criaturas" — but not used by it yet; not wired here either)
static func in_safe(w, x: float, z: float, m: float = 0.0) -> bool:
	for k in list(w):
		if JS.hypot(float(k.x) - x, float(k.z) - z) < float(k.R) + m:
			return true
	return false


static func merchant(w, mi: int, i: int):
	var ms := list(w)
	if mi < 0 or mi >= ms.size():
		return null
	var mer: Array = ms[mi].mer
	return mer[i] if i >= 0 and i < mer.size() else null


## Nearest merchant within TALK_R of the local player (findTarget branch, before tunnels/chests), or null.
static func find_merchant(w):
	var P = w.P
	var best = null
	var bd := TALK_R
	for m in list(w):
		if JS.hypot(float(m.x) - P.pos.x, float(m.z) - P.pos.z) > float(m.R) + 4:
			continue
		for q in m.mer:
			var d := JS.hypot(float(q.x) - P.pos.x, float(q.z) - P.pos.z)
			if d < bd and absf(float(q.y) - P.pos.y) < 2.5:
				bd = d
				best = q
	return best


static func coins(w) -> int:
	return int(w.P.inv.get("moneda", 0))


static func price(k: String) -> int:
	var ep: int = load("res://scripts/sim/elf_gear.gd").price(k) # equipo élfico (elf_gear.gd)
	if ep > 0:
		return ep
	if PRICE.has(k):
		return int(PRICE[k])
	return int(BY_RAR[clampi(Inv.rar(k), 0, 3)])


static func sell_price(k: String) -> int:
	if k == "moneda" or not Ref.t("ITEMS").has(k):
		return 0
	return maxi(1, int(floor(price(k) * SELL_K)))


# ---------------- window ----------------
static func open_market(w, mer: Dictionary) -> void:
	w.ui_open = true
	w.set_meta("ui", "market")
	w.set_meta("market_mer", [int(mer.market), int(mer.i)])
	w.P.face = atan2(float(mer.x) - w.P.pos.x, float(mer.z) - w.P.pos.z)


## The merchant whose window is open, or null.
static func current(w):
	if String(w.get_meta("ui", "")) != "market" or not w.has_meta("market_mer"):
		return null
	var id: Array = w.get_meta("market_mer")
	return merchant(w, int(id[0]), int(id[1]))


static func close_market(w) -> void:
	w.ui_open = false
	w.set_meta("ui", "")
	w.remove_meta("market_mer")


# ---------------- trade ----------------
## Buys n of item k from merchant mer. Returns true on success; the message goes to w.msg.
static func buy(w, mer: Dictionary, k: String, n: int = 1) -> bool:
	var P = w.P
	if n <= 0 or not mer.stock.has(k) or not Ref.t("ITEMS").has(k):
		return false
	var cost := price(k) * n
	if coins(w) < cost:
		w.msg("No tienes suficientes monedas (%d de %d)" % [coins(w), cost])
		return false
	P.inv.moneda -= cost
	P.inv[k] = int(P.inv.get(k, 0)) + n
	w.msg("Compras %s%s por %d monedas" % ["" if n == 1 else "%d × " % n, Ref.item_name(k), cost])
	w.fx({"k": "burst", "p": P.pos + Vector3(0, 1, 0), "c": "#ffd24a"})
	return true


## Sells n of item k (any item the player carries, not coins). Returns true on success.
static func sell(w, k: String, n: int = 1) -> bool:
	var P = w.P
	var each := sell_price(k)
	if n <= 0 or each <= 0 or int(P.inv.get(k, 0)) < n:
		return false
	P.inv[k] -= n
	P.inv.moneda = coins(w) + each * n
	w.msg("Vendes %s%s por %d monedas" % ["" if n == 1 else "%d × " % n, Ref.item_name(k), each * n])
	return true


## Everything the market window shows: {title, coins, buy:[{k,n,price,can}], sell:[{k,n,count,price}]}.
static func view(w, mer: Dictionary) -> Dictionary:
	var P = w.P
	var c := coins(w)
	var b: Array = []
	for k in mer.stock:
		b.append({"k": k, "n": Ref.item_name(k), "price": price(k), "can": c >= price(k), "have": int(P.inv.get(k, 0))})
	var s: Array = []
	for k in Ref.t("ITEMS"):
		var have := int(P.inv.get(k, 0))
		if have > 0 and sell_price(k) > 0:
			s.append({"k": k, "n": Ref.item_name(k), "count": have, "price": sell_price(k)})
	return {"title": String(mer.n), "race": String(mer.race), "coins": c, "buy": b, "sell": s}
