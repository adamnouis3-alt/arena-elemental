extends Node3D

const Pines := preload("res://landscape/solidity_pines.gd")
const Rocks := preload("res://landscape/solidity_rocks.gd")
const Stones := preload("res://landscape/solidity_stones.gd")

var pebbles: Stones
var rock_counts: Dictionary
var far_trunks: int

func install(world, landscape: Node3D) -> void:
	name = "SolidezDelValle"
	far_trunks = Pines.install(world,landscape)
	if landscape.ecology != null:
		far_trunks += landscape.ecology.register_trunks(world)
	rock_counts = Rocks.install(world,landscape)
	pebbles = Stones.new()
	add_child(pebbles)
	pebbles.install(world)
	print("ELEMENTAL_SOLIDEZ ",rock_counts," pinos_lejanos=",far_trunks," piedras=",pebbles.stones.size())


func tick(world, dt: float, previous: Vector3) -> void:
	pebbles.tick(world,dt,previous)
