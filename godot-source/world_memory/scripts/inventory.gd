class_name Inventory
extends RefCounted
## 36 slots; slots 0..8 are the hotbar.

const SIZE := 36

var ids := PackedInt32Array()
var counts := PackedInt32Array()


func _init() -> void:
	ids.resize(SIZE)
	counts.resize(SIZE)


func can_add(id: int, n: int) -> bool:
	var room := 0
	var m := Items.max_stack(id)
	for i in SIZE:
		if ids[i] == 0:
			room += m
		elif ids[i] == id:
			room += m - counts[i]
	return room >= n


## Returns how many did not fit.
func add(id: int, n: int) -> int:
	var m := Items.max_stack(id)
	for i in SIZE:
		if ids[i] == id and counts[i] < m:
			var t := mini(n, m - counts[i])
			counts[i] += t
			n -= t
			if n == 0:
				return 0
	for i in SIZE:
		if ids[i] == 0:
			var t := mini(n, m)
			ids[i] = id
			counts[i] = t
			n -= t
			if n == 0:
				return 0
	return n


func count_of(id: int) -> int:
	var c := 0
	for i in SIZE:
		if ids[i] == id:
			c += counts[i]
	return c


func remove(id: int, n: int) -> bool:
	if count_of(id) < n:
		return false
	for i in SIZE:
		if ids[i] == id:
			var t := mini(n, counts[i])
			counts[i] -= t
			n -= t
			if counts[i] == 0:
				ids[i] = 0
			if n == 0:
				break
	return true


func take_one(i: int) -> void:
	counts[i] -= 1
	if counts[i] <= 0:
		counts[i] = 0
		ids[i] = 0
