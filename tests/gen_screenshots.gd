extends SceneTree

## 生成碎岩与门开合动画的运行截图（240×160）。

const SAVE_DIR := "res://screenshots/"

func _init() -> void:
	await _run()
	quit()

func _snap(node: Node, name: String) -> void:
	await process_frame
	await process_frame
	var tex := node.get_viewport().get_texture()
	if tex == null:
		return
	var img := tex.get_image()
	img.save_png(SAVE_DIR + name + ".png")
	print("saved ", name)

func _mk(root: Node) -> Node:
	var ps := load("res://scenes/overworld.tscn") as PackedScene
	var ow := ps.instantiate()
	ow.set("use_input", false)
	ow.set("change_scene_on_close", false)
	ow.set("run_map_scripts", false)
	ow.set("start_map_name", "")
	root.add_child(ow)
	return ow

func _run() -> void:
	var root := get_root()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SAVE_DIR))

	# ---- 碎岩：Route111 面对岩石动画各相位 ----
	var ow := _mk(root)
	await process_frame
	await process_frame
	ow.call("start_map", "Route111", {"x": 18, "y": 100, "dir": 1})
	ow.call("step_frames", 14)
	ow.call("set_has_rock_smash", true)
	ow.call("clear_rock_smash_rolls")
	ow.call("set_rock_smash_rolls", [319, 0, 0])
	ow.call("use_rock_smash")
	ow.call("step_frames", 4)
	await _snap(ow, "134_rock_smash_start")
	ow.call("step_frames", 12)
	await _snap(ow, "135_rock_smash_break")
	ow.call("step_frames", 16)
	await _snap(ow, "136_rock_smash_encounter")
	ow.call("clear_rock_smash_rolls")
	ow.queue_free()
	await process_frame

	# ---- 门动画：PetalburgCity 民宅开门各相位 ----
	var ow2 := _mk(root)
	await process_frame
	await process_frame
	ow2.call("start_map", "PetalburgCity", {"x": 10, "y": 20, "dir": 2})
	ow2.call("step_frames", 14)
	ow2.call("set_held_dir", 2)
	ow2.call("step_frames", 2)
	ow2.call("set_held_dir", 0)
	await _snap(ow2, "137_door_open_start")
	ow2.call("step_frames", 6)
	await _snap(ow2, "138_door_open_mid")
	ow2.call("step_frames", 6)
	await _snap(ow2, "139_door_open_done")
	ow2.queue_free()
	await process_frame
