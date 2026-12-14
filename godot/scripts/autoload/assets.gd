extends Node
## Texture + animation frame cache. Every sprite in the port is a plain PNG
## loaded from res://assets, mirroring the ImageIO calls in the Java build.

var _textures: Dictionary = {}
var _frame_cache: Dictionary = {}
var _dir_cache: Dictionary = {}

const PLAYER_ROOT := "res://assets/player/"
const EFFECT_ROOT := "res://assets/effects/"


func texture(path: String) -> Texture2D:
	if path.is_empty():
		return null
	if _textures.has(path):
		return _textures[path]
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	_textures[path] = tex
	return tex


## Loads folder/1.png .. folder/count.png, skipping holes so an incomplete
## animation never produces a null frame.
func frames(folder: String, count: int, start: int = 1) -> Array:
	var key := "%s|%d|%d" % [folder, count, start]
	if _frame_cache.has(key):
		return _frame_cache[key]
	var out: Array = []
	for i in range(start, start + count):
		var tex := texture(folder + str(i) + ".png")
		if tex != null:
			out.append(tex)
	_frame_cache[key] = out
	return out


func files_in(folder: String, suffix: String = ".png") -> Array:
	var key := folder + "|" + suffix
	if _dir_cache.has(key):
		return _dir_cache[key]
	var out: Array = []
	var dir := DirAccess.open(folder)
	if dir != null:
		dir.list_dir_begin()
		var name := dir.get_next()
		while name != "":
			if not dir.current_is_dir() and name.ends_with(suffix) and not name.begins_with("._"):
				out.append(folder.path_join(name))
			name = dir.get_next()
		dir.list_dir_end()
	out.sort()
	_dir_cache[key] = out
	return out


