# Bounded per-player state queue with interruptible transitions and a one-slot
# delayed pending message. Designed for deterministic 60 Hz simulation steps.
class_name PlayerStateQueue
extends RefCounted

signal state_changed(new_id: StringName, old_id: StringName)

const MAX_CHAINED_ONESHOTS := 16

## Maximum number of queued state messages (head + queued follow-ups).
var max_depth: int = 8

var _handlers: Dictionary = {}
var _queue: Array[PlayerStateMessage] = []
var _pending_msg: PlayerStateMessage = null
var _pending_delay_frames: int = 0
var _transition_depth: int = 0


## Registers a handler instance for a state id.
func register_handler(id: StringName, handler: PlayerStateHandler) -> void:
	if id == &"" or handler == null:
		return
	_handlers[id] = handler


func has_handler(id: StringName) -> bool:
	return _handlers.has(id)


func current_id() -> StringName:
	return _queue[0].id if not _queue.is_empty() else &""


func current_message() -> PlayerStateMessage:
	return _queue[0] if not _queue.is_empty() else null


func depth() -> int:
	return _queue.size()


func queued_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for msg in _queue:
		ids.append(msg.id)
	return ids


## Replaces the current head (if any) without checking can_interrupt() and enters msg.
func replace_head(ctx: Variant, msg: PlayerStateMessage) -> void:
	if msg == null or msg.is_empty():
		return
	var old_id := current_id()
	if _queue.is_empty():
		_queue.append(msg.duplicate_msg())
	else:
		_queue[0] = msg.duplicate_msg()
	_enter_head(ctx, old_id)


## Interrupts the current head with msg if can_interrupt() returns true (calling exit()
## on the old head); otherwise queues msg directly behind the head and trims deeper entries.
func interrupt_with(ctx: Variant, msg: PlayerStateMessage) -> bool:
	if msg == null or msg.is_empty():
		return false
	if _queue.is_empty():
		_queue.append(msg.duplicate_msg())
		_enter_head(ctx, &"")
		return true
	var head := _queue[0]
	var head_handler := _handler_for(head.id)
	var allowed := true if head_handler == null else head_handler.can_interrupt(ctx, head)
	if allowed:
		if head_handler != null:
			head_handler.exit(ctx, head)
		var old_id := head.id
		_queue.insert(0, msg.duplicate_msg())
		_trim_to_max_depth()
		_enter_head(ctx, old_id)
		return true
	# Keep uninterruptible head at index 0; place pushed message at index 1 and clear behind it.
	if _queue.size() > 1:
		_queue.resize(1)
	if max_depth >= 2:
		_queue.append(msg.duplicate_msg())
	return false


## Queues msg immediately after the current head (or sets as head if empty).
func queue_after_head(msg: PlayerStateMessage) -> bool:
	if msg == null or msg.is_empty():
		return false
	if _queue.is_empty():
		_queue.append(msg.duplicate_msg())
		return true
	if _queue.size() >= max_depth:
		return false
	_queue.insert(1, msg.duplicate_msg())
	return true


## Appends msg to the tail of the queue if space remains within max_depth.
func queue_last(msg: PlayerStateMessage) -> bool:
	if msg == null or msg.is_empty() or _queue.size() >= max_depth:
		return false
	_queue.append(msg.duplicate_msg())
	return true


## Drops all queued entries matching state_id. If the active head is removed, calls
## exit() on it and enters the next queued state (or emits state_changed to empty).
func drop(ctx: Variant, state_id: StringName) -> int:
	if _queue.is_empty():
		return 0
	var head_was_removed := _queue[0].id == state_id
	var old_head := _queue[0]
	var removed := 0
	for i in range(_queue.size() - 1, -1, -1):
		if _queue[i].id == state_id:
			_queue.remove_at(i)
			removed += 1
	if head_was_removed:
		var h := _handler_for(old_head.id)
		if h != null:
			h.exit(ctx, old_head)
		if not _queue.is_empty():
			_enter_head(ctx, old_head.id)
		else:
			state_changed.emit(&"", old_head.id)
	return removed


## Clears the entire queue without calling exit().
func clear() -> void:
	var old_id := current_id()
	_queue.clear()
	if old_id != &"":
		state_changed.emit(&"", old_id)


