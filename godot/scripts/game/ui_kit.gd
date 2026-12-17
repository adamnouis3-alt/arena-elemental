## Iconos de objetos «crónica» (silueta con contorno de tinta, metal con brillo, oro viejo, madera y cuero; generados
## con un guion de dibujo, $c = color del objeto) + ISH objeto→forma (de mundo.html 1719-1721, ampliado), rasterised with Image.load_svg_from_string; plus small
## Control/StyleBox helpers shared by the ui_* scripts.
extends RefCounted

const Ref := preload("res://scripts/data/ref_data.gd")

const ICO := {
	"sword": '<path d="M28.6 3.4L27.9 7.3 14.4 20.8 11.2 17.6 24.7 4.1z" fill="$c" stroke="#140c06" stroke-width="1.3" stroke-linejoin="round" /><path d="M26.6 5.4L13.6 18.4" fill="none" stroke="#fff" stroke-opacity=".5" stroke-width="0.9" stroke-linecap="round"/><path d="M8.6 15.4L16.6 23.4" fill="none" stroke="#140c06" stroke-width="4.4" stroke-linecap="round" stroke-linejoin="round"/><path d="M8.6 15.4L16.6 23.4" fill="none" stroke="#d6ae5c" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"/><path d="M11.9 20.1L6.6 25.4" fill="none" stroke="#140c06" stroke-width="4.8" stroke-linecap="round" stroke-linejoin="round"/><path d="M11.9 20.1L6.6 25.4" fill="none" stroke="#4a2e1a" stroke-width="3" stroke-linecap="round" stroke-linejoin="round"/><circle cx="5.3" cy="26.7" r="2.1" fill="#d6ae5c" stroke="#140c06" stroke-width="1"/>',
	"great": '<path d="M29.4 2.6L28.7 8.6 15.6 21.7 10.3 16.4 23.4 3.3z" fill="$c" stroke="#140c06" stroke-width="1.3" stroke-linejoin="round" /><path d="M27.4 4.6L13 19" fill="none" stroke="#fff" stroke-opacity=".5" stroke-width="1.1" stroke-linecap="round"/><path d="M6.6 14.4L17.6 25.4" fill="none" stroke="#140c06" stroke-width="4.8" stroke-linecap="round" stroke-linejoin="round"/><path d="M6.6 14.4L17.6 25.4" fill="none" stroke="#d6ae5c" stroke-width="3" stroke-linecap="round" stroke-linejoin="round"/><path d="M11.6 20.4L5 27" fill="none" stroke="#140c06" stroke-width="5.2" stroke-linecap="round" stroke-linejoin="round"/><path d="M11.6 20.4L5 27" fill="none" stroke="#4a2e1a" stroke-width="3.4" stroke-linecap="round" stroke-linejoin="round"/><circle cx="4" cy="28" r="2.3" fill="#d6ae5c" stroke="#140c06" stroke-width="1"/>',
	"katana": '<path d="M29.2 2.8C25.8 9.6 19.8 15.6 13.4 20.1L11.9 18.6C17.5 13.6 23.2 7.9 29.2 2.8z" fill="$c" stroke="#140c06" stroke-width="1.3" stroke-linejoin="round" /><path d="M27 5.6C23 10.4 18.4 14.8 13.4 18.6" fill="none" stroke="#fff" stroke-opacity=".5" stroke-width="0.8" stroke-linecap="round"/><ellipse cx="12" cy="20" rx="3.4" ry="1.6" transform="rotate(45 12 20)" fill="#d6ae5c" stroke="#140c06" stroke-width="1"/><path d="M10.6 21.4L4.8 27.2" fill="none" stroke="#140c06" stroke-width="4.8" stroke-linecap="round" stroke-linejoin="round"/><path d="M10.6 21.4L4.8 27.2" fill="none" stroke="#2a1d14" stroke-width="3" stroke-linecap="round" stroke-linejoin="round"/><path d="M9.6 22.4l-.9.9M8 24l-.9.9M6.4 25.6l-.9.9" stroke="#efe4cc" stroke-width="1"/>',
	"dagger": '<path d="M20.6 3.4L19.9 7.1 13.6 13.4 10.6 10.4 16.9 4.1z" fill="$c" stroke="#140c06" stroke-width="1.3" stroke-linejoin="round" /><path d="M18.8 5.2L12.4 11.6" fill="none" stroke="#fff" stroke-opacity=".5" stroke-width="0.8" stroke-linecap="round"/><path d="M8.2 10.4L13.6 15.8" fill="none" stroke="#140c06" stroke-width="3.8" stroke-linecap="round" stroke-linejoin="round"/><path d="M8.2 10.4L13.6 15.8" fill="none" stroke="#d6ae5c" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/><path d="M10.6 13.4L6.8 17.2" fill="none" stroke="#140c06" stroke-width="4.2" stroke-linecap="round" stroke-linejoin="round"/><path d="M10.6 13.4L6.8 17.2" fill="none" stroke="#4a2e1a" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"/><circle cx="6.0" cy="18.0" r="1.5" fill="#d6ae5c" stroke="#140c06" stroke-width="1"/><path d="M29.0 13.0L28.3 16.7 22.0 23.0 19.0 20.0 25.3 13.7z" fill="$c" stroke="#140c06" stroke-width="1.3" stroke-linejoin="round" /><path d="M27.2 14.8L20.8 21.2" fill="none" stroke="#fff" stroke-opacity=".5" stroke-width="0.8" stroke-linecap="round"/><path d="M16.6 20.0L22.0 25.4" fill="none" stroke="#140c06" stroke-width="3.8" stroke-linecap="round" stroke-linejoin="round"/><path d="M16.6 20.0L22.0 25.4" fill="none" stroke="#d6ae5c" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/><path d="M19.0 23.0L15.2 26.8" fill="none" stroke="#140c06" stroke-width="4.2" stroke-linecap="round" stroke-linejoin="round"/><path d="M19.0 23.0L15.2 26.8" fill="none" stroke="#4a2e1a" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"/><circle cx="14.4" cy="27.6" r="1.5" fill="#d6ae5c" stroke="#140c06" stroke-width="1"/>',
	"spear": '<path d="M4.6 27.4L21 11" fill="none" stroke="#140c06" stroke-width="4.2" stroke-linecap="round" stroke-linejoin="round"/><path d="M4.6 27.4L21 11" fill="none" stroke="#7a5232" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"/><path d="M29.4 2.6L27.6 9.8 23.6 12.6 19.4 8.4 22.2 4.4z" fill="$c" stroke="#140c06" stroke-width="1.3" stroke-linejoin="round" /><path d="M27.6 4.4L22 10" fill="none" stroke="#fff" stroke-opacity=".5" stroke-width="0.9" stroke-linecap="round"/><path d="M19.2 10.8L21.2 12.8" fill="none" stroke="#140c06" stroke-width="4.2" stroke-linecap="round" stroke-linejoin="round"/><path d="M19.2 10.8L21.2 12.8" fill="none" stroke="#d6ae5c" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"/>',
	"axe": '<path d="M6.4 29.2L21.6 7.6" fill="none" stroke="#140c06" stroke-width="4.4" stroke-linecap="round" stroke-linejoin="round"/><path d="M6.4 29.2L21.6 7.6" fill="none" stroke="#7a5232" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"/><path d="M17.4 6C21.2 2.4 27.4 2.4 30.2 6.8 26.6 8.2 24.6 11.8 24.4 16.8 21.2 14.6 18.8 10.6 17.4 6z" fill="$c" stroke="#140c06" stroke-width="1.3" stroke-linejoin="round" /><path d="M28.4 7.2C26 8.6 24.4 11.4 24 14.4" fill="none" stroke="#fff" stroke-opacity=".5" stroke-width="1" stroke-linecap="round"/><path d="M17.8 9.8L21.4 12.4" fill="none" stroke="#140c06" stroke-width="3.8" stroke-linecap="round" stroke-linejoin="round"/><path d="M17.8 9.8L21.4 12.4" fill="none" stroke="#d6ae5c" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/>',
	"bow": '<path d="M10 2.8C21.6 7 23.4 25 10 29.2" fill="none" stroke="#140c06" stroke-width="4.6" stroke-linecap="round" stroke-linejoin="round"/><path d="M10 2.8C21.6 7 23.4 25 10 29.2" fill="none" stroke="$c" stroke-width="2.8" stroke-linecap="round" stroke-linejoin="round"/><path d="M10 2.8v26.4" stroke="#efe4cc" stroke-width="1"/><path d="M19.6 14.2L20.2 17.8" fill="none" stroke="#140c06" stroke-width="5.2" stroke-linecap="round" stroke-linejoin="round"/><path d="M19.6 14.2L20.2 17.8" fill="none" stroke="#4a2e1a" stroke-width="3.4" stroke-linecap="round" stroke-linejoin="round"/><circle cx="10" cy="2.8" r="1.6" fill="#d6ae5c" stroke="#140c06" stroke-width="1"/><circle cx="10" cy="29.2" r="1.6" fill="#d6ae5c" stroke="#140c06" stroke-width="1"/>',
	"arrows": '<path d="M6 27.5L22.6 10.9" fill="none" stroke="#140c06" stroke-width="3.4" stroke-linecap="round" stroke-linejoin="round"/><path d="M6 27.5L22.6 10.9" fill="none" stroke="#7a5232" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"/><path d="M26.200000000000003 7.300000000000001l-4.6 1 3.6 3.6z" fill="#c8ccd6" stroke="#140c06" stroke-width="1.3" stroke-linejoin="round" /><path d="M6 27.5l-2.6-.6M6 27.5l.6 2.6M7.6 25.9l-2.6-.6M7.6 25.9l.6 2.6" stroke="$c" stroke-width="1.8" stroke-linecap="round"/><path d="M10.5 29L26 13.5" fill="none" stroke="#140c06" stroke-width="3.4" stroke-linecap="round" stroke-linejoin="round"/><path d="M10.5 29L26 13.5" fill="none" stroke="#7a5232" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"/><path d="M29.6 9.9l-4.6 1 3.6 3.6z" fill="#c8ccd6" stroke="#140c06" stroke-width="1.3" stroke-linejoin="round" /><path d="M10.5 29l-2.6-.6M10.5 29l.6 2.6M12.1 27.4l-2.6-.6M12.1 27.4l.6 2.6" stroke="$c" stroke-width="1.8" stroke-linecap="round"/><path d="M3.5 23L19 7.5" fill="none" stroke="#140c06" stroke-width="3.4" stroke-linecap="round" stroke-linejoin="round"/><path d="M3.5 23L19 7.5" fill="none" stroke="#7a5232" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"/><path d="M22.6 3.9l-4.6 1 3.6 3.6z" fill="#c8ccd6" stroke="#140c06" stroke-width="1.3" stroke-linejoin="round" /><path d="M3.5 23l-2.6-.6M3.5 23l.6 2.6M5.1 21.4l-2.6-.6M5.1 21.4l.6 2.6" stroke="$c" stroke-width="1.8" stroke-linecap="round"/>',
	"staff": '<circle cx="23.2" cy="8.4" r="7.4" fill="$c" fill-opacity=".22"/><path d="M6 29.4L19.6 12.6" fill="none" stroke="#140c06" stroke-width="4.6" stroke-linecap="round" stroke-linejoin="round"/><path d="M6 29.4L19.6 12.6" fill="none" stroke="#7a5232" stroke-width="2.8" stroke-linecap="round" stroke-linejoin="round"/><circle cx="23.2" cy="8.4" r="4.6" fill="$c" stroke="#140c06" stroke-width="1.2"/><circle cx="21.6" cy="6.8" r="1.6" fill="#fff" fill-opacity=".8"/><path d="M19.4 12.2C17.4 8.6 18.4 4.6 21.6 2.8M19.8 12.8C23.4 14.4 27.4 13.4 29.2 10.2" fill="none" stroke="#140c06" stroke-width="3.1" stroke-linecap="round" stroke-linejoin="round"/><path d="M19.4 12.2C17.4 8.6 18.4 4.6 21.6 2.8M19.8 12.8C23.4 14.4 27.4 13.4 29.2 10.2" fill="none" stroke="#d6ae5c" stroke-width="1.3" stroke-linecap="round" stroke-linejoin="round"/><circle cx="19.6" cy="12.6" r="1.6" fill="#d6ae5c" stroke="#140c06" stroke-width="1"/>',
	"flail": '<path d="M4.6 28.6L11.6 21.6" fill="none" stroke="#140c06" stroke-width="4.4" stroke-linecap="round" stroke-linejoin="round"/><path d="M4.6 28.6L11.6 21.6" fill="none" stroke="#7a5232" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"/><path d="M11.6 21.6L14.6 18.6" fill="none" stroke="#140c06" stroke-width="3.8" stroke-linecap="round" stroke-linejoin="round"/><path d="M11.6 21.6L14.6 18.6" fill="none" stroke="#d6ae5c" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/><circle cx="15.6" cy="16.8" r="1.1" fill="none" stroke="#c8ccd6" stroke-width="1"/><circle cx="16.8" cy="15" r="1.1" fill="none" stroke="#c8ccd6" stroke-width="1"/><circle cx="18" cy="13.4" r="1.1" fill="none" stroke="#c8ccd6" stroke-width="1"/><path d="M26.6 11.0L30.2 11.0" fill="none" stroke="#140c06" stroke-width="3.4" stroke-linecap="round" stroke-linejoin="round"/><path d="M26.6 11.0L30.2 11.0" fill="none" stroke="#c8ccd6" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"/><path d="M17.4 11.0L13.8 11.0" fill="none" stroke="#140c06" stroke-width="3.4" stroke-linecap="round" stroke-linejoin="round"/><path d="M17.4 11.0L13.8 11.0" fill="none" stroke="#c8ccd6" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"/><path d="M22.0 15.6L22.0 19.2" fill="none" stroke="#140c06" stroke-width="3.4" stroke-linecap="round" stroke-linejoin="round"/><path d="M22.0 15.6L22.0 19.2" fill="none" stroke="#c8ccd6" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"/><path d="M22.0 6.4L22.0 2.8" fill="none" stroke="#140c06" stroke-width="3.4" stroke-linecap="round" stroke-linejoin="round"/><path d="M22.0 6.4L22.0 2.8" fill="none" stroke="#c8ccd6" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"/><path d="M25.3 14.3L27.8 16.8" fill="none" stroke="#140c06" stroke-width="3.4" stroke-linecap="round" stroke-linejoin="round"/><path d="M25.3 14.3L27.8 16.8" fill="none" stroke="#c8ccd6" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"/><path d="M18.7 7.7L16.2 5.2" fill="none" stroke="#140c06" stroke-width="3.4" stroke-linecap="round" stroke-linejoin="round"/><path d="M18.7 7.7L16.2 5.2" fill="none" stroke="#c8ccd6" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"/><path d="M25.3 7.7L27.8 5.2" fill="none" stroke="#140c06" stroke-width="3.4" stroke-linecap="round" stroke-linejoin="round"/><path d="M25.3 7.7L27.8 5.2" fill="none" stroke="#c8ccd6" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"/><path d="M18.7 14.3L16.2 16.8" fill="none" stroke="#140c06" stroke-width="3.4" stroke-linecap="round" stroke-linejoin="round"/><path d="M18.7 14.3L16.2 16.8" fill="none" stroke="#c8ccd6" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"/><circle cx="22" cy="11" r="5.4" fill="$c" stroke="#140c06" stroke-width="1.3"/><path d="M19.4 9.2a3.6 3.6 0 0 1 3-2" fill="none" stroke="#fff" stroke-opacity=".5" stroke-width="1.2" stroke-linecap="round"/>',
	"armor": '<path d="M10 4l6 3.2L22 4l6.6 4.4-2.8 5.6v14.4H10.2V14l-2.8-5.6z" fill="$c" stroke="#140c06" stroke-width="1.3" stroke-linejoin="round" /><path d="M10 4l6 3.2L22 4" fill="none" stroke="#d6ae5c" stroke-width="1.6"/><path d="M16 8.6v8" fill="none" stroke="#fff" stroke-opacity=".5" stroke-width="1.0" stroke-linecap="round"/><path d="M10.2 20h15.6" stroke="#140c06" stroke-opacity=".55" stroke-width="1.2"/><path d="M10.4 23.4h15.2" fill="none" stroke="#140c06" stroke-width="3.4" stroke-linecap="round" stroke-linejoin="round"/><path d="M10.4 23.4h15.2" fill="none" stroke="#d6ae5c" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"/><circle cx="13" cy="12" r="1" fill="#d6ae5c" stroke="#140c06" stroke-width="1"/><circle cx="19" cy="12" r="1" fill="#d6ae5c" stroke="#140c06" stroke-width="1"/>',
	"helm": '<path d="M6.6 18.4C6.6 9.6 10.6 4.4 16 4.4s9.4 5.2 9.4 14v7.4l-4.4 2v-7.2h-3V28h-4v-7.4h-3v7.2l-4.4-2z" fill="$c" stroke="#140c06" stroke-width="1.3" stroke-linejoin="round" /><path d="M8.4 15.4h6l1.6 2 1.6-2h6" fill="none" stroke="#140c06" stroke-width="2.2" stroke-linejoin="round"/><path d="M16 4.4V2.2" fill="none" stroke="#140c06" stroke-width="3.6" stroke-linecap="round" stroke-linejoin="round"/><path d="M16 4.4V2.2" fill="none" stroke="#d6ae5c" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/><path d="M11.4 7.6c1.4-1.4 3-2 4.6-2" fill="none" stroke="#fff" stroke-opacity=".5" stroke-width="1.1" stroke-linecap="round"/><path d="M6.8 13h18.4" stroke="#d6ae5c" stroke-width="1.4"/>',
	"pauldron": '<path d="M4.6 22.4C4.6 12.8 9.6 6.2 16 6.2s11.4 6.6 11.4 16.2z" fill="$c" stroke="#140c06" stroke-width="1.3" stroke-linejoin="round" /><path d="M8.4 22.4c0-5.2 3.4-9.8 7.6-9.8s7.6 4.6 7.6 9.8M12 22.4c0-2.8 1.8-5.4 4-5.4s4 2.6 4 5.4" fill="none" stroke="#140c06" stroke-opacity=".55" stroke-width="1.2"/><path d="M4.6 23.4h22.8" fill="none" stroke="#140c06" stroke-width="3.8" stroke-linecap="round" stroke-linejoin="round"/><path d="M4.6 23.4h22.8" fill="none" stroke="#d6ae5c" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/><path d="M8.4 13.4c1.8-3 4.6-4.8 7.6-4.8" fill="none" stroke="#fff" stroke-opacity=".5" stroke-width="1.1" stroke-linecap="round"/><circle cx="16" cy="8.4" r="1.1" fill="#d6ae5c" stroke="#140c06" stroke-width="1"/><circle cx="7" cy="21" r="1" fill="#d6ae5c" stroke="#140c06" stroke-width="1"/><circle cx="25" cy="21" r="1" fill="#d6ae5c" stroke="#140c06" stroke-width="1"/>',
	"gauntlet": '<path d="M8.6 21.4V12.2a2 2 0 0 1 4 0V8.6a2 2 0 0 1 4 0V7.8a2 2 0 0 1 4 0V10a2 2 0 0 1 4 0v7.2l2.4-2.2a2 2 0 0 1 2.8 2.8L22.2 22.4H8.6z" fill="$c" stroke="#140c06" stroke-width="1.3" stroke-linejoin="round" /><path d="M8.4 22.2h13.8V29H8.4z" fill="$c" stroke="#140c06" stroke-width="1.3" stroke-linejoin="round" /><path d="M8.6 22.6h13.4" fill="none" stroke="#140c06" stroke-width="3.4" stroke-linecap="round" stroke-linejoin="round"/><path d="M8.6 22.6h13.4" fill="none" stroke="#d6ae5c" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"/><path d="M12.6 14v3M16.6 12.8v4.2M20.6 13.4v3.6" stroke="#140c06" stroke-opacity=".5" stroke-width="1.1"/><path d="M10.4 12.4v6" fill="none" stroke="#fff" stroke-opacity=".5" stroke-width="0.9" stroke-linecap="round"/>',
	"bracer": '<path d="M8.6 4.6h14.8l-2.2 22.8H10.8z" fill="$c" stroke="#140c06" stroke-width="1.3" stroke-linejoin="round" /><path d="M9.4 10.4h13.2M10.4 21.4h11.2" fill="none" stroke="#140c06" stroke-width="4.0" stroke-linecap="round" stroke-linejoin="round"/><path d="M9.4 10.4h13.2M10.4 21.4h11.2" fill="none" stroke="#4a2e1a" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/><path d="M16 6v19" fill="none" stroke="#fff" stroke-opacity=".5" stroke-width="1" stroke-linecap="round"/><circle cx="12.4" cy="10.4" r="1" fill="#d6ae5c" stroke="#140c06" stroke-width="1"/><circle cx="19.6" cy="10.4" r="1" fill="#d6ae5c" stroke="#140c06" stroke-width="1"/><circle cx="13" cy="21.4" r="1" fill="#d6ae5c" stroke="#140c06" stroke-width="1"/><circle cx="19" cy="21.4" r="1" fill="#d6ae5c" stroke="#140c06" stroke-width="1"/>',
	"cuisse": '<path d="M8.6 3.2h14.8l-2.2 18.2H10.8z" fill="$c" stroke="#140c06" stroke-width="1.3" stroke-linejoin="round" /><path d="M16 20.2c3.8 0 6.6 2 6.6 4.6S19.8 29.4 16 29.4s-6.6-2-6.6-4.6 2.8-4.6 6.6-4.6z" fill="$c" stroke="#140c06" stroke-width="1.3" stroke-linejoin="round" /><circle cx="16" cy="24.8" r="2.2" fill="#d6ae5c" stroke="#140c06" stroke-width="1"/><path d="M8.8 6.8h14.4" fill="none" stroke="#140c06" stroke-width="3.4" stroke-linecap="round" stroke-linejoin="round"/><path d="M8.8 6.8h14.4" fill="none" stroke="#d6ae5c" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"/><path d="M10 13.6h12" stroke="#140c06" stroke-opacity=".45" stroke-width="1.1"/><path d="M12.6 8.6v10" fill="none" stroke="#fff" stroke-opacity=".5" stroke-width="1" stroke-linecap="round"/>',
	"greaves": '<path d="M10.2 4.4h11.6v4.2l-1.4 15.4 2.6 4.2H9l2.6-4.2-1.4-15.4z" fill="$c" stroke="#140c06" stroke-width="1.3" stroke-linejoin="round" /><path d="M11 4.4c0-1.4 2.2-2.2 5-2.2s5 .8 5 2.2v3H11z" fill="$c" stroke="#140c06" stroke-width="1.3" stroke-linejoin="round" /><path d="M16 9.4V24" fill="none" stroke="#fff" stroke-opacity=".5" stroke-width="1.1" stroke-linecap="round"/><path d="M10.6 14h10.8" fill="none" stroke="#140c06" stroke-width="3.2" stroke-linecap="round" stroke-linejoin="round"/><path d="M10.6 14h10.8" fill="none" stroke="#d6ae5c" stroke-width="1.4" stroke-linecap="round" stroke-linejoin="round"/><circle cx="16" cy="5.2" r="1.1" fill="#d6ae5c" stroke="#140c06" stroke-width="1"/>',
	"boots": '<path d="M9 3.4h9.6v14.4l8.2 3.6c1.2.5 2 1.6 2 2.8V28H6.6l1.4-7z" fill="$c" stroke="#140c06" stroke-width="1.3" stroke-linejoin="round" /><path d="M6.4 25.8h22.6V29H6.4z" fill="#3a2414" stroke="#140c06" stroke-width="1.3" stroke-linejoin="round" /><path d="M8.8 7.6h10" fill="none" stroke="#140c06" stroke-width="3.6" stroke-linecap="round" stroke-linejoin="round"/><path d="M8.8 7.6h10" fill="none" stroke="#d6ae5c" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/><path d="M10.6 11.4l6 0M10.6 14.6l6 0" stroke="#140c06" stroke-opacity=".5" stroke-width="1.1"/><path d="M10.4 9v10" fill="none" stroke="#fff" stroke-opacity=".5" stroke-width="0.9" stroke-linecap="round"/>',
	"meat": '<path d="M10.6 20.6C6 16 7.6 8.6 13.6 6c5.6-2.4 11.6.8 12.6 6.6 1 5.6-4 10.2-9.6 10-2.2 0-4.4-.8-6-2z" fill="$c" stroke="#140c06" stroke-width="1.3" stroke-linejoin="round" /><path d="M14 9.4c2.6-1.4 6-1.2 8 .6" fill="none" stroke="#fff" stroke-opacity=".45" stroke-width="1.4" stroke-linecap="round"/><path d="M17.2 14.4c1.6 1.2 3.6 1.2 5.2.2" fill="none" stroke="#140c06" stroke-opacity=".35" stroke-width="1.2"/><path d="M11.6 19.6L6.6 24.6" fill="none" stroke="#140c06" stroke-width="4.8" stroke-linecap="round" stroke-linejoin="round"/><path d="M11.6 19.6L6.6 24.6" fill="none" stroke="#efe4cc" stroke-width="3" stroke-linecap="round" stroke-linejoin="round"/><circle cx="4.6" cy="24.4" r="1.9" fill="#efe4cc" stroke="#140c06" stroke-width="1"/><circle cx="6.8" cy="26.6" r="1.9" fill="#efe4cc" stroke="#140c06" stroke-width="1"/>',
	"berry": '<path d="M16.4 8.4c2-3.8 6-5 9.2-4-1 3.2-4.4 5.2-9.2 4z" fill="#5aa04a" stroke="#140c06" stroke-width="1.3" stroke-linejoin="round" /><circle cx="16" cy="13.4" r="5" fill="$c" stroke="#140c06" stroke-width="1.2"/><circle cx="14.4" cy="11.8" r="1.3" fill="#fff" fill-opacity=".7"/><circle cx="10.8" cy="19.6" r="5.4" fill="$c" stroke="#140c06" stroke-width="1.2"/><circle cx="9.200000000000001" cy="18.0" r="1.3" fill="#fff" fill-opacity=".7"/><circle cx="21.2" cy="20.4" r="5.4" fill="$c" stroke="#140c06" stroke-width="1.2"/><circle cx="19.599999999999998" cy="18.799999999999997" r="1.3" fill="#fff" fill-opacity=".7"/><circle cx="15.8" cy="25" r="4.2" fill="$c" stroke="#140c06" stroke-width="1.2"/><circle cx="14.200000000000001" cy="23.4" r="1.3" fill="#fff" fill-opacity=".7"/>',
	"flask": '<rect x="12.6" y="2.2" width="6.8" height="3.4" rx="1" fill="#8a5a32" stroke="#140c06" stroke-width="1"/><path d="M13.4 5.4h5.2v6.2c4.6 1.4 7.8 5.4 7.8 10.2 0 5.6-4.4 7.6-10.4 7.6S5.6 27.4 5.6 21.8c0-4.8 3.2-8.8 7.8-10.2z" fill="#140c06" stroke="#140c06" stroke-width="2.4" stroke-linejoin="round"/><path d="M13.4 5.4h5.2v6.2c4.6 1.4 7.8 5.4 7.8 10.2 0 5.6-4.4 7.6-10.4 7.6S5.6 27.4 5.6 21.8c0-4.8 3.2-8.8 7.8-10.2z" fill="#cfe6ef" fill-opacity=".2"/><path d="M6.6 19.4h18.8c.6.8 1 1.6 1 2.4 0 4.8-4 6.6-10.4 6.6S5.6 26.6 5.6 21.8c0-.8.4-1.6 1-2.4z" fill="$c"/><path d="M6.6 19.4h18.8" stroke="#fff" stroke-opacity=".45" stroke-width="1"/><circle cx="12.4" cy="23.4" r="1.2" fill="#fff" fill-opacity=".6"/><circle cx="18.8" cy="25" r=".9" fill="#fff" fill-opacity=".5"/><path d="M9 16.4c.8-1.4 2-2.4 3.4-3" fill="none" stroke="#fff" stroke-opacity=".6" stroke-width="1.4" stroke-linecap="round"/><path d="M13 5.4h6" stroke="#d6ae5c" stroke-width="1.6"/>',
	"drop": '<path d="M16 3.6c5 7 9.2 12 9.2 17.2a9.2 9.2 0 0 1-18.4 0C6.8 15.6 11 10.6 16 3.6z" fill="$c" stroke="#140c06" stroke-width="1.3" stroke-linejoin="round" /><path d="M11 20c0 2.6 1.6 4.6 3.8 5.2" fill="none" stroke="#fff" stroke-opacity=".6" stroke-width="1.6" stroke-linecap="round"/>',
	"scroll": '<path d="M8 6.4h16v19.4H8z" fill="#e8dcc0" stroke="#140c06" stroke-width="1.3" stroke-linejoin="round" /><path d="M5.6 4h20.8v4H5.6z" fill="#c8b088" stroke="#140c06" stroke-width="1.3" stroke-linejoin="round" /><path d="M5.6 24h20.8v4H5.6z" fill="#c8b088" stroke="#140c06" stroke-width="1.3" stroke-linejoin="round" /><path d="M10.6 11h10.8M10.6 14.2h10.8M10.6 17.4h6.6" stroke="#8a7452" stroke-width="1.2"/><circle cx="21" cy="20.6" r="3.2" fill="$c" stroke="#140c06" stroke-width="1.1"/><path d="M21 18.8v3.6M19.2 20.6h3.6" stroke="#140c06" stroke-opacity=".5" stroke-width="1"/>',
	"tome": '<path d="M7.4 4.4h16.4a2 2 0 0 1 2 2v19.6H9.4a2 2 0 0 0-2 2z" fill="$c" stroke="#140c06" stroke-width="1.3" stroke-linejoin="round" /><path d="M7.4 28V6.4a2 2 0 0 1 2-2" fill="$c" stroke="#140c06" stroke-width="1.3" stroke-linejoin="round" /><path d="M9.4 26h16.4v2.6H9.4a1.3 1.3 0 0 1 0-2.6z" fill="#efe4cc" stroke="#140c06" stroke-width="1.3" stroke-linejoin="round" /><path d="M16.6 9.6l1.4 4 4 1.4-4 1.4-1.4 4-1.4-4-4-1.4 4-1.4z" fill="#d6ae5c" stroke="#140c06" stroke-width=".8"/><path d="M23.2 6.4l-2.6 0 0 2.6" fill="none" stroke="#d6ae5c" stroke-width="1.6"/><path d="M23.2 24l-2.6 0 0 -2.6" fill="none" stroke="#d6ae5c" stroke-width="1.6"/><path d="M25.8 14.4h-3" fill="none" stroke="#140c06" stroke-width="3.6" stroke-linecap="round" stroke-linejoin="round"/><path d="M25.8 14.4h-3" fill="none" stroke="#d6ae5c" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>',
	"core": '<circle cx="16" cy="16" r="11.6" fill="$c" fill-opacity=".18"/><circle cx="16" cy="16" r="9.6" fill="none" stroke="#140c06" stroke-width="3"/><circle cx="16" cy="16" r="9.6" fill="none" stroke="#d6ae5c" stroke-width="1.6"/><path d="M16 7.4l4.4 8.6L16 24.6 11.6 16z" fill="$c" stroke="#140c06" stroke-width="1.3" stroke-linejoin="round" /><path d="M16 8.6l-2.6 7.4" fill="none" stroke="#fff" stroke-opacity=".5" stroke-width="0.9" stroke-linecap="round"/><circle cx="25.6" cy="16.0" r="1.4" fill="#d6ae5c" stroke="#140c06" stroke-width="1"/><circle cx="6.4" cy="16.0" r="1.4" fill="#d6ae5c" stroke="#140c06" stroke-width="1"/><circle cx="16.0" cy="25.6" r="1.4" fill="#d6ae5c" stroke="#140c06" stroke-width="1"/><circle cx="16.0" cy="6.4" r="1.4" fill="#d6ae5c" stroke="#140c06" stroke-width="1"/>',
	"coin": '<path d="M5 21.6c0-2 4.9-3.6 11-3.6s11 1.6 11 3.6v3c0 2-4.9 3.6-11 3.6S5 26.6 5 24.6z" fill="#d6ae5c" stroke="#140c06" stroke-width="1.3" stroke-linejoin="round" /><path d="M5 15.6c0-2 4.9-3.6 11-3.6s11 1.6 11 3.6v3c0 2-4.9 3.6-11 3.6S5 20.6 5 18.6z" fill="#d6ae5c" stroke="#140c06" stroke-width="1.3" stroke-linejoin="round" /><ellipse cx="16" cy="15.6" rx="11" ry="3.6" fill="#f3d27e" stroke="#140c06" stroke-width="1.2"/><path d="M9.6 9.6a6.4 6.4 0 1 0 12.8 0 6.4 6.4 0 1 0-12.8 0z" fill="#f3d27e" stroke="#140c06" stroke-width="1.3" stroke-linejoin="round" /><path d="M16 5.6l1.1 2.6 2.8.3-2.1 1.9.6 2.8-2.4-1.5-2.4 1.5.6-2.8-2.1-1.9 2.8-.3z" fill="#8e6c3c"/>',
	"map": '<path d="M4.4 8.4l7.2-2.6 8.8 2.6 7.2-2.6v18.4l-7.2 2.6-8.8-2.6-7.2 2.6z" fill="#e8d4a0" stroke="#140c06" stroke-width="1.3" stroke-linejoin="round" /><path d="M11.6 5.8v18.4M20.4 8.4v18.4" stroke="#a88a5a" stroke-width="1"/><path d="M7.6 19.6c2-1.2 3.4-4 6-4s3.4 2.6 6.4 1.2" fill="none" stroke="#8a5a32" stroke-width="1.4" stroke-dasharray=".1 2.6" stroke-linecap="round"/><path d="M21.6 10.6l3.4 3.4M25 10.6l-3.4 3.4" fill="none" stroke="#140c06" stroke-width="3.6" stroke-linecap="round" stroke-linejoin="round"/><path d="M21.6 10.6l3.4 3.4M25 10.6l-3.4 3.4" fill="none" stroke="#c0202a" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>',
	"log": '<path d="M5 10.2h19.6a6 6 0 0 1 0 12H5a6 6 0 0 1 0-12z" fill="$c" stroke="#140c06" stroke-width="1.3" stroke-linejoin="round" /><ellipse cx="24.6" cy="16.2" rx="3.6" ry="6" fill="#e8c890" stroke="#140c06" stroke-width="1.2"/><ellipse cx="24.6" cy="16.2" rx="1.6" ry="2.8" fill="none" stroke="#a87a4a" stroke-width="1"/><path d="M8 14h11M9.4 18.4h9" stroke="#140c06" stroke-opacity=".4" stroke-width="1.1"/>',
	"rock": '<path d="M4 25.4l5-11.4 7-6 9.4 3 2.8 14.4z" fill="$c" stroke="#140c06" stroke-width="1.3" stroke-linejoin="round" /><path d="M9 14l7 3 9.4-6M16 17v8.4" fill="none" stroke="#140c06" stroke-opacity=".45" stroke-width="1.1"/><path d="M10 13l6-4.6" fill="none" stroke="#fff" stroke-opacity=".5" stroke-width="1.2" stroke-linecap="round"/>',
	"gem": '<path d="M16 3l10.4 10L16 29 5.6 13z" fill="$c" stroke="#140c06" stroke-width="1.3" stroke-linejoin="round" /><path d="M5.6 13h20.8M16 3l-4 10 4 16 4-16z" fill="none" stroke="#140c06" stroke-opacity=".4" stroke-width="1"/><path d="M16 3l10.4 10H20z" fill="#fff" fill-opacity=".35"/><path d="M9 12.4l3.4-4" fill="none" stroke="#fff" stroke-opacity=".7" stroke-width="0.9" stroke-linecap="round"/>',
	"orb": '<circle cx="16" cy="16.6" r="12.4" fill="$c" fill-opacity=".2"/><circle cx="16" cy="16.6" r="9.6" fill="$c" stroke="#140c06" stroke-width="1.3"/><path d="M11 17.6c0-3.6 3-6 6-5.4 2.6.6 3.4 3.4 1.6 4.8-1.4 1-3.2.2-3-1.2" fill="none" stroke="#fff" stroke-opacity=".7" stroke-width="1.4" stroke-linecap="round"/><circle cx="12.4" cy="12.6" r="2" fill="#fff" fill-opacity=".75"/>',
	"fang": '<path d="M9 5c7 0 14 1 14 3.4C22 17 18 24 13.4 28.4 12 20 9 13 9 5z" fill="#efe4cc" stroke="#140c06" stroke-width="1.3" stroke-linejoin="round" /><path d="M9 5c4 .2 8 .8 14 3.4" stroke="$c" stroke-width="2.2" fill="none"/><path d="M11.4 9c1 6 2.4 11 3 15.6" fill="none" stroke="#fff" stroke-opacity=".5" stroke-width="1" stroke-linecap="round"/>',
	"hide": '<path d="M8 5l4 3h8l4-3 2.6 7-3 4 3 10.4-6.6-2H12l-6.6 2 3-10.4-3-4z" fill="$c" stroke="#140c06" stroke-width="1.3" stroke-linejoin="round" /><path d="M12 12c3 2 5 2 8 0M11 19c3 2 7 2 10 0" stroke="#140c06" stroke-opacity=".4" fill="none" stroke-width="1.2"/><path d="M16 9v14" stroke="#140c06" stroke-opacity=".3" stroke-width="1" stroke-dasharray="1.4 1.4"/>',
	"ingot": '<path d="M3 22.6l5.6-9.6h14.8L29 22.6z" fill="$c" stroke="#140c06" stroke-width="1.3" stroke-linejoin="round" /><path d="M3 22.6h26v3.4H3z" fill="$c" stroke="#140c06" stroke-width="1.3" stroke-linejoin="round" fill-opacity=".7"/><path d="M8.6 13h14.8l-2 3.4H10.6z" fill="#fff" fill-opacity=".4"/>',
	"spool": '<path d="M8 4.6h16v3.2H8z" fill="#7a5232" stroke="#140c06" stroke-width="1.3" stroke-linejoin="round" /><path d="M8 24.2h16v3.2H8z" fill="#7a5232" stroke="#140c06" stroke-width="1.3" stroke-linejoin="round" /><path d="M10 7.8h12v16.4H10z" fill="$c" stroke="#140c06" stroke-width="1.3" stroke-linejoin="round" /><path d="M10 11h12M10 14.2h12M10 17.4h12M10 20.6h12" stroke="#140c06" stroke-opacity=".3" stroke-width="1"/><path d="M22 18c3 1 4.6 3.4 4.4 7" fill="none" stroke="#140c06" stroke-width="3.0" stroke-linecap="round" stroke-linejoin="round"/><path d="M22 18c3 1 4.6 3.4 4.4 7" fill="none" stroke="$c" stroke-width="1.2" stroke-linecap="round" stroke-linejoin="round"/>',
	"shell": '<path d="M5 22.4c0-9 5-15 11-15s11 6 11 15z" fill="$c" stroke="#140c06" stroke-width="1.3" stroke-linejoin="round" /><path d="M9.4 22.4c0-6 3-11 6.6-11s6.6 5 6.6 11M16 7.4v15" stroke="#140c06" stroke-opacity=".45" fill="none" stroke-width="1.2"/><path d="M4 22.4h24v3H4z" fill="#8e6c3c" stroke="#140c06" stroke-width="1.3" stroke-linejoin="round" />',
	"feather": '<path d="M26.4 3C15.4 5 8.2 13 7.2 24l3.4-1.6C13.2 14 18.2 9 26.4 3z" fill="$c" stroke="#140c06" stroke-width="1.3" stroke-linejoin="round" /><path d="M26.4 3c-1 9-6 15-15.6 19.4" fill="#fff" fill-opacity=".25"/><path d="M5.2 28.8L24.8 4.4" fill="none" stroke="#140c06" stroke-width="2.8" stroke-linecap="round" stroke-linejoin="round"/><path d="M5.2 28.8L24.8 4.4" fill="none" stroke="#efe4cc" stroke-width="1" stroke-linecap="round" stroke-linejoin="round"/>',
	"spark": '<circle cx="16" cy="16" r="11" fill="$c" fill-opacity=".2"/><path d="M16 2.6l3.2 9.2 9.2 4.2-9.2 4.2-3.2 9.2-3.2-9.2L3.6 16l9.2-4.2z" fill="$c" stroke="#140c06" stroke-width="1.3" stroke-linejoin="round" /><circle cx="16" cy="16" r="3" fill="#fff" fill-opacity=".85"/>',
	"heart": '<path d="M16 27C6 20 3 15 5 10c2-4.5 8-5 11 0 3-5 9-4.5 11 0 2 5-1 10-11 17z" fill="$c"/>',
	"paw": '<circle cx="16" cy="21" r="6.5" fill="$c"/><circle cx="7.5" cy="13" r="3" fill="$c"/><circle cx="12.5" cy="7.5" r="3" fill="$c"/><circle cx="19.5" cy="7.5" r="3" fill="$c"/><circle cx="24.5" cy="13" r="3" fill="$c"/>',
	"fire": '<path d="M6 29.5l20-3.5M6 26l20 3.5" stroke="#7a5030" stroke-width="2.4"/><path d="M16 3c2 6 9 9 9 16a9 9 0 0 1-18 0c0-5 3-7 4-11 1 3 2 4 3 5 1-4 2-6 2-10z" fill="$c"/><path d="M16 14c2 3 4 5 4 8a4 4 0 0 1-8 0c0-3 2-5 4-8z" fill="#ffe08a"/>',
	"plank": '<rect x="4" y="6" width="24" height="5.5" rx="1" fill="$c"/><rect x="4" y="13.5" width="24" height="5.5" rx="1" fill="$c"/><rect x="4" y="21" width="24" height="5.5" rx="1" fill="$c"/><path d="M8 8.8h2M21 16.2h2M13 23.8h2" stroke="#0005" stroke-width="2"/>',
	"anvil": '<path d="M4 9h21c0 3 2 4.5 4 4.5v2H21l-2 4h3V25H10v-5.5h3l-2-4H7C5 15.5 3.5 12 4 9z" fill="$c"/><path d="M4 9h21" stroke="#fff5" stroke-width="1.4"/>',
}
const ISH := {"madera": "log", "piedra": "rock", "bayas": "berry", "carne": "meat", "asado": "meat", "cristal": "gem", "pocion": "flask", "elixir": "flask", "granpocion": "flask", "nucleo": "orb", "colmillo": "fang", "cuero": "hide", "hierro": "ingot", "oro": "ingot", "seda": "spool", "quitina": "shell", "pluma": "feather", "aprendiz": "staff", "baston": "staff", "cetro": "staff", "astral": "staff", "katana": "katana", "carmesi": "katana", "daga": "dagger", "espada": "sword", "lanza": "spear", "hacha": "axe", "escarcha": "axe", "mandoble": "great", "vacio": "great", "armcuero": "armor", "armhierro": "armor", "botas": "boots", "chispa": "spark", "veneno": "drop", "fhielo": "gem", "nrayo": "orb", "oscura": "orb", "h_fuego": "scroll", "h_rayo": "scroll", "h_veneno": "scroll", "h_hielo": "scroll", "h_oscuro": "scroll",
	"arco": "bow", "flechas": "arrows", "jabalina": "spear", "hacha_arrojadiza": "axe", "cuchillo_arrojadizo": "dagger",
	"hoja_elfica": "katana", "hoja_alba": "katana", "arm_hojas": "armor", "hoja_guardiana": "katana", "arm_guardiana": "armor", "g_yelmo": "helm", "g_hombreras": "pauldron", "g_brazales": "bracer", "g_guantes": "gauntlet", "g_quijotes": "cuisse", "g_grebas": "greaves", "g_botas": "boots"} # armas a distancia (ranged_data.gd) · equipo élfico (elf_gear.gd)
