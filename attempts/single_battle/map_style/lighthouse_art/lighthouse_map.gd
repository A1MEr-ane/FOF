extends Node3D

const SiegeMap := preload("../../siege_map.gd")
const ArtTerrain := preload("terrain.gd")
const Settlement := preload("settlement.gd")
const Dressing := preload("dressing.gd")
const Batches := preload("placement_batches.gd")

var dressing_batches: Batches
var land: ArtTerrain
var settlement: Settlement
var ripple_clock := -INF


func setup(map: SiegeMap, settings: Dictionary, entry_x: float) -> void:
	land = ArtTerrain.new(map, entry_x)
	dressing_batches = Batches.new()
	settlement = Settlement.new(self, land, settings, dressing_batches)
	var dressing := Dressing.new(land)
	settlement.build(map.cfg)
	land.install(self)
	dressing.install(self, settlement.opaque, dressing_batches)
	land.field.clear()


func set_ripple_clock(time: float) -> void:
	if time != ripple_clock:
		ripple_clock = time
		land.water_material.set_shader_parameter("ripple_clock", time)
