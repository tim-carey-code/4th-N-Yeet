# Shared up/down focus wrap-around for vertical menu lists (issue #779).
# Up on the first item goes to the last, down on the last goes to the first.
# Works for controller (d-pad, stick) and keyboard, since both use ui_up/ui_down.
class_name FocusWrap
extends RefCounted


## Links the focusable, visible controls of `controls` into a vertical ring.
## Hidden or non-focusable entries are skipped. Left and right are not touched.
static func wrap_vertical(controls: Array) -> void:
	var list: Array[Control] = []
	for c in controls:
		var ctrl := c as Control
		if ctrl != null and ctrl.visible and ctrl.focus_mode != Control.FOCUS_NONE:
			list.append(ctrl)
	if list.size() < 2:
		return
	for i in list.size():
		var prev := list[(i - 1 + list.size()) % list.size()]
		var next := list[(i + 1) % list.size()]
		list[i].set_focus_neighbor(SIDE_TOP, list[i].get_path_to(prev))
		list[i].set_focus_neighbor(SIDE_BOTTOM, list[i].get_path_to(next))
