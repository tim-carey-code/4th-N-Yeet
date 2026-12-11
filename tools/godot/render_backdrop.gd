# Renders stills of the arena backdrop (issue #455) at 1280x800 for the PR.
# Run: xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 1280x800 \
#   -s res://tools/godot/render_backdrop.gd -- <out_dir>
extends SceneTree

const VIEWS := {
	"overview": [Vector3(0, 38, 62), Vector3(0, 6, -4)],
	"gameplay": [Vector3(0, 16, 30), Vector3(0, 0, -6)],
	"low_sea": [Vector3(-30, 10, -30), Vector3(60, 12, 20)],
	"low_city": [Vector3(30, 9, 30), Vector3(-60, 14, -30)],
}


func _init() -> void:
	var out := "/tmp/backdrop"
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	# Autoloads exist only after the first frame of a -s script.
	await process_frame
	await process_frame
	var m := (load("res://scenes/match/match.tscn") as PackedScene).instantiate()
	m.auto_run = false
	m.auto_start = false
	m.with_hud = false
	root.add_child(m)
	var cam := Camera3D.new()
	cam.fov = 60
	root.add_child(cam)
	cam.current = true
	for _i in 5:
		await process_frame
	for name: String in VIEWS:
		cam.global_position = VIEWS[name][0]
		cam.look_at(VIEWS[name][1])
		for _i in 3:
			await process_frame
		print("shot ", name)
		root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
	# Orbit for the GIF: frames land in <out>/orbit/.
	if args.size() > 1 and args[1] == "orbit":
		DirAccess.make_dir_recursive_absolute(out + "/orbit")
		for i in 48:
			var a := TAU * i / 48.0 + 0.4
			cam.global_position = Vector3(cos(a) * 55.0, 22.0, sin(a) * 55.0)
			cam.look_at(Vector3(0, 8, 0))
			for _i in 2:
				await process_frame
			root.get_texture().get_image().save_png("%s/orbit/%02d.png" % [out, i])
	quit()
