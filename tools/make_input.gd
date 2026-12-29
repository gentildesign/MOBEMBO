extends SceneTree
## Writes the controls into project.godot (they stay editable in Project > Project Settings > Input Map).
## Physical keys: the same places on AZERTY and QWERTY.  mlengine --headless -s tools/make_input.gd
func k(c: Key) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = c
	return e
func b(i: JoyButton) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.button_index = i
	return e
func a(axis: JoyAxis, v: float) -> InputEventJoypadMotion:
	var e := InputEventJoypadMotion.new()
	e.axis = axis
	e.axis_value = v
	return e
func _init() -> void:
	var m := {
		"throttle_up": [k(KEY_W), k(KEY_UP), a(JOY_AXIS_TRIGGER_RIGHT, 1)], "throttle_down": [k(KEY_S), k(KEY_DOWN), a(JOY_AXIS_TRIGGER_LEFT, 1)],
		"helm_left": [k(KEY_A), k(KEY_LEFT), a(JOY_AXIS_LEFT_X, -1)], "helm_right": [k(KEY_D), k(KEY_RIGHT), a(JOY_AXIS_LEFT_X, 1)],
		"engine": [k(KEY_E), b(JOY_BUTTON_B)], "interact": [k(KEY_F), b(JOY_BUTTON_A)],
		"net": [k(KEY_N), b(JOY_BUTTON_DPAD_UP)], "line": [k(KEY_L), b(JOY_BUTTON_DPAD_DOWN)], "fish_action": [k(KEY_SPACE), b(JOY_BUTTON_X)],
		"map": [k(KEY_M), b(JOY_BUTTON_BACK)], "camera": [k(KEY_C), b(JOY_BUTTON_Y)], "horn": [k(KEY_H), b(JOY_BUTTON_DPAD_LEFT)],
		"lights": [k(KEY_K), b(JOY_BUTTON_DPAD_RIGHT)], "pause": [k(KEY_ESCAPE), b(JOY_BUTTON_START)]}
	for n: String in m:
		ProjectSettings.set_setting("input/" + n, {"deadzone": 0.2, "events": m[n]})
	ProjectSettings.save()
	quit()
