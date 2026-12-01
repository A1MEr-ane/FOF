extends Node3D

const SiegeMap := preload("../../siege_map.gd")
const ArtTerrain := preload("terrain.gd")
const Settlement := preload("settlement.gd")
const Dressing := preload("dressing.gd")

var land: ArtTerrain
var settlement: Settlement


func setup(map: SiegeMap, settings: Dictionary) -> void:
	land = ArtTerrain.new(map)
	settlement = Settlement.new(self, land, settings)
	var dressing := Dressing.new(land)
	settlement.build(map.cfg)
	land.install(self)
	dressing.install(self, settlement.opaque)
	land.field.clear()


func set_ripple_clock(time: float) -> void:
	land.water_material.set_shader_parameter("ripple_clock", time)
