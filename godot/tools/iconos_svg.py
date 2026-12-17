# Iconos de objetos con volumen: pieza con luz y sombra, hojas de acero teñidas por el color del objeto, remaches con brillo
# y sombra proyectada. Escribe el diccionario ICO de ui_kit.gd (32x32, $c = color del objeto). Uso: python3 tools/iconos_svg.py scripts/game/ui_kit.gd
import sys, re
K = '#140c06'      # tinta (contorno)
G = '#d6ae5c'      # oro viejo
GD = '#8e6c3c'     # bronce
W = '#7a5232'      # madera
L = '#4a2e1a'      # cuero oscuro
B = '#efe4cc'      # hueso / pergamino
HL = 'stroke="#fff" stroke-opacity=".5"'

def fill(d, c='$c', extra='', steel=0.0):  # pieza con volumen: color, luz arriba a la izquierda, sombra abajo, borde de luz
    st = f'<path d="{d}" fill="#d3d8df" fill-opacity="{steel}"/>' if steel else ''  # acero: el color del objeto solo tiñe
    return (f'<path d="{d}" fill="{c}" stroke="{K}" stroke-width=".9" stroke-opacity=".9" stroke-linejoin="round" {extra}/>' + st +
            f'<path d="{d}" fill="url(#sh)"/>'
            f'<path d="{d}" fill="none" stroke="url(#rim)" stroke-width=".8" transform="translate(.35 .35)"/>')
def line(d, c, w, cap='round'):  # trazo redondo (mango, cuerda): contorno, color, sombra y reflejo
    return (f'<path d="{d}" fill="none" stroke="{K}" stroke-width="{w + 1.4:.1f}" stroke-linecap="{cap}" stroke-linejoin="round"/>'
            f'<path d="{d}" fill="none" stroke="{c}" stroke-width="{w}" stroke-linecap="{cap}" stroke-linejoin="round"/>'
            f'<path d="{d}" fill="none" stroke="#000" stroke-opacity=".35" stroke-width="{w * .45:.2f}" stroke-linecap="{cap}" transform="translate({w * .22:.2f} {w * .22:.2f})"/>'
            f'<path d="{d}" fill="none" stroke="#fff" stroke-opacity=".45" stroke-width="{w * .3:.2f}" stroke-linecap="{cap}" transform="translate({-w * .2:.2f} {-w * .2:.2f})"/>')
def hl(d, w=1.0, o='.75'):  # filo o reflejo especular
    return (f'<path d="{d}" fill="none" stroke="#fff" stroke-opacity="{float(o) * .35:.2f}" stroke-width="{w * 2.2:.1f}" stroke-linecap="round"/>'
            f'<path d="{d}" fill="none" stroke="#fff" stroke-opacity="{o}" stroke-width="{w * .8:.2f}" stroke-linecap="round"/>')
def dot(x, y, r, c=G):  # remache o pomo: esfera con brillo
    g = 'url(#gd)' if c == G else c
    return (f'<circle cx="{x}" cy="{y}" r="{r}" fill="{g}" stroke="{K}" stroke-width=".8"/>'
            f'<circle cx="{float(x) - float(r) * .35:.2f}" cy="{float(y) - float(r) * .35:.2f}" r="{float(r) * .38:.2f}" fill="#fff" fill-opacity=".8"/>')

I = {}
# ---------- armas ----------
I['sword'] = (fill('M28.6 3.4L27.9 7.3 14.4 20.8 11.2 17.6 24.7 4.1z', steel=0.72) + hl('M26.6 5.4L13.6 18.4', .9)
    + line('M8.6 15.4L16.6 23.4', G, 2.6) + line('M11.9 20.1L6.6 25.4', L, 3) + dot(5.3, 26.7, 2.1))
I['great'] = (fill('M29.4 2.6L28.7 8.6 15.6 21.7 10.3 16.4 23.4 3.3z', steel=0.72) + hl('M27.4 4.6L13 19', 1.1)
    + line('M6.6 14.4L17.6 25.4', G, 3) + line('M11.6 20.4L5 27', L, 3.4) + dot(4, 28, 2.3))