## objetos que faltaban (antes salían como gema) y familias por prefijo en ico(): tomo_* → tomo, nuc_* → núcleo
const ISH2 := {"moneda": "coin", "baculo_eco": "staff", "baculo_glicinia": "staff", "baculo_abismo": "staff", "hacha_capataz": "axe", "colmillo_reina": "dagger",
	"hoja_olvido": "sword", "coraza_ceniza": "armor", "mapa_tesoro": "map", "mayal_sombrio": "flail", "yelmo_heraldo": "helm", "botas_lev": "boots", "h_vuelo": "scroll",
	"eviento": "spark", "etierra": "spark", "eluz": "spark"}

## rarity colours: .r1/.r2/.r3 borders and .rt0-.rt3 text (mundo.html CSS ~145-150)
## 6 rarezas (Normal, Poco común, Raro, Épico, Legendario, Mítico): gris, verde, azul, violeta, dorado, rojo
const RT := [Color("#c8c0d4"), Color("#6ae88a"), Color("#7ab0ff"), Color("#c08aff"), Color("#ffc060"), Color("#ff5a6a")]
const RB := [Color("#3a2c55"), Color("#2e9a4a"), Color("#3e6aa8"), Color("#8a4ad8"), Color("#e0902a"), Color("#d82a3a")]

