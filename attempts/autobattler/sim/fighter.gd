extends RefCounted

var id: int
var squad: int
var kind: String
var stars: int
var side: int
var pos: Vector2
var facing: Vector2
var impulse := Vector2.ZERO
var hp: float
var max_hp: float
var attack: float
var interval: float
var reach: float
var speed: float
var spec: Dictionary
var ranged: bool
var anchored: bool
var mass: float
var arrow_block: float
var damage_reduction := 0.0
var target := -1
var focus := 0
var next_target: int
var cooldown: float
var last_attack := -1000
var last_hurt := -1000
var death_tick := -1
var leap_tick := -1
var leap_done := false
var leap_bonus := 1.0
var charge_ready: bool
var revived := false
var collided := false
var moving := false
var burn := 0
var burn_owner := -1
var burn_expires := 0
var burn_next := 0