## Calls exit() on the current head, then clears the queue.
func stop_and_clear(ctx: Variant) -> void:
	var old_id := current_id()
	if not _queue.is_empty():
		var h := _handler_for(_queue[0].id)
		if h != null:
			h.exit(ctx, _queue[0])
	_queue.clear()
	if old_id != &"":
		state_changed.emit(&"", old_id)


## Removes all queued entries behind the active head without exiting the head.
func trim_after_head() -> void:
	if _queue.size() > 1:
		_queue.resize(1)


## Rewrites every queued message and any pending message using its handler's mirror() hook.
func mirror_all() -> void:
	for i in _queue.size():
		var msg := _queue[i]
		var h := _handler_for(msg.id)
		if h != null:
			var mirrored := h.mirror(msg)
			if mirrored != null:
				_queue[i] = mirrored
	if _pending_msg != null:
		var ph := _handler_for(_pending_msg.id)
		if ph != null:
			var mirrored_pending := ph.mirror(_pending_msg)
			if mirrored_pending != null:
				_pending_msg = mirrored_pending


## Delivers an event notification to the current head handler.
func notify_current(ctx: Variant, event_id: StringName, data: Dictionary = {}) -> void:
	if _queue.is_empty():
		return
	var head := _queue[0]
	var h := _handler_for(head.id)
	if h != null:
		h.notify(ctx, head, event_id, data)


## Schedules a single delayed message to be set as head after delay_frames ticks.
func schedule_pending(msg: PlayerStateMessage, delay_frames: int = 0) -> void:
	if msg == null or msg.is_empty():
		clear_pending()
		return
	_pending_msg = msg.duplicate_msg()
	_pending_delay_frames = maxi(delay_frames, 0)


func clear_pending() -> void:
	_pending_msg = null
	_pending_delay_frames = 0


func has_pending() -> bool:
	return _pending_msg != null


## Ticks the delayed message countdown and promotes it to head when ready and allowed.
func tick_pending(ctx: Variant, can_deliver: bool = true) -> bool:
	if _pending_msg == null:
		return false
	if _pending_delay_frames > 0:
		_pending_delay_frames -= 1
	if _pending_delay_frames > 0 or not can_deliver:
		return false
	var msg := _pending_msg
	clear_pending()
	replace_head(ctx, msg)
	return true


## Advances the current head state by one step, popping and entering the next
## queued state if the head reports finished.
func step(ctx: Variant, delta: float, active_input: bool = true) -> void:
	if _queue.is_empty():
		return
	var head := _queue[0]
	var h := _handler_for(head.id)
	if h == null:
		return
	var finished := false
	if active_input:
		finished = h.handle_input(ctx, head, delta)
	if not finished:
		finished = h.update(ctx, head, delta)
	if finished:
		_finish_head(ctx, head)


func _finish_head(ctx: Variant, finished_msg: PlayerStateMessage) -> void:
	if _queue.is_empty():
		return
	# If the handler already replaced/pushed a new head during update/input, remove the old one
	# if it ended up at index 1, or leave the new head active.
	if _queue[0] != finished_msg:
		var idx := _queue.find(finished_msg)
		if idx >= 0:
			_queue.remove_at(idx)
		return
	var old_id := finished_msg.id
	_queue.remove_at(0)
	if not _queue.is_empty():
		_enter_head(ctx, old_id)
	else:
		state_changed.emit(&"", old_id)


func _enter_head(ctx: Variant, old_id: StringName) -> void:
	_transition_depth += 1
	if _transition_depth > MAX_CHAINED_ONESHOTS:
		_transition_depth -= 1
		push_error("PlayerStateQueue: exceeded max chained one-shot enters; clearing queue")
		clear()
		return
	var head := _queue[0]
	state_changed.emit(head.id, old_id)
	var h := _handler_for(head.id)
	if h != null:
		var one_shot_done := h.enter(ctx, head)
		if one_shot_done:
			_finish_head(ctx, head)
	_transition_depth -= 1


func _handler_for(id: StringName) -> PlayerStateHandler:
	return _handlers.get(id) as PlayerStateHandler


func _trim_to_max_depth() -> void:
	if _queue.size() > max_depth:
		_queue.resize(maxi(max_depth, 1))