static var _tex := {}
static var _hex := RegEx.create_from_string("(fill|stroke)=\"#([0-9a-fA-F]{4}|[0-9a-fA-F]{8})\"")


## #rgba / #rrggbbaa → #rrggbb + *-opacity (the SVG rasteriser does not read alpha in hex colours)
static func _alpha_hex(svg: String) -> String:
	var out := svg
	for m in _hex.search_all(svg):
		var h: String = m.get_string(2)
		var c := Color("#" + h)
		var rep := "%s=\"#%s\" %s-opacity=\"%.3f\"" % [m.get_string(1), c.to_html(false), m.get_string(1), c.a]
		out = out.replace(m.get_string(0), rep)
	return out


## const icoS=(s,c)=>`<svg viewBox="0 0 32 32">${ICO[s].replaceAll('$c',c)}</svg>`
static func ico_s(shape: String, col: String, px: int = 64) -> Texture2D:
	var key := "%s|%s|%d" % [shape, col, px]
	if _tex.has(key):
		return _tex[key]
	var body: String = String(ICO.get(shape, ICO.gem)).replace("$c", col)
	var svg := "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"32\" height=\"32\" viewBox=\"0 0 32 32\">" + _alpha_hex(body) + "</svg>"
	var img := Image.new()
	var tex: Texture2D = null
	if img.load_svg_from_string(svg, px / 32.0) == OK:
		tex = ImageTexture.create_from_image(img)
	_tex[key] = tex
	return tex


