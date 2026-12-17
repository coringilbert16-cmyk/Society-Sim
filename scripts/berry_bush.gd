extends Node3D

@export var berries_remaining := 5

func harvest(requested_amount: int = 1) -> int:
	var gathered := mini(maxi(requested_amount, 0), berries_remaining)
	berries_remaining -= gathered
	if berries_remaining == 0:
		visible = false
	return gathered
