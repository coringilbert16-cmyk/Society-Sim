class_name CharacterState
extends Resource

## Mutable, time-dependent condition of an individual.
## These values are deliberately separate from the individual's innate traits.

@export var needs: Dictionary = {}
@export var emotions: Dictionary = {}
@export var stress: float = 0.0
@export var fatigue: float = 0.0
@export var injuries: Array[Dictionary] = []
