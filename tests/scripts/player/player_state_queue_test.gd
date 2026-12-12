# Tests for scripts/player/state/player_state_queue.gd (#606).
extends GdUnitTestSuite


class RecordingHandler extends PlayerStateHandler:
	var log: Array[String] = []
	var interruptible := true
	var one_shot := false
	var finish_on_input := false
	var finish_on_update := false
	var push_on_update: PlayerStateMessage = null
	var queue_ref: PlayerStateQueue = null

	func enter(_ctx: Variant, msg: PlayerStateMessage) -> bool:
		log.append("enter:%s" % msg.id)
		return one_shot

	func exit(_ctx: Variant, msg: PlayerStateMessage) -> bool:
		log.append("exit:%s:%s" % [msg.id, str(interruptible)])
		return interruptible

	func handle_input(_ctx: Variant, msg: PlayerStateMessage, _delta: float) -> bool:
		log.append("input:%s" % msg.id)
		return finish_on_input

	func update(ctx: Variant, msg: PlayerStateMessage, _delta: float) -> bool:
		log.append("update:%s" % msg.id)
		if push_on_update != null and queue_ref != null:
			queue_ref.set_state(ctx, push_on_update)
			return true
		return finish_on_update

	func notify(_ctx: Variant, msg: PlayerStateMessage, event_id: StringName, _data: Dictionary = {}) -> void:
		log.append("notify:%s:%s" % [msg.id, event_id])

	func mirror(msg: PlayerStateMessage) -> PlayerStateMessage:
		var copy := msg.duplicate_msg()
		copy.arg_a = -copy.arg_a
		return copy


func test_set_and_step_transitions_through_queued_states() -> void:
	var q := PlayerStateQueue.new()
	var h_run := RecordingHandler.new()
	var h_cut := RecordingHandler.new()
	h_cut.finish_on_update = true
	q.register_handler(&"run", h_run)
	q.register_handler(&"cut", h_cut)

	var seen: Array[Array] = []
	q.state_changed.connect(func(n: StringName, o: StringName) -> void: seen.append([n, o]))

	q.set_state(null, PlayerStateMessage.create(&"cut", 1))
	q.append_state(PlayerStateMessage.create(&"run"))
	assert_array(q.queued_ids()).is_equal([&"cut", &"run"])

	q.step(null, 1.0 / 60.0, true)
	assert_str(String(q.current_id())).is_equal("run")
	assert_int(q.depth()).is_equal(1)
	assert_array(seen).is_equal([[&"cut", &""], [&"run", &"cut"]])


func test_push_respects_interruptible_flag_and_caps_buried_entries() -> void:
	var q := PlayerStateQueue.new()
	var h_locked := RecordingHandler.new()
	h_locked.interruptible = false
	var h_next := RecordingHandler.new()
	q.register_handler(&"locked", h_locked)
	q.register_handler(&"next", h_next)
	q.register_handler(&"extra", h_next)

	q.set_state(null, PlayerStateMessage.create(&"locked"))
	q.append_state(PlayerStateMessage.create(&"extra"))
	var interrupted := q.push_state(null, PlayerStateMessage.create(&"next"))
	assert_bool(interrupted).is_false()
	assert_array(q.queued_ids()).is_equal([&"locked", &"next"])

	h_locked.interruptible = true
	var did_interrupt := q.push_state(null, PlayerStateMessage.create(&"extra"))
	assert_bool(did_interrupt).is_true()
	assert_array(q.queued_ids()).is_equal([&"extra", &"locked", &"next"])


func test_one_shot_enter_pops_immediately_to_next_state() -> void:
	var q := PlayerStateQueue.new()
	var h_oneshot := RecordingHandler.new()
	h_oneshot.one_shot = true
	var h_idle := RecordingHandler.new()
	q.register_handler(&"oneshot", h_oneshot)
	q.register_handler(&"idle", h_idle)

	q.set_state(null, PlayerStateMessage.create(&"idle"))
	q.push_state(null, PlayerStateMessage.create(&"oneshot"))
	assert_str(String(q.current_id())).is_equal("idle")
	assert_array(h_oneshot.log).contains_exactly(["enter:oneshot"])


func test_pending_delayed_message_respects_frames_and_delivery_gate() -> void:
	var q := PlayerStateQueue.new()
	var h := RecordingHandler.new()
	q.register_handler(&"run", h)
	q.register_handler(&"tackle", h)

	q.set_state(null, PlayerStateMessage.create(&"run"))
	q.schedule_pending(PlayerStateMessage.create(&"tackle"), 2)
	assert_bool(q.has_pending()).is_true()

	assert_bool(q.tick_pending(null, true)).is_false()
	assert_str(String(q.current_id())).is_equal("run")
	assert_bool(q.tick_pending(null, false)).is_false()
	assert_str(String(q.current_id())).is_equal("run")
	assert_bool(q.tick_pending(null, true)).is_true()
	assert_str(String(q.current_id())).is_equal("tackle")
	assert_bool(q.has_pending()).is_false()


func test_notify_mirror_and_clear_operations() -> void:
	var q := PlayerStateQueue.new()
	var h := RecordingHandler.new()
	q.register_handler(&"cut", h)
	q.register_handler(&"run", h)

	q.set_state(null, PlayerStateMessage.create(&"cut", 1))
	q.insert_next(PlayerStateMessage.create(&"run", -2))
	q.notify_current(null, &"hit", {})
	assert_array(h.log).contains_exactly(["enter:cut", "notify:cut:hit"])

	q.mirror_all()
	assert_int(q.current_message().arg_a).is_equal(-1)
	assert_int(q.queued_ids().size()).is_equal(2)

	q.flush_after_head(null)
	assert_int(q.depth()).is_equal(1)

	q.exit_and_clear(null)
	assert_int(q.depth()).is_equal(0)
	assert_str(String(q.current_id())).is_equal("")
