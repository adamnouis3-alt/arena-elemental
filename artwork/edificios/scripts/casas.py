# Casas de ciudad con interior para el juego (planta 2): machiya (tienda, casa, almacén kura) y posada.
# Cada función devuelve (exterior, interior, col): las piezas de fuera (siempre visibles), las de dentro (el juego
# solo las dibuja de cerca) y su colisión. Las usa exportar_godot.py.
# Coordenadas de Blender: frente hacia -Y, calle en z = 0, la casa centrada en el origen.
# Colisión (Col), en las mismas coordenadas:
#   cajas  [x0, y0, z0, x1, y1, z1]: muros y muebles grandes (no se atraviesan);
#   suelos [x0, y0, x1, y1, z]: se anda por encima (zócalo, tarima, piso de arriba);
#   rampas [x0, y0, x1, y1, z_en_y0, z_en_y1]: escaleras (la altura cambia a lo largo de Y).
import math, random
from mathutils import Vector
import japones as J
from japones import caja, cilindro, esfera, viga, mueble

ZB = 0.3    # cima del zócalo de piedra = suelo de la entrada (se sube andando)
AG = 0.4    # tarima elevada de las habitaciones sobre la entrada (agari)
G = 0.15    # grosor de los muros
H1 = 3.0    # alto del piso de abajo
LOSA = 0.25  # forjado entre pisos
H2 = 2.5    # alto del piso de arriba


class Col:
    def __init__(s):
        s.cajas, s.suelos, s.rampas, s.puntos = [], [], [], {}

    def caja(s, x0, y0, z0, x1, y1, z1):
        s.cajas.append([round(v, 3) for v in (min(x0, x1), min(y0, y1), min(z0, z1), max(x0, x1), max(y0, y1), max(z0, z1))])

    def suelo(s, x0, y0, x1, y1, z):
        if x1 - x0 > 0.05 and y1 - y0 > 0.05:
            s.suelos.append([round(v, 3) for v in (x0, y0, x1, y1, z)])

    def rampa(s, x0, y0, x1, y1, za, zb):
        s.rampas.append([round(v, 3) for v in (x0, y0, x1, y1, za, zb)])

    def solido(s, objs, enc=0.0):
        """Caja que envuelve unas piezas (un mueble): se toma de sus vértices ya colocados."""
        lo, hi = Vector((1e9,) * 3), Vector((-1e9,) * 3)
        for o in objs:
            if o.type != "MESH":
                continue
            mw = o.matrix_basis
            for v in o.data.vertices:
                p = mw @ v.co
                lo = Vector(map(min, lo, p))
                hi = Vector(map(max, hi, p))
        if lo.x < hi.x:
            s.caja(lo.x - enc, lo.y - enc, lo.z, hi.x + enc, hi.y + enc, hi.z)


def pared(M, out, col, eje, fijo, a, b, z0, h, huecos=(), m=None, colision=True):
    """Muro recto: eje 'x' va de x=a a x=b en y=fijo; eje 'y' de y=a a y=b en x=fijo.
    huecos: [(centro, ancho, z_abajo, z_arriba, tipo)], medidos desde z0; tipo 'puerta' o 'abierto' (se pasa)
    o 'ventana' (celosía de papel, no se pasa)."""
    m = m or M.madera

    def pieza(c0, c1, za, zb, mat=None):
        if c1 - c0 < 0.01 or zb - za < 0.01:
            return
        if eje == "x":
            out.append(caja("muro", (c1 - c0, G, zb - za), ((c0 + c1) / 2, fijo, (za + zb) / 2), mat or m))
        else:
            out.append(caja("muro", (G, c1 - c0, zb - za), (fijo, (c0 + c1) / 2, (za + zb) / 2), mat or m))

    def colis(c0, c1):
        if not colision or c1 - c0 < 0.01:
            return
        if eje == "x":
            col.caja(c0, fijo - G / 2, z0, c1, fijo + G / 2, z0 + h)
        else:
            col.caja(fijo - G / 2, c0, z0, fijo + G / 2, c1, z0 + h)

    cur, cc = a, a
    for c, w, hb, ht, tipo in sorted(huecos):
        h0, h1 = c - w / 2, c + w / 2
        pieza(cur, h0, z0, z0 + h)
        pieza(h0, h1, z0 + ht, z0 + h)  # dintel
        pieza(h0, h1, z0, z0 + hb)      # antepecho (0 en puertas)
        if tipo == "ventana":
            p0, p1 = ((h0, fijo), (h1, fijo)) if eje == "x" else ((fijo, h0), (fijo, h1))
            out += J.celosia(M, p0, p1, z0 + hb, z0 + ht, 3, max(2, int(w / 0.35)))
        else:
            colis(cc, h0)
            cc = h1
        for e in (h0, h1):  # marco de madera en los bordes del hueco
            if eje == "x":
                out.append(caja("marco", (0.12, G + 0.06, ht - hb), (e, fijo, z0 + (hb + ht) / 2), M.acento))
            else:
                out.append(caja("marco", (G + 0.06, 0.12, ht - hb), (fijo, e, z0 + (hb + ht) / 2), M.acento))
        cur = h1
    pieza(cur, b, z0, z0 + h)
    colis(cc, b)