## const ico=k=>icoS(ISH[k]||'gem',(ITEMS[k]||{}).c||'#aaa')
static func ico(k: String, px: int = 64) -> Texture2D:
	var it = Ref.t("ITEMS").get(k)
	var sh = ISH.get(k, ISH2.get(k))
	if sh == null and (k.begins_with("tomo_") or k.begins_with("nuc_")):
		sh = "tome" if k.begins_with("tomo_") else "core"
	if sh == null: # armas por rareza (katana_r3…): la forma de su arma básica
		sh = ISH.get(load("res://scripts/data/weapon_tiers.gd").base_of(k), "gem")
	return ico_s(String(sh), String(it.c) if it != null else "#aaa", px)


# ---------------- Control helpers ----------------
# Paleta «crónica» de la interfaz: cuero oscuro casi opaco, borde de oro viejo, brillo de luz de luna.
const A_BG := Color(0.118, 0.088, 0.058, 0.9) # fondo de panel (cuero)
const A_BG2 := Color(0.176, 0.134, 0.088, 0.92) # fondo más claro (tarjetas, casillas)
const A_GOLD := Color("#e2bd70") # borde dorado
const A_GLOW := Color(0.612, 0.784, 0.886, 0.22) # halo de luz de luna
const A_INK := Color(0.07, 0.05, 0.03, 0.92) # contorno de los textos