I['katana'] = (fill('M29.2 2.8C25.8 9.6 19.8 15.6 13.4 20.1L11.9 18.6C17.5 13.6 23.2 7.9 29.2 2.8z', steel=0.75) + hl('M27 5.6C23 10.4 18.4 14.8 13.4 18.6', .8)
    + f'<ellipse cx="12" cy="20" rx="3.4" ry="1.6" transform="rotate(45 12 20)" fill="{G}" stroke="{K}" stroke-width="1"/>'
    + line('M10.6 21.4L4.8 27.2', '#2a1d14', 3) + f'<path d="M9.6 22.4l-.9.9M8 24l-.9.9M6.4 25.6l-.9.9" stroke="{B}" stroke-width="1"/>')
def dagger(dx, dy):
    t = lambda x, y: f'{x + dx:.1f} {y + dy:.1f}'
    return (fill(f'M{t(20.6, 3.4)}L{t(19.9, 7.1)} {t(13.6, 13.4)} {t(10.6, 10.4)} {t(16.9, 4.1)}z', steel=0.72) + hl(f'M{t(18.8, 5.2)}L{t(12.4, 11.6)}', .8)
        + line(f'M{t(8.2, 10.4)}L{t(13.6, 15.8)}', G, 2) + line(f'M{t(10.6, 13.4)}L{t(6.8, 17.2)}', L, 2.4) + dot(f'{6 + dx:.1f}', f'{18 + dy:.1f}', 1.5))
I['dagger'] = dagger(0, 0) + dagger(8.4, 9.6)
I['spear'] = (line('M4.6 27.4L21 11', W, 2.4) + fill('M29.4 2.6L27.6 9.8 23.6 12.6 19.4 8.4 22.2 4.4z', steel=0.72) + hl('M27.6 4.4L22 10', .9)
    + line('M19.2 10.8L21.2 12.8', G, 2.4))
I['axe'] = (line('M6.4 29.2L21.6 7.6', W, 2.6) + fill('M17.4 6C21.2 2.4 27.4 2.4 30.2 6.8 26.6 8.2 24.6 11.8 24.4 16.8 21.2 14.6 18.8 10.6 17.4 6z', steel=0.7)
    + hl('M28.4 7.2C26 8.6 24.4 11.4 24 14.4', 1) + line('M17.8 9.8L21.4 12.4', G, 2))
I['bow'] = (line('M10 2.8C21.6 7 23.4 25 10 29.2', '$c', 2.8) + f'<path d="M10 2.8v26.4" stroke="{B}" stroke-width="1"/>'
    + line('M19.6 14.2L20.2 17.8', L, 3.4) + dot(10, 2.8, 1.6) + dot(10, 29.2, 1.6))
I['arrows'] = ''.join(line(f'M{a} {b}L{c} {d}', W, 1.6) + fill(f'M{c + 3.6} {d - 3.6}l-4.6 1 3.6 3.6z', '#c8ccd6')
    + f'<path d="M{a} {b}l-2.6-.6M{a} {b}l.6 2.6M{a + 1.6} {b - 1.6}l-2.6-.6M{a + 1.6} {b - 1.6}l.6 2.6" stroke="$c" stroke-width="1.8" stroke-linecap="round"/>'
    for a, b, c, d in [(6, 27.5, 22.6, 10.9), (10.5, 29, 26, 13.5), (3.5, 23, 19, 7.5)])
I['staff'] = (f'<circle cx="23.2" cy="8.4" r="7.4" fill="$c" fill-opacity=".22"/>' + line('M6 29.4L19.6 12.6', W, 2.8)
    + f'<circle cx="23.2" cy="8.4" r="4.6" fill="$c" stroke="{K}" stroke-width="1.2"/><circle cx="21.6" cy="6.8" r="1.6" fill="#fff" fill-opacity=".8"/>'
    + line('M19.4 12.2C17.4 8.6 18.4 4.6 21.6 2.8M19.8 12.8C23.4 14.4 27.4 13.4 29.2 10.2', G, 1.3) + dot(19.6, 12.6, 1.6))
