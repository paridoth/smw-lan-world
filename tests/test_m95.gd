extends SceneTree
## M95 — Cross-Platform Export Presets validation tests.
##
## Verifies:
##   1. res://export_presets.cfg loads via ConfigFile and defines the three
##      production presets (Linux x86_64 client/host, Windows Desktop,
##      Linux Dedicated Server) with correct platform, export_path,
##      runnable flags and include_filter JSON coverage.
##   2. res://scripts/export_builds.sh exists and is non-empty.

var _ran: bool = false


func _initialize() -> void:
	pass


func _physics_process(_delta: float) -> bool:
	if _ran:
		return false
	_ran = true
	_run_test()
	return true


# ------------------------------------------------------------------ helpers

func _check(cond: bool, msg: String) -> void:
	if not cond:
		push_error("FAIL: " + msg)
		quit(1)


# ------------------------------------------------------------------ test body

func _run_test() -> void:
	var cfg := ConfigFile.new()
	var err := cfg.load("res://export_presets.cfg")
	_check(err == OK, "ConfigFile.load(export_presets.cfg) failed (err=%d)" % err)

	# --- preset.0: Linux x86_64 client/host ---
	_check(cfg.get_section_keys("preset.0").size() > 0, "[preset.0] missing")
	_check(cfg.get_value("preset.0", "name", "") == "Linux x86_64", "preset.0 name wrong")
	_check(cfg.has_section("preset.0"), "[preset.0] section missing")
	_check(cfg.get_value("preset.0", "platform", "") == "Linux", "preset.0 platform must be Linux")
	_check(bool(cfg.get_value("preset.0", "runnable", false)), "preset.0 must be runnable")
	_check(not bool(cfg.get_value("preset.0", "dedicated_server", false)), "preset.0 must not be dedicated server")
	_check(
		cfg.get_value("preset.0", "export_path", "") == "builds/linux/smw-lan-world.x86_64",
		"preset.0 export_path wrong"
	)
	var inc0: String = cfg.get_value("preset.0", "include_filter", "")
	_check(inc0.contains("*.json"), "preset.0 include_filter must cover *.json")
	_check(inc0.contains("*.gdshader"), "preset.0 include_filter must cover *.gdshader")
	_check(cfg.has_section("preset.0.options"), "[preset.0.options] missing")
	_check(
		cfg.get_value("preset.0.options", "binary_format/architecture", "") == "x86_64",
		"preset.0 architecture must be x86_64"
	)

	# --- preset.1: Windows Desktop ---
	_check(cfg.has_section("preset.1"), "[preset.1] section missing")
	_check(cfg.get_value("preset.1", "name", "") == "Windows Desktop", "preset.1 name wrong")
	_check(cfg.get_value("preset.1", "platform", "") == "Windows Desktop", "preset.1 platform must be Windows Desktop")
	_check(bool(cfg.get_value("preset.1", "runnable", false)), "preset.1 must be runnable")
	_check(not bool(cfg.get_value("preset.1", "dedicated_server", false)), "preset.1 must not be dedicated server")
	_check(
		cfg.get_value("preset.1", "export_path", "") == "builds/windows/smw-lan-world.exe",
		"preset.1 export_path wrong"
	)
	var inc1: String = cfg.get_value("preset.1", "include_filter", "")
	_check(inc1.contains("*.json"), "preset.1 include_filter must cover *.json")
	_check(inc1.contains("*.gdshader"), "preset.1 include_filter must cover *.gdshader")
	_check(cfg.has_section("preset.1.options"), "[preset.1.options] missing")
	_check(
		cfg.get_value("preset.1.options", "binary_format/architecture", "") == "x86_64",
		"preset.1 architecture must be x86_64"
	)

	# --- preset.2: Linux Dedicated Server ---
	_check(cfg.has_section("preset.2"), "[preset.2] section missing")
	_check(cfg.get_value("preset.2", "name", "") == "Linux Dedicated Server", "preset.2 name wrong")
	_check(cfg.get_value("preset.2", "platform", "") == "Linux", "preset.2 platform must be Linux")
	_check(bool(cfg.get_value("preset.2", "runnable", false)), "preset.2 must be runnable")
	_check(
		bool(cfg.get_value("preset.2", "dedicated_server", false)),
		"preset.2 dedicated_server must be true"
	)
	_check(
		cfg.get_value("preset.2", "export_path", "") == "builds/server/smw-lan-server.x86_64",
		"preset.2 export_path wrong"
	)
	var inc2: String = cfg.get_value("preset.2", "include_filter", "")
	_check(inc2.contains("*.json"), "preset.2 include_filter must cover *.json")
	_check(cfg.has_section("preset.2.options"), "[preset.2.options] missing")
	_check(
		cfg.get_value("preset.2.options", "binary_format/architecture", "") == "x86_64",
		"preset.2 architecture must be x86_64"
	)

	# --- helper build script ---
	var f := FileAccess.open("res://scripts/export_builds.sh", FileAccess.READ)
	_check(f != null, "scripts/export_builds.sh missing")
	if f:
		var content := f.get_as_text()
		f.close()
		_check(content.length() > 0, "scripts/export_builds.sh is empty")

	print("PASS: M95")
	quit(0)