## Neutros oscuros (grises casi negros del diseño antiguo) → cuero oscuro; los colores vivos no cambian.
static func _tint(c: Color) -> Color:
	if c.a <= 0.0 or c.s > 0.35 or c.v > 0.32:
		return c
	return Color.from_hsv(0.085, 0.42, maxf(c.v, 0.06) * 1.1 + 0.02, c.a) # cuero (antes pino, y antes violeta)


static func box(bg: Color, border: Color = Color(0, 0, 0, 0), radius: int = 10, bw: int = 1, pad: int = 8) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = _tint(bg)
	s.border_color = _tint(border)
	s.set_border_width_all(bw if border.a > 0 else 0)
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(pad)
	s.anti_aliasing = true
	return s


## Panel de RPG anime: fondo de pino translúcido, borde dorado fino y halo suave alrededor.
static func panel(bg: Color = A_BG, radius: int = 14, pad: int = 10, border: Color = Color(A_GOLD, 0.6), glow: Color = A_GLOW) -> StyleBoxFlat:
	var s := box(bg, border, radius, 1, pad)
	s.shadow_color = glow
	s.shadow_size = 10
	return s


## Adorno de panel de RPG (se dibuja con la señal `draw` del propio panel, encima de su StyleBox y debajo
## de sus hijos; no añade nodos): degradado vertical (luz violeta arriba, sombra abajo), filigrana sutil
## (rejilla de destellos dorados), esquinas doradas ornamentadas y una cresta en el centro del borde de arriba.
static func ornate(c: Control, radius: float = 14.0, filigree: bool = true, gold: Color = A_GOLD) -> void:
	if c.has_meta("ornate"):
		return
	c.set_meta("ornate", true)
	c.draw.connect(_draw_ornate.bind(c, radius, filigree, gold))


