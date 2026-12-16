extends SceneTree
const VIEWS := {
	"game_cam": [Vector3(0, 10, 12), Vector3(0, 0, -4)],
	"wide": [Vector3(46, 26, 52), Vector3(0, 2, 0)],
	"corner": [Vector3(20, 6, 30), Vector3(-6, 1.5, 12)],
	"low_sideline": [Vector3(14, 1.8, 6), Vector3(-6, 1.5, -2)],
	"end_zone": [Vector3(0, 4, -22), Vector3(0, 2, 22)],
}
func _init() -> void:
	var out := OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(out)
	await process_frame
	await process_frame
	var m := (load("res://scenes/match/match.tscn") as PackedScene).instantiate()
	m.auto_run = false
	m.auto_start = false
	m.with_hud = false
	root.add_child(m)
	var cam := Camera3D.new()
	cam.fov = 65
	cam.far = 400
	root.add_child(cam)
	cam.current = true
	for _i in 8:
		await process_frame
	for name: String in VIEWS:
		cam.global_position = VIEWS[name][0]
		cam.look_at(VIEWS[name][1])
		for _i in 4:
			await process_frame
		root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
		print("shot ", name)
	quit()
