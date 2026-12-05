## Auto-update (not in the reference): boot.gd decides whether to load user://update/game.pck,
## update_check.gd picks the release's pack asset, downloads and installs it.
extends RefCounted

const Boot := preload("res://scripts/boot/boot.gd")
const UC := preload("res://scripts/game/update_check.gd")


func run(h) -> void:
	var eng: String = Boot.engine_tag()
	h.ok(eng.count(".") == 2, "engine tag x.y.z (%s)" % eng)
	h.eq(Boot.read_builtin_version(), String(ProjectSettings.get_setting("application/config/version")), "res://version.txt = project version")
	h.eq(UC.current_version(), Boot.read_builtin_version(), "running version comes from version.txt")
	# boot decisions
	var m := {"v": "0.2.0", "engine": eng}
	h.eq(Boot.decide(false, m, "0.1.6", false, eng), "none", "no pack → normal start")
	h.eq(Boot.decide(true, m, "0.1.6", false, eng), "load", "newer pack for this engine → load it")
	h.eq(Boot.decide(true, m, "0.1.6", true, eng), "discard", "crash guard: last start with the pack never reached the menu")
	h.eq(Boot.decide(true, {"v": "0.2.0", "engine": "4.8.0"}, "0.1.6", false, eng), "discard", "pack for another engine discarded")
	h.eq(Boot.decide(true, {"v": "0.1.6", "engine": eng}, "0.1.6", false, eng), "discard", "installed game as new as the pack → discard")
	h.eq(Boot.decide(true, {"v": "0.1.5", "engine": eng}, "0.1.6", false, eng), "discard", "older pack discarded")
	h.eq(Boot.decide(true, {}, "0.1.6", false, eng), "discard", "pack without metadata discarded")
	# release asset choice
	var rel := {"assets": [{"name": "ArenaElemental-godot-windows.zip", "browser_download_url": "w"},
		{"name": "ArenaElemental-update-%s.pck" % eng, "browser_download_url": "u"},
		{"name": "ArenaElemental-update-9.9.9.pck", "browser_download_url": "x"}]}
	h.eq(UC.pack_asset(rel, eng).get("browser_download_url"), "u", "pack asset for this engine")
	h.eq(UC.pack_asset({"assets": []}, eng), {}, "old release without pack → {}")
	# install + ready + crash flag
	Boot.discard()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(Boot.DIR))
	var part := ProjectSettings.globalize_path(Boot.PACK + ".part")
	var f := FileAccess.open(part, FileAccess.WRITE)
	f.store_string("fake pack")
	f = null
	UC.install_pack(part, "0.2.0")
	h.ok(FileAccess.file_exists(Boot.PACK) and not FileAccess.file_exists(Boot.PACK + ".part"), "pack moved into place")
	h.eq(Boot.read_meta(), {"v": "0.2.0", "engine": eng}, "pack version recorded")
	h.ok(UC.pack_ready_for("0.2.0"), "ready for 0.2.0 (no second download)")
	h.ok(not UC.pack_ready_for("0.2.1"), "not ready for a newer one")
	f = FileAccess.open(Boot.FLAG, FileAccess.WRITE)
	f.store_string("1")
	f = null
	UC.mark_boot_ok()
	h.ok(not FileAccess.file_exists(Boot.FLAG), "menu reached → crash guard cleared")
	Boot.discard()
	h.ok(not FileAccess.file_exists(Boot.PACK) and not FileAccess.file_exists(Boot.META), "discard removes the pack")
	# a real pack overrides res:// files when loaded (what boot.gd relies on)
	var pk := PCKPacker.new()
	var pck := ProjectSettings.globalize_path("user://probe-update.pck")
	var src := ProjectSettings.globalize_path("user://probe-update.txt")
	f = FileAccess.open(src, FileAccess.WRITE)
	f.store_string("desde el paquete")
	f = null
	pk.pck_start(pck)
	pk.add_file("res://tests/_probe_from_pack.txt", src)
	pk.flush()
	h.ok(ProjectSettings.load_resource_pack(pck, true), "load_resource_pack accepts a PCKPacker pack")
	h.eq(FileAccess.get_file_as_string("res://tests/_probe_from_pack.txt"), "desde el paquete", "files from the pack are visible under res://")
	DirAccess.remove_absolute(pck)
	DirAccess.remove_absolute(src)
	h.finished = true