static func _draw_ornate(c: Control, radius: float, filigree: bool, gold: Color) -> void:
	var s := c.size
	if s.x < 40.0 or s.y < 24.0:
		return
	var rr := minf(radius, minf(s.x, s.y) * 0.5) - 1.0
	# 1) degradado: polígono redondeado con color por vértice según la altura
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var ctrs := [Vector2(rr + 1, rr + 1), Vector2(s.x - rr - 1, rr + 1), Vector2(s.x - rr - 1, s.y - rr - 1), Vector2(rr + 1, s.y - rr - 1)]
	for i in 4:
		for k in 6:
			var a := PI + i * PI * 0.5 + k * PI * 0.1
			var p: Vector2 = ctrs[i] + Vector2(cos(a), sin(a)) * rr
			pts.append(p)
			var f := p.y / s.y
			cols.append(Color(0.614, 0.748, 0.832, 0.14 * (1.0 - f / 0.5)) if f < 0.5 else Color(0.035, 0.025, 0.014, 0.24 * (f - 0.5) / 0.5))
	c.draw_polygon(pts, cols)
	# 2) filigrana: rejilla en rombo de destellos diminutos (una sola llamada)
	if filigree and s.y > 60.0:
		var seg := PackedVector2Array()
		var sp := 26.0
		var row := 0
		var y := rr + 10.0
		while y < s.y - rr - 6.0:
			var x := rr + 10.0 + (sp * 0.5 if row % 2 == 1 else 0.0)
			while x < s.x - rr - 6.0:
				seg.append_array([Vector2(x - 2.5, y), Vector2(x + 2.5, y), Vector2(x, y - 2.5), Vector2(x, y + 2.5)])
				x += sp
			y += sp * 0.5
			row += 1
		if seg.size() > 0:
			c.draw_multiline(seg, Color(gold, 0.07), 1.0)
	# 3) esquinas ornamentadas: escuadra doble, rombo y voluta
	var L := minf(30.0, minf(s.x, s.y) * 0.28)
	for sx in [1.0, -1.0]:
		for sy in [1.0, -1.0]:
			var o := Vector2(4.0 if sx > 0 else s.x - 4.0, 4.0 if sy > 0 else s.y - 4.0)
			c.draw_polyline(PackedVector2Array([o + Vector2(L * sx, 0), o, o + Vector2(0, L * sy)]), Color(gold, 0.95), 1.6, true)
			var o2 := o + Vector2(4 * sx, 4 * sy)
			c.draw_polyline(PackedVector2Array([o2 + Vector2(L * 0.55 * sx, 0), o2, o2 + Vector2(0, L * 0.55 * sy)]), Color(gold, 0.45), 1.0, true)
			var d := 3.6
			c.draw_colored_polygon(PackedVector2Array([o + Vector2(0, -d), o + Vector2(d, 0), o + Vector2(0, d), o + Vector2(-d, 0)]), gold.lightened(0.25))
			# volutas al final de cada brazo
			c.draw_arc(o + Vector2((L + 3) * sx, 3 * sy), 3.0, 0, TAU * 0.75, 10, Color(gold, 0.8), 1.2, true)
			c.draw_arc(o + Vector2(3 * sx, (L + 3) * sy), 3.0, 0, TAU * 0.75, 10, Color(gold, 0.8), 1.2, true)
			c.draw_circle(o + Vector2(L * sx, 0), 1.4, gold)
			c.draw_circle(o + Vector2(0, L * sy), 1.4, gold)
	# 4) cresta en el centro del borde superior: rombo con dos alas curvas
	if s.x > 160.0:
		var m := Vector2(s.x * 0.5, 1.0)
		var w := minf(46.0, s.x * 0.12)
		for sx in [-1.0, 1.0]:
			c.draw_line(m + Vector2(8 * sx, 0), m + Vector2(w * sx, 0), Color(gold, 0.9), 2.0, true)
			c.draw_circle(m + Vector2((w + 3) * sx, 0), 1.8, gold)
		var g := 5.0
		c.draw_circle(m, 9.0, Color(A_GLOW, 0.5))
		c.draw_colored_polygon(PackedVector2Array([m + Vector2(0, -g * 1.3), m + Vector2(g, 0), m + Vector2(0, g * 1.3), m + Vector2(-g, 0)]), gold)
		c.draw_circle(m + Vector2(-1, -1.5), 1.2, Color(1, 1, 1, 0.9))


