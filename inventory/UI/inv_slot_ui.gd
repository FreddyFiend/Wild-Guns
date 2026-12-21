extends Panel

@onready var item_visuals: Sprite2D = $CenterContainer/Panel/item_display
@onready var count_label: Label = $CountLabel

func update(item: InvItem, count: int = 1):
	if !item:
		item_visuals.visible = false
		count_label.visible = false
	else:
		item_visuals.visible = true
		item_visuals.texture = item.texture
		count_label.visible = count > 1
		count_label.text = str(count)
