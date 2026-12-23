extends Control



@onready var inv: Inv = preload("res://inventory/player_inv.tres")
@onready var slots: Array = $NinePatchRect/GridContainer.get_children()

var is_open = false

func _ready():
	for i in slots.size():
		slots[i].slot_index = i
	inv.updated.connect(update_slots)
	update_slots()
	close()


func update_slots():
	for i in range(min(inv.items.size(), slots.size())):
		slots[i].update(inv.items[i], inv.get_count(i))

func _process(delta: float) -> void:
	if Input.is_action_just_pressed("i"):
		if is_open:
			close()
		else:
			open()
	
func close():
	visible = false
	is_open =false
	
func open():
	self.visible = true
	is_open = true
