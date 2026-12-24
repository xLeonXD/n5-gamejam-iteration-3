
extends Control

@onready var p1_money: Label = $player_panel_1/money
@onready var p1_oj: Label = $player_panel_1/orange_juice

@onready var p2_money: Label = $player_panel_2/money
@onready var p2_oj: Label = $player_panel_2/orange_juice



func _process(_delta: float) -> void:
	p1_money.text = "Player 1 Money: $" + str(GameManager.get_money(0))
	p1_oj.text = "Player 1 Orange Juice: " + str(GameManager.get_orange_juice(0))

	p2_money.text = "Player 2 Money: $" + str(GameManager.get_money(1))
	p2_oj.text = "Player 2 Orange Juice: " + str(GameManager.get_orange_juice(1))
