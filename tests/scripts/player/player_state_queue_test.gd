# Tests for scripts/player/state/player_state_queue.gd (#606).
extends GdUnitTestSuite


class RecordingHandler extends PlayerStateHandler:
	var log: Array[String] = []
	var interruptible := true
	var one_shot := false
	var finish_on_input := false
	var finish_on_update := false
	var replace_on_update: PlayerStateMessage = null
	var queue_ref: PlayerStateQueue = null

	func enter(_ctx: Variant, msg: PlayerStateMessage) -> bool:
		log.append("enter:%s" % msg.id)
		return one_shot

	func can_interrupt(_ctx: Variant, msg: PlayerStateMessage) -> bool:
		log.append("can_interrupt:%s:%s" % [msg.id, str(interruptible)])
		return interruptible

	func exit(_ctx: Variant, msg: PlayerStateMessage) -> void:
		log.append("exit:%s" % msg.id)

	func handle_input(_ctx: Variant, msg: PlayerStateMessage, _delta: float) -> bool:
		log.append("input:%s" % msg.id)
		return finish_on_input

	func update(ctx: Variant, msg: PlayerStateMessage, _delta: float) -> bool:
		log.append("update:%s" % msg.id)
		if replace_on_update != null and queue_ref != null:
			queue_ref.replace_head(ctx, replace_on_update)
			return true
		return finish_on_update

	func notify(_ctx: Variant, msg: PlayerStateMessage, event_id: StringName, _data: Dictionary = {}) -> void:
		log.append("notify:%s:%s" % [msg.id, event_id])

	func mirror(msg: PlayerStateMessage) -> PlayerStateMessage:
		var copy := msg.duplicate_msg()
		copy.arg_a = -copy.arg_a
		return copy


class SelfChainingOneShotHandler extends PlayerStateHandler:
	var queue_ref: PlayerStateQueue

	func enter(ctx: Variant, msg: PlayerStateMessage) -> bool:
		if queue_ref != null:
			queue_ref.queue_last(msg.duplicate_msg())
		return true


func test_replace_head_and_step_transitions_through_queued_states() -> void:
	var q := PlayerStateQueue.new()
	var h_run := RecordingHandler.new()
	var h_cut := RecordingHandler.new()
	h_cut.finish_on_update = true
	q.register_handler(&"run", h_run)
	q.register_handler(&"cut", h_cut)

	var seen: Array[Array] = []
	q.state_changed.connect(func(n: StringName, o: StringName) -> void: seen.append([n, o]))

	q.replace_head(null, PlayerStateMessage.create(&"cut", 1))
	assert_bool(q.queue_last(PlayerStateMessage.create(&"run"))).is_true()
	assert_array(q.queued_ids()).is_equal([&"cut", &"run"])

	q.step(null, 1.0 / 60.0, true)
	assert_str(String(q.current_id())).is_equal("run")
	assert_int(q.depth()).is_equal(1)
	assert_array(seen).is_equal([[&"cut", &""], [&"run", &"cut"]])


func test_interrupt_with_respects_can_interrupt_and_calls_exit_only_when_interrupted() -> void:
	var q := PlayerStateQueue.new()
	var h_locked := RecordingHandler.new()
	h_locked.interruptible = false
	var h_next := RecordingHandler.new()
	q.register_handler(&"locked", h_locked)
	q.register_handler(&"next", h_next)
	q.register_handler(&"extra", h_next)

	q.replace_head(null, PlayerStateMessage.create(&"locked"))
	q.queue_last(PlayerStateMessage.create(&"extra"))
	var interrupted := q.interrupt_with(null, PlayerStateMessage.create(&"next"))
	assert_bool(interrupted).is_false()
	assert_array(q.queued_ids()).is_equal([&"locked", &"next"])
	assert_bool(h_locked.log.has("exit:locked")).is_false()

	h_locked.interruptible = true
	var did_interrupt := q.interrupt_with(null, PlayerStateMessage.create(&"extra"))
	assert_bool(did_interrupt).is_true()
	assert_array(q.queued_ids()).is_equal([&"extra", &"locked", &"next"])
	assert_bool(h_locked.log.has("exit:locked")).is_true()


