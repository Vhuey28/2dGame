extends Node
## Global constants shared by every system. Mirrors my2Dgame/GamePanel.java.

const TILE_SIZE := 48
const ORIGINAL_TILE_SIZE := 16
const SCALE := 3
const SCREEN_WIDTH := 768
const SCREEN_HEIGHT := 576
const MAX_WORLD_COL := 800
const MAX_WORLD_ROW := 310
const WORLD_WIDTH := MAX_WORLD_COL * TILE_SIZE
const WORLD_HEIGHT := MAX_WORLD_ROW * TILE_SIZE

const FPS := 60
const CHASE_RANGE := 250.0
const PLAYER_SPEED := 5.0

# Palette used across the HUD and menus (kept close to the Swing colours).
const GOLD := Color("e1be69")
const PARCHMENT := Color("e8e8e0")
const INK := Color("0c1218")
const PANEL := Color(0.054, 0.086, 0.118, 0.92)
const PANEL_BORDER := Color("705b3c")
const MUTED := Color("aab4bc")
const HP_COLOR := Color("c94f45")
const STAMINA_COLOR := Color("d8b449")
const MANA_COLOR := Color("4a86c9")

# Map registry used by the world and the campaign.
const MAPS := {
	"map1.txt": {"title": "Greenfield", "sheet": ""},
	"map2.txt": {"title": "Forest Road", "sheet": ""},
	"map3.txt": {"title": "Cave Mouth", "sheet": ""},
	"map4.txt": {"title": "Old Ruins", "sheet": ""},
	"map5.txt": {"title": "Tower Approach", "sheet": ""},
	"mapA.txt": {"title": "Settlement", "sheet": "res://assets/maps/mapA/spritesheet.png"},
	"forest.tmx": {"title": "Deep Forest", "sheet": "res://assets/maps/forest/spritesheet.png"},
	"home.txt": {"title": "Home", "sheet": "res://assets/maps/home/spritesheet.png"},
}

enum GameMode { SANDBOX, CAMPAIGN, SURVIVAL }
enum GameLayer { OVERWORLD, WORLD_MAP, DEPLOYMENT, BATTLE }
enum MenuStage { MODE_SELECT, SANDBOX_CHOICE, ALLY_YES_NO, ALLY_TYPE, HERO_CHOICE, READY }
enum AllyChoice { NONE, MELEE_ONLY, ARCHER_ONLY, BOTH }
enum SurvivalHeroChoice { NONE, WARRIOR, MAGE, WARRIOR_ALLY, MAGE_ALLY }

const ALLY_LABELS := ["None", "Melee", "Archers", "Balanced"]
const HERO_LABELS := ["No Hero", "Play Warrior", "Play Mage", "Warrior Ally", "Mage Ally"]


func mode_name(mode: int) -> String:
	match mode:
		GameMode.CAMPAIGN:
			return "Campaign"
		GameMode.SURVIVAL:
			return "Survival"
		_:
			return "Sandbox"


func hero_choice_label(choice: int) -> String:
	return HERO_LABELS[clampi(choice, 0, HERO_LABELS.size() - 1)]


func ally_choice_label(choice: int) -> String:
	return ALLY_LABELS[clampi(choice, 0, ALLY_LABELS.size() - 1)]