I['flail'] = (line('M4.6 28.6L11.6 21.6', W, 2.6) + line('M11.6 21.6L14.6 18.6', G, 2)
    + ''.join(f'<circle cx="{x}" cy="{y}" r="1.1" fill="none" stroke="#c8ccd6" stroke-width="1"/>' for x, y in [(15.6, 16.8), (16.8, 15), (18, 13.4)])
    + ''.join(line(f'M{22 + 4.6 * cx:.1f} {11 + 4.6 * cy:.1f}L{22 + 8.2 * cx:.1f} {11 + 8.2 * cy:.1f}', '#c8ccd6', 1.6) for cx, cy in [(1, 0), (-1, 0), (0, 1), (0, -1), (.71, .71), (-.71, -.71), (.71, -.71), (-.71, .71)])
    + f'<circle cx="22" cy="11" r="5.4" fill="$c" stroke="{K}" stroke-width="1.3"/>' + hl('M19.4 9.2a3.6 3.6 0 0 1 3-2', 1.2))
# ---------- armadura ----------
I['armor'] = (fill('M10 4l6 3.2L22 4l6.6 4.4-2.8 5.6v14.4H10.2V14l-2.8-5.6z', steel=0.4) + f'<path d="M10 4l6 3.2L22 4" fill="none" stroke="{G}" stroke-width="1.6"/>'
    + hl('M16 8.6v8') + f'<path d="M10.2 20h15.6" stroke="{K}" stroke-opacity=".55" stroke-width="1.2"/>' + line('M10.4 23.4h15.2', G, 1.6)
    + dot(13, 12, 1) + dot(19, 12, 1))
I['helm'] = (fill('M6.6 18.4C6.6 9.6 10.6 4.4 16 4.4s9.4 5.2 9.4 14v7.4l-4.4 2v-7.2h-3V28h-4v-7.4h-3v7.2l-4.4-2z', steel=0.5)
    + f'<path d="M8.4 15.4h6l1.6 2 1.6-2h6" fill="none" stroke="{K}" stroke-width="2.2" stroke-linejoin="round"/>'
    + line('M16 4.4V2.2', G, 1.8) + hl('M11.4 7.6c1.4-1.4 3-2 4.6-2', 1.1) + f'<path d="M6.8 13h18.4" stroke="{G}" stroke-width="1.4"/>')
I['pauldron'] = (fill('M4.6 22.4C4.6 12.8 9.6 6.2 16 6.2s11.4 6.6 11.4 16.2z', steel=0.5)
    + f'<path d="M8.4 22.4c0-5.2 3.4-9.8 7.6-9.8s7.6 4.6 7.6 9.8M12 22.4c0-2.8 1.8-5.4 4-5.4s4 2.6 4 5.4" fill="none" stroke="{K}" stroke-opacity=".55" stroke-width="1.2"/>'
    + line('M4.6 23.4h22.8', G, 2) + hl('M8.4 13.4c1.8-3 4.6-4.8 7.6-4.8', 1.1) + dot(16, 8.4, 1.1) + dot(7, 21, 1) + dot(25, 21, 1))
I['gauntlet'] = (fill('M8.6 21.4V12.2a2 2 0 0 1 4 0V8.6a2 2 0 0 1 4 0V7.8a2 2 0 0 1 4 0V10a2 2 0 0 1 4 0v7.2l2.4-2.2a2 2 0 0 1 2.8 2.8L22.2 22.4H8.6z', steel=0.5)
    + fill('M8.4 22.2h13.8V29H8.4z') + line('M8.6 22.6h13.4', G, 1.6)
    + f'<path d="M12.6 14v3M16.6 12.8v4.2M20.6 13.4v3.6" stroke="{K}" stroke-opacity=".5" stroke-width="1.1"/>' + hl('M10.4 12.4v6', .9))
I['bracer'] = (fill('M8.6 4.6h14.8l-2.2 22.8H10.8z', steel=0.4) + line('M9.4 10.4h13.2M10.4 21.4h11.2', L, 2.2)
    + hl('M16 6v19', 1) + dot(12.4, 10.4, 1) + dot(19.6, 10.4, 1) + dot(13, 21.4, 1) + dot(19, 21.4, 1))