def _con(col, objs, enc=0.0):
    """Añade la caja de un mueble a la colisión y devuelve sus piezas."""
    col.solido(objs, enc)
    return objs


def machiya(M, w=7.0, d=10.0, pisos=2, tipo="tienda", sem=0):
    """Casa-tienda de ciudad con interior. tipo: tienda (frente abierto, mostrador, género y mercader),
    casa (puerta y celosía koshi), kura (almacén de yeso con puerta gruesa) o posada (más ancha, cuartos arriba).
    Dentro, como en las machiya de verdad: un pasillo de tierra (tōri-niwa) de delante a atrás a un lado,
    y al otro las habitaciones sobre una tarima; arriba se sube por una escalera empinada."""
    rg = random.Random(sem)
    ext, inn, col = [], [], Col()
    x0, x1, y0, y1 = -w / 2, w / 2, -d / 2, d / 2
    xa, xb, ya, yb = x0 + G, x1 - G, y0 + G, y1 - G  # caras de dentro de los muros
    kura = tipo == "kura"
    lado = rg.choice((-1, 1))  # lado del pasillo de tierra (doma)
    dw = 1.8
    dx0, dx1 = (xb - dw, xb) if lado > 0 else (xa, xa + dw)  # pasillo de tierra
    rx0, rx1 = (xa, dx0) if lado > 0 else (dx1, xb)          # habitaciones
    xd = (dx0 + dx1) / 2                                      # puerta, en el pasillo
    z1 = ZB + H1
    z2 = z1 + LOSA
    pared_m = M.yeso if kura or rg.random() < 0.25 else M.madera

    # --- zócalo, suelo de la entrada y tarima
    ext.append(J.zocalo(M, 0, 0, w + 0.2, d + 0.2, ZB))
    col.suelo(x0 - 0.1, y0 - 0.1, x1 + 0.1, y1 + 0.1, ZB)
    zt = ZB if kura else ZB + AG  # suelo de las habitaciones
    ytienda = ya + (3.0 if tipo in ("tienda", "posada") else 0.0)  # la tienda ocupa los 3 m de delante
    if not kura:
        inn.append(caja("doma", (dx1 - dx0, yb - ya, 0.03), ((dx0 + dx1) / 2, (ya + yb) / 2, ZB + 0.015), M.tierra))
        if ytienda > ya:  # tienda: entarimado al nivel de la calle
            inn.append(caja("suelo_tienda", (rx1 - rx0, ytienda - ya, 0.03), ((rx0 + rx1) / 2, (ya + ytienda) / 2, ZB + 0.015), M.suelo))
        inn.append(caja("tarima", (rx1 - rx0, yb - ytienda, AG), ((rx0 + rx1) / 2, (ytienda + yb) / 2, ZB + AG / 2), M.madera))
        kx = rx1 if lado > 0 else rx0  # borde de la tarima junto al pasillo (agari-kamachi)
        inn.append(caja("kamachi", (0.14, yb - ytienda, AG + 0.02), (kx, (ytienda + yb) / 2, ZB + AG / 2), M.laca))
        inn.append(caja("kamachi", (rx1 - rx0, 0.14, AG + 0.02), ((rx0 + rx1) / 2, ytienda, ZB + AG / 2), M.laca))
        col.suelo(rx0, ytienda, rx1, yb, zt)
    else:
        inn.append(caja("suelo_kura", (xb - xa, yb - ya, 0.03), (0, (ya + yb) / 2, ZB + 0.015), M.suelo))

    # --- muros del piso de abajo
    if tipo in ("tienda", "posada"):
        a = min(w - 1.2, 5.2)
        # la entrada abierta llega siempre hasta el pasillo de tierra (en las casas anchas no cabe centrada)
        ca = lado * max(0.0, w / 2 - 0.6 - a / 2)
        frente = [(ca, a, 0.0, 2.4, "abierto")]
    elif kura:
        frente = [(xd, 1.3, 0.0, 2.2, "puerta")]
    else:
        frente = [(xd, 1.2, 0.0, 2.2, "puerta"), ((rx0 + rx1) / 2, min(rx1 - rx0 - 0.6, 3.0), 0.8, 2.0, "ventana")]
    pared(M, ext, col, "x", y0 + G / 2, x0, x1, ZB, H1, frente, pared_m)
    pared(M, ext, col, "x", y1 - G / 2, x0, x1, ZB, H1, [] if kura else [((rx0 + rx1) / 2, 1.4, 0.9, 2.0, "ventana")], pared_m)
    pared(M, ext, col, "y", x0 + G / 2, y0 + G, y1 - G, ZB, H1, [], pared_m)
    pared(M, ext, col, "y", x1 - G / 2, y0 + G, y1 - G, ZB, H1, [], pared_m)
    if kura:  # zócalo de tablas oscuras alrededor y ventanitas altas con contraventana
        ext.append(caja("zocalo_kura", (w + 0.04, d + 0.04, 1.3), (0, 0, ZB + 0.65), M.laca if rg.random() < 0.5 else M.madera))
        ext.append(caja("ventana", (0.8, 0.12, 0.7), (rg.uniform(-1, 1), y0 - 0.02, z1 - 0.9), M.madera))
        for s in (-1, 1):  # hojas de la puerta abiertas, gruesas como de almacén
            ext.append(caja("hoja_kura", (0.7, 0.2, 2.2), (xd + s * 1.05, y0 - 0.1, ZB + 1.1), M.yeso))
    else:  # postes de la fachada, viga y celosía koshi delante del muro
        nx = max(2, round(w / 1.8))
        for k in range(nx + 1):
            px = x0 + 0.1 + (w - 0.2) * k / nx
            if abs(px - xd) < 0.75 or any(t == "puerta" and abs(px - c) < a / 2 + 0.15 for c, a, _, _, t in frente):
                continue  # ningún poste delante de una puerta ni de la entrada al pasillo de tierra
            ext.append(caja("poste", (0.2, 0.22, H1), (px, y0 + 0.05, ZB + H1 / 2), M.acento))
            col.caja(px - 0.1, y0 - 0.06, ZB, px + 0.1, y0 + 0.16, ZB + H1)  # los postes también paran (los de la entrada abierta)
            if "poste" not in col.puntos and frente[0][4] == "abierto" and abs(px - frente[0][0]) < frente[0][1] / 2 - 0.2:
                col.puntos["poste"] = [px, y0 + 0.05, ZB]  # un poste en mitad de la entrada abierta (pruebas)
        ext.append(caja("viga", (w, 0.28, 0.3), (0, y0 + 0.05, z1 - 0.15), M.madera))
        if tipo == "casa":
            c, a = frente[1][0], frente[1][1]
            for k in range(int(a / 0.13)):
                ext.append(caja("koshi", (0.05, 0.06, 2.0), (c - a / 2 + 0.06 + k * 0.13, y0 - 0.04, ZB + 1.3), M.acento))
    # techo del piso de abajo (forjado) con el hueco de la escalera
    sx0, sx1 = (rx0, rx0 + 1.0) if lado > 0 else (rx1 - 1.0, rx1)  # escalera pegada al muro de las habitaciones
    s_top, s_bot = yb - 4.2, yb - 0.9  # la escalera sube de atrás (s_bot) hacia delante (s_top)
    # el hueco del forjado llega casi al pie de la escalera: al bajar, la cabeza pasa bajo su borde y su barandilla
    s_hueco = s_bot - 0.3
    # puntos para el juego (personajes que entran, pruebas): fuera ante la puerta, al fondo del pasillo de tierra,
    # al pie de la escalera y arriba
    col.puntos["puerta"] = [xd, y0 - 1.5, 0.0]
    col.puntos["fondo"] = [xd, yb - 3.2, ZB]
    if pisos == 2:
        col.puntos["escalera"] = [(sx0 + sx1) / 2, s_bot + 0.45, zt]
        col.puntos["arriba"] = [(sx0 + sx1) / 2, s_top - 1.0, z2]
        ext += J.suelo_hueco(M, xa, ya, xb, yb, sx0, s_top, sx1, s_hueco, z2, M.suelo, LOSA)
    else:
        ext.append(caja("techo", (xb - xa, yb - ya, 0.1), (0, 0, z1 + 0.05), M.madera))

    # --- alero de teja sobre el piso de abajo (hisashi), farol y cartel
    ext.append(caja("hisashi", (w + 0.4, 1.4, 0.1), (0, y0 - 0.45, z1 + 0.2), M.teja, (0.33, 0, 0)))
    ext.append(caja("hisashi_borde", (w + 0.45, 0.14, 0.14), (0, y0 - 1.1, z1 - 0.02), M.cumbre))
    if not kura:
        ext += cc_chochin(M, -lado * (w / 2 - 0.6), y0 - 0.9, z1 - 0.45, 0.2)
        if rg.random() < 0.7:
            sx = -lado * (w / 2 - 0.35)
            ext.append(caja("kanban", (0.42, 0.07, 1.3), (sx, y0 - 0.25, ZB + 1.7), M.madera))
            ext.append(caja("kanban_papel", (0.32, 0.01, 1.1), (sx, y0 - 0.29, ZB + 1.7), M.aviso))
    if tipo in ("tienda", "posada"):  # noren sobre la entrada abierta
        nor = rg.choice([M.tela, M.tela, M.blanco, M.morado])
        ca, a = frente[0][0], frente[0][1]
        for k in range(4):
            ext.append(caja("noren", (a / 4 - 0.05, 0.02, 0.75), (ca - a / 2 + (k + 0.5) * a / 4, y0 - 0.06, ZB + 2.0), nor))
        ext += J.emblema(M, ca, y0 - 0.075, ZB + 2.05, 0.16)
    elif tipo == "casa":
        ext.append(caja("noren", (1.1, 0.02, 0.55), (xd, y0 - 0.06, ZB + 1.95), M.tela))

    # --- piso de arriba: muros retranqueados 0,8 m, celosía al frente, balcón a veces
    ztop = z1 + 0.25
    yf2 = y0 + 0.8
    if pisos == 2:
        p2 = M.yeso if kura or rg.random() < 0.5 else pared_m
        vent = [] if kura else [(0.0, w * 0.6, 0.6, 1.9, "ventana")]
        pared(M, ext, col, "x", yf2 + G / 2, x0, x1, z2, H2, vent, p2)
        pared(M, ext, col, "x", y1 - G / 2, x0, x1, z2, H2, [] if kura else [(0.0, 1.6, 0.7, 1.8, "ventana")], p2)
        pared(M, ext, col, "y", x0 + G / 2, yf2 + G, y1 - G, z2, H2, [], p2)
        pared(M, ext, col, "y", x1 - G / 2, yf2 + G, y1 - G, z2, H2, [], p2)
        if kura:
            ext.append(caja("ventana2", (0.7, 0.12, 0.6), (0, yf2 - 0.02, z2 + 1.4), M.madera))
        elif rg.random() < 0.35:
            ext += J.barandilla(M, (x0 + 0.3, yf2 - 0.5), (x1 - 0.3, yf2 - 0.5), z2, 0.75, 0.6)
            ext.append(caja("balcon", (w - 0.5, 0.55, 0.08), (0, yf2 - 0.27, z2 - 0.02), M.suelo))
        ztop = z2 + H2
        ext.append(caja("techo2", (xb - xa, y1 - yf2 - 2 * G, 0.08), (0, (yf2 + y1) / 2, ztop - 0.04), M.madera))
        # suelo de arriba sin el hueco de la escalera
        hy0, hy1 = s_top, s_hueco
        ix0, ix1, iy0, iy1 = xa, xb, yf2 + G, yb
        col.suelo(ix0, iy0, ix1, hy0, z2)
        col.suelo(ix0, hy1, ix1, iy1, z2)
        col.suelo(ix0, hy0, sx0, hy1, z2)
        col.suelo(sx1, hy0, ix1, hy1, z2)
        # escalera: rampa de s_bot (abajo, z de la tarima) a s_top (arriba)
        inn += J.peldanos(M, (sx0 + 0.5, s_bot, zt), (sx0 + 0.5, s_top, z2), 0.9, 13)
        col.rampa(sx0, s_top, sx1, s_bot, z2, zt)
        yk = s_top + (s_bot - s_top) * 0.55  # bajo la parte alta de la escalera: armario (no se pasa por debajo)
        zk = zt + (z2 - zt) * (s_bot - yk) / (s_bot - s_top)
        inn.append(caja("armario", (1.0, yk - s_top, zk - zt), ((sx0 + sx1) / 2, (s_top + yk) / 2, zt + (zk - zt) / 2), M.acento))
        # su caja queda 0,6 m por debajo de los peldaños: quien sube tiene radio y no debe rozarla
        col.caja(sx0, s_top, zt, sx1, yk, zk - 0.6)
        # barandilla alrededor del hueco, arriba
        xr = sx1 if lado > 0 else sx0
        inn += J.barandilla(M, (xr, hy0), (xr, hy1), z2, 0.85, 0.8)
        inn += J.barandilla(M, (sx0, hy1), (sx1, hy1), z2, 0.85, 0.8)
        col.caja(xr - 0.04, hy0, z2, xr + 0.04, hy1, z2 + 0.9)
        col.caja(sx0, hy1 - 0.04, z2, sx1, hy1 + 0.04, z2 + 0.9)
    ext += J.tejado(M, 0, 0.4 if pisos == 2 else 0, w / 2 + 0.45, (d - (0.8 if pisos == 2 else 0)) / 2 + 0.6, ztop,
                    min(2.0, d * 0.2), curva=0.22, comba=0.08, grosor=0.12, filas=8, n=14, irimoya=True, f=0.12)

    # --- muebles, según el tipo
    P = math.pi
    # mueble(): ang 0 = de espaldas al muro +Y, pi/2 = al muro -X, -pi/2 = al muro +X
    murr = P / 2 if lado > 0 else -P / 2   # de espaldas al muro de las habitaciones (lado contrario al pasillo)
    xm = rx0 + 0.02 if lado > 0 else rx1 - 0.02
    murp = -P / 2 if lado > 0 else P / 2   # de espaldas al muro del pasillo
    xp = dx1 - 0.02 if lado > 0 else dx0 + 0.02
    if tipo in ("tienda", "posada"):
        # mostrador a lo ancho de la tienda (deja libre el pasillo) y el mercader detrás
        yc = ya + 1.6
        ml = rx1 - rx0 - 0.3
        mcx = (rx0 + rx1) / 2 - lado * 0.15
        o = [caja("mostrador", (ml, 0.6, 0.85), (mcx, yc, ZB + 0.425), M.madera),
             caja("tapa_most", (ml + 0.08, 0.68, 0.05), (mcx, yc, ZB + 0.875), M.laca)]
        inn += _con(col, o)
        for k in range(int(ml / 0.55)):
            x = mcx - ml / 2 + 0.3 + k * 0.55
            g = rg.choice(M.genero)
            if rg.random() < 0.5:
                inn.append(cilindro("cesta", 0.2, 0.16, (x, yc, ZB + 0.98), M.cuerda, 10, r2=0.25))
                inn.append(esfera("genero", 0.16, (x, yc, ZB + 1.08), g, (1, 1, 0.6), 8))
            else:
                inn.append(caja("genero", (0.4, 0.36, rg.uniform(0.12, 0.35)), (x, yc, ZB + 1.0), g))
        col.puntos["mercader"] = [round(mcx, 3), round(yc + 0.75, 3), ZB]
        inn += _con(col, mueble(J.m_estante, M, xp, ya + 1.2, ZB, murp))
        inn += _con(col, mueble(J.m_barriles, M, xp, yb - 0.1, ZB, murp))
        if tipo == "posada":
            inn += _con(col, mueble(J.m_kamado, M, xp, yb - 2.2, ZB, murp))
    elif tipo == "casa":
        inn += _con(col, mueble(J.m_kamado, M, xp, yb - 1.0, ZB, murp))
        inn += _con(col, mueble(J.m_tinaja, M, xp, yb - 2.4, ZB, murp))
        inn += _con(col, mueble(J.m_lena, M, xp, ya + 1.4, ZB, murp))
    else:  # kura: almacén (la escalera va pegada al muro de las habitaciones, así que casi todo al otro lado)
        inn += _con(col, mueble(J.m_fardos, M, xp, yb - 1.2, ZB, murp))
        inn += _con(col, mueble(J.m_estante, M, xp, ya + 1.2, ZB, murp))
        inn += _con(col, mueble(J.m_barriles, M, xm, ya + 1.2, ZB, murr))
        inn += _con(col, mueble(J.m_cofre, M, 0, yb - 0.02, ZB, 0))
    if not kura:  # habitación de abajo: hogar hundido con cojines, lámpara y cómoda
        cx, cy = (rx0 + rx1) / 2 + lado * 0.3, (ytienda + s_top) / 2 + 0.6
        if tipo == "casa" and rx1 - rx0 > 3.0:
            inn += mueble(J.m_irori, M, cx, cy, zt + 0.01)
            for ddx, ddy in ((0, -0.95), (0, 0.95), (-0.95, 0), (0.95, 0)):
                inn.append(caja("zabuton", (0.55, 0.55, 0.08), (cx + ddx, cy + ddy, zt + 0.04), M.tela))
        else:
            inn.append(caja("mesa_baja", (1.0, 0.7, 0.05), (cx, cy, zt + 0.32), M.laca))
            for sx in (-1, 1):
                inn.append(caja("pata_mesa", (0.05, 0.6, 0.3), (cx + sx * 0.42, cy, zt + 0.15), M.laca))
            for ddy in (-0.75, 0.75):
                inn.append(caja("zabuton", (0.55, 0.55, 0.08), (cx, cy + ddy, zt + 0.04), M.tela))
        inn += J.andon(M, xm + lado * 0.3, ytienda + 0.5, zt)
        if pisos == 1:  # con dos pisos la escalera ocupa ese muro
            inn += _con(col, mueble(J.m_tansu, M, xm, yb - 0.9, zt, murr))
    if pisos == 2:  # arriba
        if kura:
            inn += _con(col, mueble(J.m_fardos, M, 0, yb - 0.02, z2, 0))
            inn += _con(col, mueble(J.m_cofre, M, -lado * 1.2, yf2 + G + 0.02, z2, P))
        else:
            ux0, ux1 = (sx1, xb) if lado > 0 else (xa, sx0)  # la parte de arriba que no ocupa la escalera
            inn += J.esteras(M, ux0 + 0.05, yf2 + G + 0.05, ux1 - 0.05, yb - 0.05, z2)
            inn += _con(col, mueble(J.m_tansu, M, ux1 - 0.02 if lado > 0 else ux0 + 0.02, yb - 0.9, z2, -P / 2 if lado > 0 else P / 2))
            if tipo == "posada":
                for k in range(3):
                    inn.append(caja("futon_ext", (0.95, 1.9, 0.1), (ux0 + 0.7 + k * 1.15, yf2 + 1.6, z2 + 0.05), M.blanco))
                    inn.append(cilindro("almohada", 0.08, 0.45, (ux0 + 0.7 + k * 1.15, yf2 + 0.8, z2 + 0.14), M.cuerda, 12, rot=(0, P / 2, 0)))
                inn += mueble(J.m_biombo, M, (ux0 + ux1) / 2, yb - 0.05, z2, 0)
            else:
                inn += _con(col, mueble(J.m_futon, M, (ux0 + ux1) / 2 + 0.3, yb - 0.02, z2, 0))
                inn += mueble(J.m_escritorio, M, (ux0 + ux1) / 2, yf2 + G + 0.02, z2, P)
            inn += J.andon(M, (ux0 + ux1) / 2 - 0.8, yf2 + G + 0.5, z2)
    return ext, inn, col


def cc_chochin(M, x, y, z, r=0.2):
    """Farol de papel colgado (sin luz: el juego pone las suyas)."""
    out = [cilindro("chochin", r, r * 2.1, (x, y, z), M.luz, 12)]
    for dz in (-r * 1.1, r * 1.1):
        out.append(cilindro("aro", r * 0.7, 0.05, (x, y, z + dz), M.metal, 10))
    return out