func test_one_shot_enter_chains_and_overflow_clears_queue_cleanly() -> void:
	var q := PlayerStateQueue.new()
	var h_oneshot := RecordingHandler.new()
	h_oneshot.one_shot = true
	var h_idle := RecordingHandler.new()
	q.register_handler(&"oneshot", h_oneshot)
	q.register_handler(&"idle", h_idle)

	q.replace_head(null, PlayerStateMessage.create(&"idle"))
	q.interrupt_with(null, PlayerStateMessage.create(&"oneshot"))
	assert_str(String(q.current_id())).is_equal("idle")
	assert_array(h_oneshot.log).contains_exactly(["enter:oneshot"])

	var q_loop := PlayerStateQueue.new()
	var h_loop := SelfChainingOneShotHandler.new()
	h_loop.queue_ref = q_loop
	q_loop.register_handler(&"loop", h_loop)
	q_loop.replace_head(null, PlayerStateMessage.create(&"loop"))
	assert_int(q_loop.depth()).is_equal(0)
	assert_str(String(q_loop.current_id())).is_equal("")


func test_drop_on_head_exits_head_and_enters_next_queued_state() -> void:
	var q := PlayerStateQueue.new()
	var h_a := RecordingHandler.new()
	var h_b := RecordingHandler.new()
	q.register_handler(&"a", h_a)
	q.register_handler(&"b", h_b)

	q.replace_head(null, PlayerStateMessage.create(&"a"))
	q.queue_last(PlayerStateMessage.create(&"b"))
	var removed := q.drop(null, &"a")
	assert_int(removed).is_equal(1)
	assert_str(String(q.current_id())).is_equal("b")
	assert_bool(h_a.log.has("exit:a")).is_true()
	assert_bool(h_b.log.has("enter:b")).is_true()

	assert_int(q.drop(null, &"b")).is_equal(1)
	assert_int(q.depth()).is_equal(0)
	assert_str(String(q.current_id())).is_equal("")


func test_pending_delayed_message_respects_frames_and_delivery_gate() -> void:
	var q := PlayerStateQueue.new()
	var h := RecordingHandler.new()
	q.register_handler(&"run", h)
	q.register_handler(&"tackle", h)

	q.replace_head(null, PlayerStateMessage.create(&"run"))
	q.schedule_pending(PlayerStateMessage.create(&"tackle"), 2)
	assert_bool(q.has_pending()).is_true()

	assert_bool(q.tick_pending(null, true)).is_false()
	assert_str(String(q.current_id())).is_equal("run")
	assert_bool(q.tick_pending(null, false)).is_false()
	assert_str(String(q.current_id())).is_equal("run")
	assert_bool(q.tick_pending(null, true)).is_true()
	assert_str(String(q.current_id())).is_equal("tackle")
	assert_bool(q.has_pending()).is_false()


func test_queue_limits_trim_mirror_and_stop_operations() -> void:
	var q := PlayerStateQueue.new()
	var h := RecordingHandler.new()
	q.register_handler(&"cut", h)
	q.register_handler(&"run", h)

	q.replace_head(null, PlayerStateMessage.create(&"cut", 1))
	q.schedule_pending(PlayerStateMessage.create(&"run", 3), 1)
	for i in range(q.max_depth - 1):
		assert_bool(q.queue_last(PlayerStateMessage.create(&"run", i + 2))).is_true()
	assert_int(q.depth()).is_equal(q.max_depth)
	assert_bool(q.queue_last(PlayerStateMessage.create(&"run", 99))).is_false()
	assert_bool(q.queue_after_head(PlayerStateMessage.create(&"run", 99))).is_false()

	q.notify_current(null, &"hit", {})
	assert_array(h.log).contains_exactly(["enter:cut", "notify:cut:hit"])

	q.mirror_all()
	assert_int(q.current_message().arg_a).is_equal(-1)

	q.trim_after_head()
	assert_int(q.depth()).is_equal(1)
	assert_bool(h.log.has("exit:cut")).is_false()

	q.stop_and_clear(null)
	assert_int(q.depth()).is_equal(0)
	assert_bool(h.log.has("exit:cut")).is_true()
