# Shared up/down focus wrap-around for vertical menu lists (issue #779).
# Up on the first item goes to the last, down on the last goes to the first.
# Works for controller (d-pad, stick) and keyboard, since both use ui_up/ui_down.
class_name FocusWrap
extends RefCounted


## Links the focusable, visible controls of `controls` into a vertical ring.
## Hidden or non-focusable entries are skipped. Left and right are not touched.
static func wrap_vertical(controls: Array) -> void:
	var list := _focusable(controls)
	if list.size() < 2:
		return
	for i in list.size():
		var prev := list[(i - 1 + list.size()) % list.size()]
		var next := list[(i + 1) % list.size()]
		list[i].set_focus_neighbor(SIDE_TOP, list[i].get_path_to(prev))
		list[i].set_focus_neighbor(SIDE_BOTTOM, list[i].get_path_to(next))


## Links the focusable, visible controls of `controls` into a horizontal ring
## (left on the first goes to the last, right on the last to the first), for a
## row of tabs or buttons. Top and bottom are not touched.
static func wrap_horizontal(controls: Array) -> void:
	var list := _focusable(controls)
	if list.size() < 2:
		return
	for i in list.size():
		var prev := list[(i - 1 + list.size()) % list.size()]
		var next := list[(i + 1) % list.size()]
		list[i].set_focus_neighbor(SIDE_LEFT, list[i].get_path_to(prev))
		list[i].set_focus_neighbor(SIDE_RIGHT, list[i].get_path_to(next))


## Joins two groups of controls that sit one above the other, so the screen
## wraps without disturbing the way up and down already moves inside it: up on
## any control of `top` goes to the nearest-index control of `bottom`, and
## down on any control of `bottom` goes to `top`. For screens whose rows hold
## several buttons, where wrap_vertical would flatten the columns.
static func wrap_between(top: Array, bottom: Array) -> void:
	var upper := _focusable(top)
	var lower := _focusable(bottom)
	if upper.is_empty() or lower.is_empty() or upper[0] == lower[0]:
		return
	for i in upper.size():
		var target := lower[mini(i, lower.size() - 1)]
		upper[i].set_focus_neighbor(SIDE_TOP, upper[i].get_path_to(target))
	for i in lower.size():
		var target := upper[mini(i, upper.size() - 1)]
		lower[i].set_focus_neighbor(SIDE_BOTTOM, lower[i].get_path_to(target))


static func _focusable(controls: Array) -> Array[Control]:
	var list: Array[Control] = []
	for c in controls:
		var ctrl := c as Control
		if ctrl != null and ctrl.visible and ctrl.focus_mode != Control.FOCUS_NONE:
			list.append(ctrl)
	return list