## Contorno oscuro (o del color pedido) alrededor del texto: títulos y rótulos del HUD.
static func outline(l: Control, size: int = 4, col: Color = A_INK) -> void:
	l.add_theme_constant_override("outline_size", size)
	l.add_theme_color_override("font_outline_color", col)


static func label(text: String, size: int = 15, col: Color = Color("#f1ece4"), bold: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_shadow_color", Color(0.087, 0.063, 0.035, 0.75))
	l.add_theme_constant_override("shadow_offset_y", 1)
	if bold: # contorno de cómic: oscuro y grueso en los rótulos grandes
		outline(l, 3 if size < 14 else (4 if size < 20 else 6))
		l.add_theme_constant_override("shadow_offset_y", 2)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Botón con estados claros: normal (biselado: borde inferior más grueso), encima (más claro, borde dorado y
## halo), pulsado (más oscuro y hundido 2 px) y desactivado (apagado).
static func button(text: String, bg: Color = Color("#2a2e38"), border: Color = Color("#363a46"), fg: Color = Color("#f1ece4"), size: int = 14, min_h: int = 36) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size.y = min_h
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_color_override("font_color", fg)
	b.add_theme_color_override("font_hover_color", Color.WHITE if fg.v > 0.4 else fg)
	b.add_theme_color_override("font_pressed_color", fg)
	b.add_theme_color_override("font_disabled_color", fg * Color(1, 1, 1, 0.45))
	if fg.v > 0.4: # texto claro sobre fondo oscuro: contorno fino para que se lea sobre cualquier fondo
		b.add_theme_constant_override("outline_size", 2)
		b.add_theme_color_override("font_outline_color", Color(A_INK, 0.6))
	var nb := box(bg, border, 10, 1, 6)
	if bg.a > 0.05: # relieve suave: borde inferior más grueso y sombra corta debajo
		nb.border_width_bottom = 2
		nb.shadow_color = Color(0.07, 0.051, 0.028, 0.35)
		nb.shadow_size = 2
		nb.shadow_offset = Vector2(0, 2)
	b.add_theme_stylebox_override("normal", nb)
	var hb := box(bg.lightened(0.16) if bg.a > 0.05 else Color(1, 1, 1, 0.07), Color(A_GOLD, 0.85) if border.a > 0 else Color(0, 0, 0, 0), 10, 1, 6)
	hb.border_width_bottom = 2 if border.a > 0 else 0
	hb.shadow_color = Color(A_GOLD, 0.22) if bg.a > 0.05 else Color(0, 0, 0, 0)
	hb.shadow_size = 6
	b.add_theme_stylebox_override("hover", hb)
	var pb := box(bg.darkened(0.18), border, 10, 1, 6)
	pb.content_margin_top = 8
	pb.content_margin_bottom = 4
	b.add_theme_stylebox_override("pressed", pb)
	b.add_theme_stylebox_override("disabled", box(bg * Color(1, 1, 1, 0.45), border * Color(1, 1, 1, 0.45), 10, 1, 6))
	return b


static func icon_rect(tex: Texture2D, px: int) -> TextureRect:
	var t := TextureRect.new()
	t.texture = tex
	t.custom_minimum_size = Vector2(px, px)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


## A coloured bar like .bar > i (track + fill); value 0..1 via set_bar().
static func bar(h: int, fill: Color, w: int = 0) -> ProgressBar:
	var pb := ProgressBar.new()
	pb.show_percentage = false
	pb.max_value = 1.0
	pb.step = 0.0
	pb.custom_minimum_size = Vector2(w, h)
	var r := int(ceil(h / 2.0))
	# vaina: azul-violeta oscuro con borde dorado fino
	var bg := box(Color(0.07, 0.051, 0.028, 0.7), Color(A_GOLD, 0.45 if h >= 8 else 0.3), r, 1, 0)
	bg.shadow_color = Color(0, 0, 0, 0.35)
	bg.shadow_size = 3
	pb.add_theme_stylebox_override("background", bg)
	# relleno: degradado vertical (claro arriba, oscuro abajo) con extremos redondeados y halo del color
	var st := StyleBoxTexture.new()
	st.texture = _bar_tex(fill, h)
	st.texture_margin_left = r
	st.texture_margin_right = r
	st.set_content_margin_all(0)
	pb.add_theme_stylebox_override("fill", st)
	pb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# destello en la punta del relleno (estrella pequeña blanca con halo del color)
	pb.draw.connect(func():
		var f := pb.value / maxf(pb.max_value, 0.0001)
		if f <= 0.02 or pb.size.x < 20.0:
			return
		var p := Vector2(clampf(f * pb.size.x - r * 0.9, r * 0.8, pb.size.x - 2.0), pb.size.y * 0.42)
		var k := pb.size.y * 0.5
		pb.draw_circle(p, k * 1.1, Color(fill.lerp(Color.WHITE, 0.6), 0.35))
		pb.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -k), p + Vector2(k * 0.28, 0), p + Vector2(0, k), p + Vector2(-k * 0.28, 0)]), Color(1, 1, 1, 0.9))
		pb.draw_colored_polygon(PackedVector2Array([p + Vector2(-k * 1.4, 0), p + Vector2(0, k * 0.22), p + Vector2(k * 1.4, 0), p + Vector2(0, -k * 0.22)]), Color(1, 1, 1, 0.8)))
	# brillo de cristal encima de toda la barra (franja clara arriba)
	var sh := TextureRect.new()
	sh.name = "brillo"
	sh.texture = _shine_tex()
	sh.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sh.stretch_mode = TextureRect.STRETCH_SCALE
	sh.set_anchors_preset(Control.PRESET_FULL_RECT)
	sh.offset_left = r * 0.6
	sh.offset_right = -r * 0.6
	sh.offset_top = 1
	sh.offset_bottom = -h * 0.5
	sh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pb.add_child(sh)
	return pb


