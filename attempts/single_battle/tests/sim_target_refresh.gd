extends SceneTree
## godot --headless --path . --script res://attempts/single_battle/tests/sim_target_refresh.gd

class Scenario extends "res://attempts/single_battle/tests/behavior_scenario.gd":
	func verify() -> void:
		make_world()
		var ghost = add("ghost", 0, cell(28, 35), "coast")
		var shield = add("shield", 1, cell(29, 35), "coast")
		var replacement = add("shield", 1, cell(31, 35), "coast")
		w.rebuild_spatial()
		var phase: int = ghost.sense_phase
		w.sense_phase = (phase + 1) % w.sense_steps
		ghost.sense()
		check(ghost.enemy == null, "未到错相节拍时不执行常规索敌")
		ghost.deal_damage({"damage": 0.01, "knockback": 0.0, "stun": 0.0, "dir": Vector3.ZERO, "source": shield})
		ghost.tick(float(w.params.simulation.step))
		check(ghost.enemy == shield, "感知之后受击，应在本步行动前立刻刷新目标")
		shield.die(null)
		ghost.tick(float(w.params.simulation.step))
		check(ghost.enemy == replacement and ghost.enemy_dist < 1.0e6, "锁定目标死亡，应当步切换到仍可见的敌人")
		check(ghost.sense_phase == phase, "事件刷新不移动常规感知相位")
		dispose()


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var scenario := Scenario.new()
	scenario.verify()
	for failure in scenario.failures:
		printerr(failure)
	print("T103 TARGET REFRESH: %d checks, %d failures" % [scenario.checked, scenario.failures.size()])
	quit(0 if scenario.failures.is_empty() else 1)