I['cuisse'] = (fill('M8.6 3.2h14.8l-2.2 18.2H10.8z', steel=0.5) + fill('M16 20.2c3.8 0 6.6 2 6.6 4.6S19.8 29.4 16 29.4s-6.6-2-6.6-4.6 2.8-4.6 6.6-4.6z')
    + f'<circle cx="16" cy="24.8" r="2.2" fill="{G}" stroke="{K}" stroke-width="1"/>' + line('M8.8 6.8h14.4', G, 1.6) + f'<path d="M10 13.6h12" stroke="{K}" stroke-opacity=".45" stroke-width="1.1"/>' + hl('M12.6 8.6v10', 1))
I['greaves'] = (fill('M10.2 4.4h11.6v4.2l-1.4 15.4 2.6 4.2H9l2.6-4.2-1.4-15.4z', steel=0.5) + fill('M11 4.4c0-1.4 2.2-2.2 5-2.2s5 .8 5 2.2v3H11z')
    + hl('M16 9.4V24', 1.1) + line('M10.6 14h10.8', G, 1.4) + dot(16, 5.2, 1.1))
I['boots'] = (fill('M9 3.4h9.6v14.4l8.2 3.6c1.2.5 2 1.6 2 2.8V28H6.6l1.4-7z') + fill('M6.4 25.8h22.6V29H6.4z', '#3a2414')
    + line('M8.8 7.6h10', G, 1.8) + f'<path d="M10.6 11.4l6 0M10.6 14.6l6 0" stroke="{K}" stroke-opacity=".5" stroke-width="1.1"/>' + hl('M10.4 9v10', .9))
# ---------- comida y consumibles ----------
I['meat'] = (fill('M10.6 20.6C6 16 7.6 8.6 13.6 6c5.6-2.4 11.6.8 12.6 6.6 1 5.6-4 10.2-9.6 10-2.2 0-4.4-.8-6-2z')
    + hl('M14 9.4c2.6-1.4 6-1.2 8 .6', 1.4, '.45') + f'<path d="M17.2 14.4c1.6 1.2 3.6 1.2 5.2.2" fill="none" stroke="{K}" stroke-opacity=".35" stroke-width="1.2"/>'
    + line('M11.6 19.6L6.6 24.6', B, 3) + dot(4.6, 24.4, 1.9, B) + dot(6.8, 26.6, 1.9, B))
I['berry'] = (fill('M16.4 8.4c2-3.8 6-5 9.2-4-1 3.2-4.4 5.2-9.2 4z', '#5aa04a') + ''.join(f'<circle cx="{x}" cy="{y}" r="{r}" fill="$c" stroke="{K}" stroke-width="1.2"/><circle cx="{x - 1.6}" cy="{y - 1.6}" r="1.3" fill="#fff" fill-opacity=".7"/>'
    for x, y, r in [(16, 13.4, 5), (10.8, 19.6, 5.4), (21.2, 20.4, 5.4), (15.8, 25, 4.2)]))
I['flask'] = (f'<rect x="12.6" y="2.2" width="6.8" height="3.4" rx="1" fill="#8a5a32" stroke="{K}" stroke-width="1"/>'
    + f'<path d="M13.4 5.4h5.2v6.2c4.6 1.4 7.8 5.4 7.8 10.2 0 5.6-4.4 7.6-10.4 7.6S5.6 27.4 5.6 21.8c0-4.8 3.2-8.8 7.8-10.2z" fill="{K}" stroke="{K}" stroke-width="2.4" stroke-linejoin="round"/>'
    + '<path d="M13.4 5.4h5.2v6.2c4.6 1.4 7.8 5.4 7.8 10.2 0 5.6-4.4 7.6-10.4 7.6S5.6 27.4 5.6 21.8c0-4.8 3.2-8.8 7.8-10.2z" fill="#cfe6ef" fill-opacity=".2"/>'
    + '<path d="M6.6 19.4h18.8c.6.8 1 1.6 1 2.4 0 4.8-4 6.6-10.4 6.6S5.6 26.6 5.6 21.8c0-.8.4-1.6 1-2.4z" fill="$c"/>'
    + '<path d="M6.6 19.4h18.8" stroke="#fff" stroke-opacity=".45" stroke-width="1"/><circle cx="12.4" cy="23.4" r="1.2" fill="#fff" fill-opacity=".6"/><circle cx="18.8" cy="25" r=".9" fill="#fff" fill-opacity=".5"/>'
    + hl('M9 16.4c.8-1.4 2-2.4 3.4-3', 1.4, '.6') + f'<path d="M13 5.4h6" stroke="{G}" stroke-width="1.6"/>')
