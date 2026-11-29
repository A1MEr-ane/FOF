extends Node3D

const Land := preload("full_land.gd")
const Settlement := preload("full_settlement.gd")

var land: Land
var settlement: Settlement


func setup(map: Dictionary, breakable_walls: Array) -> void:
	land = Land.new(map)
	settlement = Settlement.new(land)
	settlement.install_map(self, map, breakable_walls)
	land.install(self, map)


func set_ripple_clock(time: float) -> void:
	land.water_material.set_shader_parameter("ripple_clock", time)
