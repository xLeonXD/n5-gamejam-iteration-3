extends Node


@export var money:Array[int] = [250,250]
@export var orange_juice:Array[int]= [0,0]
@export var orange_juice_limit:Array[int] = [100,100]

func add_orange_juice(player_id:int,amount:int) -> void:
	orange_juice[player_id] = orange_juice[player_id] + amount
	if orange_juice[player_id] > orange_juice_limit[player_id]:
		orange_juice[player_id] = orange_juice_limit[player_id]

func get_orange_juice(player_id:int) -> int:
	return orange_juice[player_id]

func add_money(player_id:int,amount:int) -> void:
	money[player_id] = money[player_id] + amount

func get_money(player_id:int) -> int:
	return money[player_id]

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	pass # Replace with function body.


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	pass
