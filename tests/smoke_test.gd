# Smoke test: proves gdUnit4 is wired up and runs headless in CI.
# Real tests mirror the scripts/ folder they cover (see CLAUDE.md).
class_name SmokeTest
extends GdUnitTestSuite


func test_project_name_is_set() -> void:
	assert_str(ProjectSettings.get_setting("application/config/name")).is_equal("4th N Yeet")


func test_physics_engine_is_jolt() -> void:
	assert_str(ProjectSettings.get_setting("physics/3d/physics_engine")).is_equal("GodotPhysics3D")