I['drop'] = fill('M16 3.6c5 7 9.2 12 9.2 17.2a9.2 9.2 0 0 1-18.4 0C6.8 15.6 11 10.6 16 3.6z') + hl('M11 20c0 2.6 1.6 4.6 3.8 5.2', 1.6, '.6')
I['scroll'] = (fill('M8 6.4h16v19.4H8z', '#e8dcc0') + fill('M5.6 4h20.8v4H5.6z', '#c8b088') + fill('M5.6 24h20.8v4H5.6z', '#c8b088')
    + f'<path d="M10.6 11h10.8M10.6 14.2h10.8M10.6 17.4h6.6" stroke="#8a7452" stroke-width="1.2"/>' + f'<circle cx="21" cy="20.6" r="3.2" fill="$c" stroke="{K}" stroke-width="1.1"/><path d="M21 18.8v3.6M19.2 20.6h3.6" stroke="{K}" stroke-opacity=".5" stroke-width="1"/>')
I['tome'] = (fill('M7.4 4.4h16.4a2 2 0 0 1 2 2v19.6H9.4a2 2 0 0 0-2 2z') + fill('M7.4 28V6.4a2 2 0 0 1 2-2', '$c') + fill('M9.4 26h16.4v2.6H9.4a1.3 1.3 0 0 1 0-2.6z', B)
    + f'<path d="M16.6 9.6l1.4 4 4 1.4-4 1.4-1.4 4-1.4-4-4-1.4 4-1.4z" fill="{G}" stroke="{K}" stroke-width=".8"/>'
    + ''.join(f'<path d="M{x} {y}l{2.6 * sx} 0 0 {2.6 * sy}" fill="none" stroke="{G}" stroke-width="1.6"/>' for x, y, sx, sy in [(23.2, 6.4, -1, 1), (23.2, 24, -1, -1)])
    + line('M25.8 14.4h-3', G, 1.8))
I['core'] = (f'<circle cx="16" cy="16" r="11.6" fill="$c" fill-opacity=".18"/>' + f'<circle cx="16" cy="16" r="9.6" fill="none" stroke="{K}" stroke-width="3"/><circle cx="16" cy="16" r="9.6" fill="none" stroke="{G}" stroke-width="1.6"/>'
    + fill('M16 7.4l4.4 8.6L16 24.6 11.6 16z') + hl('M16 8.6l-2.6 7.4', .9) + ''.join(dot(16 + 9.6 * x, 16 + 9.6 * y, 1.4) for x, y in [(1, 0), (-1, 0), (0, 1), (0, -1)]))
I['coin'] = (fill('M5 21.6c0-2 4.9-3.6 11-3.6s11 1.6 11 3.6v3c0 2-4.9 3.6-11 3.6S5 26.6 5 24.6z', G) + fill('M5 15.6c0-2 4.9-3.6 11-3.6s11 1.6 11 3.6v3c0 2-4.9 3.6-11 3.6S5 20.6 5 18.6z', G)
    + f'<ellipse cx="16" cy="15.6" rx="11" ry="3.6" fill="#f3d27e" stroke="{K}" stroke-width="1.2"/>'
    + fill('M9.6 9.6a6.4 6.4 0 1 0 12.8 0 6.4 6.4 0 1 0-12.8 0z', '#f3d27e') + f'<path d="M16 5.6l1.1 2.6 2.8.3-2.1 1.9.6 2.8-2.4-1.5-2.4 1.5.6-2.8-2.1-1.9 2.8-.3z" fill="{GD}"/>')
