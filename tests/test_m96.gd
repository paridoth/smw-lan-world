extends SceneTree

## M96 — LAN Party Quick-Start README.md & v1.0.0 Release Readiness.
## Verifies res://README.md exists and covers all key release sections.

var _ran: bool = false
var _frame: int = 0


func _physics_process(_delta: float) -> bool:
	if _ran:
		return false
	_frame += 1
	if _frame < 2:
		return false
	_ran = true
	_run_checks()
	return true


func _run_checks() -> void:
	var readme_path := "res://README.md"
	if not FileAccess.file_exists(readme_path):
		push_error("FAIL: %s missing" % readme_path)
		quit(1)
		return

	var f := FileAccess.open(readme_path, FileAccess.READ)
	if f == null:
		push_error("FAIL: could not open README.md")
		quit(1)
		return
	var text := f.get_as_text()
	f.close()

	# Required sections / markers (case-insensitive substring checks).
	var lowered := text.to_lower()
	var required: Array[String] = [
		"quick start",
		"dedicated server",
		"controls",
		"endless star road",
		"ai frontier",
		"run_tests.sh",
		"export_builds.sh",
		"v1.0.0",
	]
	for needle in required:
		if not lowered.contains(needle):
			push_error("FAIL: README.md missing section/marker: '%s'" % needle)
			quit(1)
			return

	print("PASS: M96")
	quit(0)