const EFFECT_SETS := {
	"fireball": [
		"fire_effect_sliced_tiles/tiles/group2/r04_c07.png",
		"fire_effect_sliced_tiles/tiles/group2/r04_c08.png",
	],
	"conquer": [
		"fire_effect_sliced_tiles/tiles/group4/r05_c14.png",
		"fire_effect_sliced_tiles/tiles/group4/r05_c15.png",
		"fire_effect_sliced_tiles/tiles/group4/r05_c16.png",
		"fire_effect_sliced_tiles/tiles/group4/r05_c17.png",
	],
	"heal": [
		"green_effect_sliced_tiles/tiles/group3/r06_c10.png",
		"green_effect_sliced_tiles/tiles/group3/r06_c11.png",
		"green_effect_sliced_tiles/tiles/group3/r06_c12.png",
	],
	"mage_basic": [
		"purple_effect_sliced_tiles/tiles/group5/r09_c19.png",
		"purple_effect_sliced_tiles/tiles/group5/r09_c20.png",
		"purple_effect_sliced_tiles/tiles/group5/r09_c21.png",
		"purple_effect_sliced_tiles/tiles/group5/r09_c22.png",
	],
	"fire_burst_a": [
		"fire_effect_sliced_tiles/tiles/group2/r05_c07.png",
		"fire_effect_sliced_tiles/tiles/group2/r05_c08.png",
	],
	"fire_burst_b": [
		"fire_effect_sliced_tiles/tiles/group3/r05_c10.png",
		"fire_effect_sliced_tiles/tiles/group3/r05_c11.png",
		"fire_effect_sliced_tiles/tiles/group3/r05_c12.png",
	],
	"fire_burst_c": [
		"fire_effect_sliced_tiles/tiles/group3/r06_c12.png",
		"fire_effect_sliced_tiles/tiles/group3/r06_c11.png",
		"fire_effect_sliced_tiles/tiles/group3/r06_c10.png",
	],
	"purple_burst": [
		"purple_effect_sliced_tiles/tiles/group4/r08_c14.png",
		"purple_effect_sliced_tiles/tiles/group4/r08_c15.png",
	],
	"purple_ring": [
		"purple_effect_sliced_tiles/tiles/group4/r04_c14.png",
		"purple_effect_sliced_tiles/tiles/group4/r04_c15.png",
		"purple_effect_sliced_tiles/tiles/group4/r04_c16.png",
		"purple_effect_sliced_tiles/tiles/group4/r04_c17.png",
	],
	"thunderclap": [
		"pixelfx/lightning/thunderclap/frames/thunderclap_000.png",
		"pixelfx/lightning/thunderclap/frames/thunderclap_001.png",
		"pixelfx/lightning/thunderclap/frames/thunderclap_002.png",
		"pixelfx/lightning/thunderclap/frames/thunderclap_003.png",
		"pixelfx/lightning/thunderclap/frames/thunderclap_004.png",
		"pixelfx/lightning/thunderclap/frames/thunderclap_005.png",
		"pixelfx/lightning/thunderclap/frames/thunderclap_006.png",
		"pixelfx/lightning/thunderclap/frames/thunderclap_007.png",
		"pixelfx/lightning/thunderclap/frames/thunderclap_008.png",
		"pixelfx/lightning/thunderclap/frames/thunderclap_009.png",
		"pixelfx/lightning/thunderclap/frames/thunderclap_010.png",
		"pixelfx/lightning/thunderclap/frames/thunderclap_011.png",
		"pixelfx/lightning/thunderclap/frames/thunderclap_012.png",
		"pixelfx/lightning/thunderclap/frames/thunderclap_013.png",
		"pixelfx/lightning/thunderclap/frames/thunderclap_014.png",
		"pixelfx/lightning/thunderclap/frames/thunderclap_015.png",
		"pixelfx/lightning/thunderclap/frames/thunderclap_016.png",
		"pixelfx/lightning/thunderclap/frames/thunderclap_017.png",
		"pixelfx/lightning/thunderclap/frames/thunderclap_018.png",
		"pixelfx/lightning/thunderclap/frames/thunderclap_019.png",
		"pixelfx/lightning/thunderclap/frames/thunderclap_020.png",
		"pixelfx/lightning/thunderclap/frames/thunderclap_021.png",
		"pixelfx/lightning/thunderclap/frames/thunderclap_022.png",
		"pixelfx/lightning/thunderclap/frames/thunderclap_023.png",
		"pixelfx/lightning/thunderclap/frames/thunderclap_024.png",
		"pixelfx/lightning/thunderclap/frames/thunderclap_025.png",
		"pixelfx/lightning/thunderclap/frames/thunderclap_026.png",
		"pixelfx/lightning/thunderclap/frames/thunderclap_027.png",
		"pixelfx/lightning/thunderclap/frames/thunderclap_028.png",
		"pixelfx/lightning/thunderclap/frames/thunderclap_029.png",
		"pixelfx/lightning/thunderclap/frames/thunderclap_030.png",
		"pixelfx/lightning/thunderclap/frames/thunderclap_031.png",
		"pixelfx/lightning/thunderclap/frames/thunderclap_032.png",
		"pixelfx/lightning/thunderclap/frames/thunderclap_033.png",
		"pixelfx/lightning/thunderclap/frames/thunderclap_034.png",
		"pixelfx/lightning/thunderclap/frames/thunderclap_035.png",
		"pixelfx/lightning/thunderclap/frames/thunderclap_036.png",
		"pixelfx/lightning/thunderclap/frames/thunderclap_037.png",
		"pixelfx/lightning/thunderclap/frames/thunderclap_038.png",
		"pixelfx/lightning/thunderclap/frames/thunderclap_039.png",
		"pixelfx/lightning/thunderclap/frames/thunderclap_040.png",
		"pixelfx/lightning/thunderclap/frames/thunderclap_041.png",
		"pixelfx/lightning/thunderclap/frames/thunderclap_042.png",
		"pixelfx/lightning/thunderclap/frames/thunderclap_043.png",
		"pixelfx/lightning/thunderclap/frames/thunderclap_044.png",
		"pixelfx/lightning/thunderclap/frames/thunderclap_045.png",
		"pixelfx/lightning/thunderclap/frames/thunderclap_046.png",
		"pixelfx/lightning/thunderclap/frames/thunderclap_047.png",
		"pixelfx/lightning/thunderclap/frames/thunderclap_048.png",
		"pixelfx/lightning/thunderclap/frames/thunderclap_049.png",
		"pixelfx/lightning/thunderclap/frames/thunderclap_050.png",
		"pixelfx/lightning/thunderclap/frames/thunderclap_051.png",
		"pixelfx/lightning/thunderclap/frames/thunderclap_052.png",
		"pixelfx/lightning/thunderclap/frames/thunderclap_053.png",
		"pixelfx/lightning/thunderclap/frames/thunderclap_054.png",
		"pixelfx/lightning/thunderclap/frames/thunderclap_055.png",
		"pixelfx/lightning/thunderclap/frames/thunderclap_056.png",
		"pixelfx/lightning/thunderclap/frames/thunderclap_057.png",
	],
}