I['map'] = (fill('M4.4 8.4l7.2-2.6 8.8 2.6 7.2-2.6v18.4l-7.2 2.6-8.8-2.6-7.2 2.6z', '#e8d4a0') + f'<path d="M11.6 5.8v18.4M20.4 8.4v18.4" stroke="#a88a5a" stroke-width="1"/>'
    + f'<path d="M7.6 19.6c2-1.2 3.4-4 6-4s3.4 2.6 6.4 1.2" fill="none" stroke="#8a5a32" stroke-width="1.4" stroke-dasharray=".1 2.6" stroke-linecap="round"/>'
    + line('M21.6 10.6l3.4 3.4M25 10.6l-3.4 3.4', '#c0202a', 1.8))
# ---------- materiales ----------
I['log'] = (fill('M5 10.2h19.6a6 6 0 0 1 0 12H5a6 6 0 0 1 0-12z') + f'<ellipse cx="24.6" cy="16.2" rx="3.6" ry="6" fill="#e8c890" stroke="{K}" stroke-width="1.2"/>'
    + f'<ellipse cx="24.6" cy="16.2" rx="1.6" ry="2.8" fill="none" stroke="#a87a4a" stroke-width="1"/><path d="M8 14h11M9.4 18.4h9" stroke="{K}" stroke-opacity=".4" stroke-width="1.1"/>')
I['rock'] = fill('M4 25.4l5-11.4 7-6 9.4 3 2.8 14.4z') + f'<path d="M9 14l7 3 9.4-6M16 17v8.4" fill="none" stroke="{K}" stroke-opacity=".45" stroke-width="1.1"/>' + hl('M10 13l6-4.6', 1.2)
I['gem'] = (fill('M16 3l10.4 10L16 29 5.6 13z') + f'<path d="M5.6 13h20.8M16 3l-4 10 4 16 4-16z" fill="none" stroke="{K}" stroke-opacity=".4" stroke-width="1"/>'
    + '<path d="M16 3l10.4 10H20z" fill="#fff" fill-opacity=".35"/>' + hl('M9 12.4l3.4-4', .9, '.7'))
I['orb'] = (f'<circle cx="16" cy="16.6" r="12.4" fill="$c" fill-opacity=".2"/><circle cx="16" cy="16.6" r="9.6" fill="$c" stroke="{K}" stroke-width="1.3"/>'
    + '<path d="M11 17.6c0-3.6 3-6 6-5.4 2.6.6 3.4 3.4 1.6 4.8-1.4 1-3.2.2-3-1.2" fill="none" stroke="#fff" stroke-opacity=".7" stroke-width="1.4" stroke-linecap="round"/>'
    + '<circle cx="12.4" cy="12.6" r="2" fill="#fff" fill-opacity=".75"/>')
I['fang'] = fill('M9 5c7 0 14 1 14 3.4C22 17 18 24 13.4 28.4 12 20 9 13 9 5z', B) + f'<path d="M9 5c4 .2 8 .8 14 3.4" stroke="$c" stroke-width="2.2" fill="none"/>' + hl('M11.4 9c1 6 2.4 11 3 15.6', 1)
I['hide'] = (fill('M8 5l4 3h8l4-3 2.6 7-3 4 3 10.4-6.6-2H12l-6.6 2 3-10.4-3-4z') + f'<path d="M12 12c3 2 5 2 8 0M11 19c3 2 7 2 10 0" stroke="{K}" stroke-opacity=".4" fill="none" stroke-width="1.2"/>'
    + f'<path d="M16 9v14" stroke="{K}" stroke-opacity=".3" stroke-width="1" stroke-dasharray="1.4 1.4"/>')
I['ingot'] = (fill('M3 22.6l5.6-9.6h14.8L29 22.6z', steel=0.35) + fill('M3 22.6h26v3.4H3z', '$c', 'fill-opacity=".7"') + '<path d="M8.6 13h14.8l-2 3.4H10.6z" fill="#fff" fill-opacity=".4"/>')
I['spool'] = (fill('M8 4.6h16v3.2H8z', W) + fill('M8 24.2h16v3.2H8z', W) + fill('M10 7.8h12v16.4H10z')
    + f'<path d="M10 11h12M10 14.2h12M10 17.4h12M10 20.6h12" stroke="{K}" stroke-opacity=".3" stroke-width="1"/>' + line('M22 18c3 1 4.6 3.4 4.4 7', '$c', 1.2))
