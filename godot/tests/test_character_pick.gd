## Elección de personaje (héroe / elfo): se guarda en user://aspecto.cfg y los selectores del menú la siguen.
extends RefCounted

const ElfSkin := preload("res://scripts/game/elf_skin.gd")
const UiRoot := preload("res://scripts/game/ui_root.gd")
const World := preload("res://scripts/sim/world.gd")


func run(h) -> void:
	var cfg := ProjectSettings.globalize_path(ElfSkin.CFG)
	var backup := ""
	if FileAccess.file_exists(cfg):
		backup = FileAccess.get_file_as_string(cfg)
	ElfSkin.set_choice("oro")
	h.eq(ElfSkin.choice(), "oro", "set_choice cambia el aspecto")
	var c := ConfigFile.new()
	h.ok(c.load(ElfSkin.CFG) == OK and c.get_value("aspecto", "skin", "") == "oro", "se guarda en aspecto.cfg")
	ElfSkin._choice = "-" # como un arranque nuevo
	h.eq(ElfSkin.choice(), "oro", "se lee al volver a abrir")
	ElfSkin.set_choice("nada", false)
	h.eq(ElfSkin.choice(), "", "un valor desconocido vuelve al héroe")
	ElfSkin.set_choice("negro")
	var w = World.new()
	w.spawning = false
	var ui = UiRoot.new()
	h.tree.root.add_child(ui)
	ui.setup(null, false)
	ui.w = w
	var m = ui.menu
	h.ok(m.char_pick != null and m.char_pick.item_count == ElfSkin.SKINS.size(), "selector de personaje en el inicio")
	h.eq(m.char_pick.get_item_text(0), "Héroe", "primera opción: Héroe")
	h.eq(m.char_pick.selected, ElfSkin.SKINS.find("negro"), "el selector refleja el aspecto guardado")
	m.show_section("opciones")
	h.eq(m._char_opt.selected, ElfSkin.SKINS.find("negro"), "Opciones también")
	ElfSkin.set_choice("plata", false) # como F6
	m.show_section("inicio")
	h.eq(m.char_pick.selected, ElfSkin.SKINS.find("plata"), "F6 y el menú siguen sincronizados")
	m.char_pick.item_selected.emit(0)
	h.eq(ElfSkin.choice(), "", "elegir Héroe en el menú lo aplica")
	h.eq(m._char_opt.selected, 0, "y el otro selector lo sigue")
	ui.main = null
	ui.lan.stop_announcing()
	ui.get_parent().remove_child(ui)
	ui.free()
	if backup != "":
		var f := FileAccess.open(ElfSkin.CFG, FileAccess.WRITE)
		f.store_string(backup)
		f.close()
	else:
		DirAccess.remove_absolute(cfg)
	ElfSkin._choice = "-"
	h.finished = true
