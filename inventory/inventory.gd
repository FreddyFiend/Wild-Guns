extends Resource

class_name Inv

signal updated

@export var items: Array[InvItem]
## Stack size per slot, parallel to `items`. Missing entries are treated as 1 (0 if empty).
@export var counts: Array[int]


func _sync() -> void:
	while counts.size() < items.size():
		counts.append(1 if items[counts.size()] != null else 0)


func get_count(slot: int) -> int:
	_sync()
	if slot < 0 or slot >= items.size() or items[slot] == null:
		return 0
	return counts[slot]


## How many of `item` would still fit (topping up stacks, then empty slots).
func space_for(item: InvItem) -> int:
	_sync()
	var space := 0
	for i in items.size():
		if items[i] == item:
			space += max(item.max_stack - counts[i], 0)
		elif items[i] == null:
			space += item.max_stack
	return space


## Adds `amount` of the item: fills existing stacks first, then empty slots.
## All-or-nothing: returns false and changes nothing if it doesn't all fit.
func add(item: InvItem, amount: int = 1) -> bool:
	if item == null or amount <= 0 or space_for(item) < amount:
		return false
	var remaining := amount
	# Pass 1: top up existing stacks. Pass 2: use empty slots.
	for pass_index in 2:
		for i in items.size():
			if remaining == 0:
				break
			if pass_index == 0 and items[i] != item:
				continue
			if pass_index == 1 and items[i] != null:
				continue
			var moved: int = min(item.max_stack - counts[i] if items[i] == item else item.max_stack, remaining)
			if moved <= 0:
				continue
			if items[i] == null:
				counts[i] = 0
			items[i] = item
			counts[i] += moved
			remaining -= moved
	updated.emit()
	return true


func is_full() -> bool:
	_sync()
	for i in items.size():
		if items[i] == null:
			return false
		if counts[i] < items[i].max_stack:
			return false
	return true