## Sliced effect sheets already live as numbered PNGs in assets/effects.
## Effects without an explicit EFFECT_SETS entry fall back to the numbered
## frames exported under assets/effects/pixelfx/<category>/<name>/frames/.
## Names with a category ("fire/meteor") use that path directly; bare names
## ("electrified") keep resolving under the lightning folder.
func effect_frames(name: String) -> Array:
	var key := "effect|" + name
	if _frame_cache.has(key):
		return _frame_cache[key]
	var out: Array = []
	var set: Array = EFFECT_SETS.get(name, [])
	if not set.is_empty():
		for rel in set:
			var tex := texture(EFFECT_ROOT + rel)
			if tex != null:
				out.append(tex)
	else:
		var folder := EFFECT_ROOT + "pixelfx/" + name + "/frames/"
		if not name.contains("/"):
			folder = EFFECT_ROOT + "pixelfx/lightning/" + name + "/frames/"
		for path in files_in(folder):
			var tex := texture(path)
			if tex != null:
				out.append(tex)
	_frame_cache[key] = out
	return out


func walk_frames(asset: String, direction: String) -> Array:
	return frames(PLAYER_ROOT + asset + "/standard/walk/" + _cardinal(direction) + "/", 9)


func hurt_frames(asset: String) -> Array:
	return frames(PLAYER_ROOT + asset + "/standard/hurt/up/", 6)


func player_walk(direction: String) -> Array:
	return frames(PLAYER_ROOT + "sword_animations/standard/walk/" + _cardinal(direction) + "/", 9)


func player_attack(direction: String) -> Array:
	return frames(PLAYER_ROOT + "sword_animations/custom/slash_oversize/" + _cardinal(direction) + "/", 6)


func player_hurt() -> Array:
	return frames(PLAYER_ROOT + "sword_animations/standard/hurt/up/", 6)


func hero_walk(asset: String, direction: String) -> Array:
	return frames(PLAYER_ROOT + asset + "/standard/walk/" + _cardinal(direction) + "/", 9)


func hero_attack(asset: String, direction: String) -> Array:
	var slash := frames(PLAYER_ROOT + asset + "/custom/slash_oversize/" + _cardinal(direction) + "/", 6)
	if not slash.is_empty():
		return slash
	return frames(PLAYER_ROOT + asset + "/custom/thrust_oversize/" + _cardinal(direction) + "/", 8)


func hero_hurt(asset: String) -> Array:
	return frames(PLAYER_ROOT + asset + "/standard/hurt/up/", 6)


func enemy_frames(asset: String, kind: String, direction: String) -> Array:
	var dir_name := _cardinal(direction)
	match kind:
		"walk":
			return frames(PLAYER_ROOT + asset + "/custom/walk_128/" + dir_name + "/", 9)
		"slash":
			return frames(PLAYER_ROOT + asset + "/custom/slash_128/" + dir_name + "/", 6)
		"thrust":
			return frames(PLAYER_ROOT + asset + "/custom/thrust_oversize/" + dir_name + "/", 8)
		"shoot":
			return frames(PLAYER_ROOT + asset + "/standard/shoot/" + dir_name + "/", 13)
		"hurt":
			return frames(PLAYER_ROOT + asset + "/standard/hurt/up/", 6)
	return []


func _cardinal(direction: String) -> String:
	match direction:
		"upLeft", "downLeft", "left":
			return "left"
		"upRight", "downRight", "right":
			return "right"
		"up":
			return "up"
		_:
			return "down"


func clear_cache() -> void:
	_textures.clear()
	_frame_cache.clear()
	_dir_cache.clear()
