extends Node2D

const MapGenerator = preload("res://map_generator.gd")

## 0 = a new random town every run. Set a number to always get the same town.
@export var map_seed := 0

@onready var playerPath = load("res://player/player.tscn")


func _ready():
	var seed_value = map_seed if map_seed != 0 else randi()
	var start = MapGenerator.new().generate(self, seed_value)
	var player = get_node_or_null("Player")
	if player:
		player.position = start


func remove_player():
	var player = get_node("Player")
	remove_child(player)
	player.queue_free()


func add_player(driving_car: CharacterBody2D):
	var player = playerPath.instantiate()
	player.position = driving_car.transform.origin - driving_car.transform.y * 24
	add_child(player)
