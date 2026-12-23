extends Panel

## Which inventory slot this is (set by inv_ui.gd).
var slot_index := -1

@onready var item_visuals: Sprite2D = $CenterContainer/Panel/item_display
@onready var count_label: Label = $CountLabel

func _gui_input(event: InputEvent) -> void:
	# Click (or right-click) an item in the open inventory to eat it
	if event is InputEventMouseButton and event.pressed \
			and (event.button_index == MOUSE_BUTTON_LEFT or event.button_index == MOUSE_BUTTON_RIGHT):
		var player = get_tree().get_first_node_in_group("player")
		if player and player.has_method("eat_slot"):
			player.eat_slot(slot_index)
		accept_event()


func update(item: InvItem, count: int = 1):
	if !item:
		item_visuals.visible = false
		count_label.visible = false
	else:
		item_visuals.visible = true
		item_visuals.texture = item.texture
		count_label.visible = count > 1
		count_label.text = str(count)
