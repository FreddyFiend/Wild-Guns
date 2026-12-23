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


func has_item(id: String) -> bool:
	for item in items:
		if item != null and item.id == id:
			return true
	return false


## Total amount of an item (by its id) across all stacks.
func count_of(id: String) -> int:
	_sync()
	var total := 0
	for i in items.size():
		if items[i] != null and items[i].id == id:
			total += counts[i]
	return total


## Removes `amount` of an item (by id), taking from the last stacks first.
## All-or-nothing: returns false and changes nothing if there isn't enough.
func remove_item(id: String, amount: int = 1) -> bool:
	if amount <= 0 or count_of(id) < amount:
		return false
	var remaining := amount
	for i in range(items.size() - 1, -1, -1):
		if remaining == 0:
			break
		if items[i] == null or items[i].id != id:
			continue
		var taken: int = min(counts[i], remaining)
		counts[i] -= taken
		remaining -= taken
		if counts[i] <= 0:
			items[i] = null
			counts[i] = 0
	updated.emit()
	return true


## Removes `amount` from one specific slot (e.g. when eating from the UI).
func remove_at(slot: int, amount: int = 1) -> bool:
	_sync()
	if slot < 0 or slot >= items.size() or items[slot] == null or counts[slot] < amount:
		return false
	counts[slot] -= amount
	if counts[slot] <= 0:
		items[slot] = null
		counts[slot] = 0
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
