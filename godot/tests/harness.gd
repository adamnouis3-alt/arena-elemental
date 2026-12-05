## Minimal assertion helper shared by the headless tests.
extends RefCounted

var name := ""
var passed := 0
var failed := 0
var failures: Array = []
var finished := false
var tree: SceneTree


func _init(n: String) -> void:
	name = n


func ok(cond: bool, what: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		failures.append(what)
		printerr("  FAIL [%s] %s" % [name, what])


func near(a: float, b: float, tol: float, what: String) -> void:
	if absf(a - b) <= tol:
		passed += 1
	else:
		ok(false, "%s: got %s expected %s (tol %s)" % [what, String.num(a, 14), String.num(b, 14), str(tol)])


func eq(a, b, what: String) -> void:
	if typeof(a) == typeof(b) and a == b:
		passed += 1
	else:
		ok(false, "%s: got %s (%s) expected %s (%s)" % [what, str(a), type_string(typeof(a)), str(b), type_string(typeof(b))])
