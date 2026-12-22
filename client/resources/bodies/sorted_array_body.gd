class_name SortedArrayBody
extends Body
## An array of distinct whole numbers in increasing order, and a `target` that is one of them.

@export var length: int = 15
@export var min_value: int = 1
## Must leave room for `length` distinct values.
@export var max_value: int = 99


func generate(rng: RandomNumberGenerator) -> Dictionary:
	var pool: Array = range(min_value, max_value + 1)
	var count := mini(length, pool.size())
	# A partial shuffle: the first `count` of the pool, picked without repeats, then sorted.
	for i in count:
		var j := rng.randi_range(i, pool.size() - 1)
		var picked: int = pool[j]
		pool[j] = pool[i]
		pool[i] = picked
	var picked_values: Array = pool.slice(0, count)
	picked_values.sort()
	var target: int = picked_values[rng.randi_range(0, count - 1)]
	return {"kind": "sorted_array", "values": picked_values, "target": target}


func values(body: Dictionary) -> Array:
	return body.get("values", [])