I['shell'] = (fill('M5 22.4c0-9 5-15 11-15s11 6 11 15z') + f'<path d="M9.4 22.4c0-6 3-11 6.6-11s6.6 5 6.6 11M16 7.4v15" stroke="{K}" stroke-opacity=".45" fill="none" stroke-width="1.2"/>'
    + fill('M4 22.4h24v3H4z', GD))
I['feather'] = (fill('M26.4 3C15.4 5 8.2 13 7.2 24l3.4-1.6C13.2 14 18.2 9 26.4 3z') + '<path d="M26.4 3c-1 9-6 15-15.6 19.4" fill="#fff" fill-opacity=".25"/>'
    + line('M5.2 28.8L24.8 4.4', B, 1))
I['spark'] = (f'<circle cx="16" cy="16" r="11" fill="$c" fill-opacity=".2"/>' + fill('M16 2.6l3.2 9.2 9.2 4.2-9.2 4.2-3.2 9.2-3.2-9.2L3.6 16l9.2-4.2z')
    + '<circle cx="16" cy="16" r="3" fill="#fff" fill-opacity=".85"/>')

DEFS = ('<defs><linearGradient id="sh" x1="0" y1="0" x2="1" y2="1">'
    '<stop offset="0" stop-color="#fff" stop-opacity=".5"/><stop offset=".38" stop-color="#fff" stop-opacity=".06"/>'
    '<stop offset=".6" stop-color="#000" stop-opacity=".08"/><stop offset="1" stop-color="#000" stop-opacity=".6"/></linearGradient>'
    '<linearGradient id="rim" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#fff" stop-opacity=".55"/><stop offset=".5" stop-color="#fff" stop-opacity="0"/></linearGradient>'
    '<radialGradient id="gd" cx=".35" cy=".3" r=".75"><stop offset="0" stop-color="#fff4c8"/><stop offset=".45" stop-color="#d9b062"/><stop offset="1" stop-color="#5e4018"/></radialGradient></defs>')
_col = re.compile(r'(fill|stroke)="(?!none)[^"]*"')
def realistic(v):
    if v.startswith(DEFS):  # ya envuelto (pasada anterior): se quita la envoltura y se vuelve a hacer
        v = v[len(DEFS):]
        v = v[v.index('</g>') + 4:]
    if 'url(#sh)' not in v:  # formas antiguas sin fill(): sombreado sobre cada trazo relleno
        v = re.sub(r'<path d="([^"]*)"(?![^>]*fill="none")([^>]*)/>', lambda m: m.group(0) + '<path d="' + m.group(1) + '" fill="url(#sh)"/>', v)
    v2 = re.sub(r'<(circle|path|ellipse|rect)[^>]*(fill|stroke)-opacity="\.[0-4][^"]*"[^>]*/>', '', v)  # sin halos ni velos en la sombra
    shadow = _col.sub(lambda m: m.group(1) + '="#000"', v2)  # silueta negra desplazada: sombra en el fondo de la casilla
    shadow = re.sub(r'(fill|stroke)-opacity="[^"]*"', '', shadow)
    return DEFS + '<g opacity=".42" transform="translate(1 1.4)">' + shadow + '</g>' + v

src = open(sys.argv[1]).read()
a = src.index('const ICO := {')
b = src.index('\n}\n', a)
old = dict(re.findall(r'\t"(\w+)": \'(.*?)\',\n', src[a:b + 3]))
for k, v in old.items():
    I.setdefault(k, v)  # las formas que no se rehacen (fire, plank, anvil, heart, paw) se conservan
body = 'const ICO := {\n' + ''.join("\t\"%s\": '%s',\n" % (k, realistic(v)) for k, v in I.items()) + '}'
src = src[:a] + body + src[b + 2:]
open(sys.argv[1], 'w').write(src)
print(len(I), 'formas')