static var _bar_cache := {}


## Textura del relleno de una barra: cápsula de alto h con degradado vertical y borde superior brillante.
static func _bar_tex(c: Color, h: int) -> Texture2D:
	var key := "%s|%d" % [c.to_html(), h]
	if _bar_cache.has(key):
		return _bar_cache[key]
	h = maxi(h, 4)
	var r := h / 2.0
	var wd := h * 2 + 2
	var img := Image.create(wd, h, false, Image.FORMAT_RGBA8)
	var top := c.lerp(Color.WHITE, 0.45)
	var bot := c.darkened(0.35)
	for y in h:
		var f := (y + 0.5) / h
		var col := top.lerp(c, clampf(f * 2.2, 0, 1)) if f < 0.45 else c.lerp(bot, (f - 0.45) / 0.55)
		if y == 0:
			col = c.lerp(Color.WHITE, 0.7)
		for x in wd:
			# distancia al eje de la cápsula para redondear los extremos (con suavizado)
			var cx := clampf(x + 0.5, r, wd - r)
			var d := Vector2(x + 0.5 - cx, y + 0.5 - r).length()
			var a := clampf(r - d + 0.5, 0.0, 1.0)
			img.set_pixel(x, y, Color(col, col.a * a))
	var tex := ImageTexture.create_from_image(img)
	_bar_cache[key] = tex
	return tex


static var _shine: Texture2D = null


static func _shine_tex() -> Texture2D:
	if _shine == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 0.32), Color(1, 1, 1, 0.0)])
		var gt := GradientTexture2D.new()
		gt.gradient = g
		gt.width = 4
		gt.height = 16
		gt.fill_from = Vector2(0, 0)
		gt.fill_to = Vector2(0, 1)
		_shine = gt
	return _shine


static var _trash: Array = []


## Removes the children now (so lookups see the new content at once) and frees them on flush():
## a panel rebuilt from a button's own `pressed` handler must not free that button mid-signal.
static func clear(n: Node) -> void:
	for c in n.get_children():
		n.remove_child(c)
		_trash.append(c)


## Frees the nodes removed by clear(); ui_root calls it once per frame and when it is deleted.
static func flush() -> void:
	for c in _trash:
		if is_instance_valid(c):
			c.free()
	_trash.clear()


## Drops the rasterised icon cache (tests call it so no texture outlives the run).
static func clear_cache() -> void:
	_tex.clear()
	_bar_cache.clear()
	_shine = null
