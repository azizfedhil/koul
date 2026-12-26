class_name AssetLibrary
extends RefCounted
## Every swappable asset. To replace art, save a PNG under the same path.
## A missing file shows a placeholder, so new art only has to be dropped in.

## "role/name": [columns, rows, frames per second]
const ANIMS := {
	"duke/idle": [3, 2, 6.0], "duke/tax": [4, 2, 9.0], "duke/block": [4, 2, 8.0],
	"captain/idle": [3, 2, 6.0], "captain/steal": [4, 2, 8.0], "captain/block": [4, 2, 6.0],
	"assassin/idle": [3, 2, 6.0], "assassin/assassinate": [4, 2, 8.0],
	"contessa/idle": [3, 2, 6.0], "contessa/block": [4, 2, 8.0], "contessa/deflect": [4, 2, 7.0],
	"ambassador/idle": [3, 2, 6.0], "ambassador/exchange": [4, 2, 8.0], "ambassador/block": [4, 3, 9.0],
	"common/coup": [4, 2, 8.0],
	"bureaucrat/cooperation": [4, 2, 6.0], "bureaucrat/block": [4, 2, 6.0],
	"speculator/gamble": [4, 2, 6.0], "lawyer/invoice": [4, 2, 6.0],
	"socialist/redistribute": [4, 2, 6.0], "socialist/block": [4, 2, 6.0],
	"jester/disorder": [4, 2, 6.0], "jester/block": [4, 2, 6.0],
	"inquisitor/block": [4, 2, 6.0],
	"bureaucrat/idle": [3, 2, 6.0], "speculator/idle": [3, 2, 6.0],
	"lawyer/idle": [3, 2, 6.0], "socialist/idle": [3, 2, 6.0], "jester/idle": [3, 2, 6.0],
	"customsOfficer/idle": [3, 2, 6.0], "customsOfficer/action": [3, 2, 4.0],
	"inquisitor/idle": [3, 2, 6.0], "inquisitor/action": [3, 2, 4.0],
	"fx/coins_pickup": [5, 1, 8.0],
	"fx/coin_stack_collect": [4, 1, 8.0],
	"fx/hand_take_coins": [5, 1, 8.0],
	"fx/hand_give_coin": [5, 1, 8.0],
	"fx/sword_swing": [5, 1, 8.0],
	"fx/card_draw": [5, 1, 8.0],
	"fx/two_cards_draw": [5, 1, 8.0],
	"fx/deck_pickup": [5, 1, 8.0],
}


static func texture(path: String) -> Texture2D:
	return load(path) if ResourceLoader.exists(path) else null


static func table() -> Texture2D:
	return texture("res://assets/ui/table.png")


static func ui(name: String) -> Texture2D:
	return texture("res://assets/ui/%s.png" % name)


static func icon(role: String) -> Texture2D:
	return texture("res://assets/icons/%s.png" % role)


static func portrait(role: String) -> Texture2D:
	return texture("res://assets/portraits/%s.png" % role)


static func sheet(key: String) -> Texture2D:
	return texture("res://assets/anim/%s.png" % key)
