class_name Locale
extends RefCounted

## Lightweight FR / EN localization helper for Kemet V1.
## French is the primary source language; when TranslationServer locale starts with "en",
## UI strings, items, buildings, technologies, achievements, and edicts resolve to English.

const ITEM_EN: Dictionary = {
	&"clay": "Clay",
	&"brick": "Brick",
	&"limestone": "Limestone",
	&"cut_stone": "Cut Stone",
	&"polished_stone": "Polished Stone",
	&"papyrus_reed": "Papyrus Reeds",
	&"papyrus_scroll": "Papyrus Scroll",
	&"water": "Water",
	&"wheat": "Wheat",
	&"flour": "Flour",
	&"bread": "Bread",
	&"beer": "Beer",
	&"ration": "Ration",
	&"dates": "Dates",
	&"fish": "Fish",
	&"flax": "Flax",
	&"linen": "Linen",
	&"rope": "Rope",
	&"sailcloth": "Sailcloth",
	&"timber": "Timber",
	&"planks": "Planks",
	&"sand": "Fine Sand",
	&"mortar": "Mortar",
	&"pigment": "Pigment",
	&"ink": "Royal Ink",
	&"copper_ore": "Copper Ore",
	&"copper_ingot": "Copper Ingot",
	&"tin_ore": "Tin Ore",
	&"bronze_ingot": "Bronze Ingot",
	&"tools": "Tools",
	&"gold_ore": "Gold Ore",
	&"gold_bar": "Gold Bar",
	&"jewelry": "Royal Jewelry",
	&"wheels": "Cart Wheels",
	&"pottery": "Pottery",
	&"incense": "Incense",
}

const BUILDING_EN: Dictionary = {
	&"clay_extractor": "Clay Pit",
	&"brick_workshop": "Brickyard",
	&"brick_workshop_t2": "Brickyard II",
	&"limestone_quarry": "Limestone Quarry",
	&"stone_mason": "Stone Mason",
	&"stone_mason_t2": "Stone Mason II",
	&"stone_polisher": "Stone Polisher",
	&"reed_harvester": "Reed Harvester",
	&"scribe_workshop": "Scribe Workshop",
	&"scribe_workshop_t2": "Scribe Workshop II",
	&"water_pump": "Water Station",
	&"wheat_field": "Wheat Field",
	&"grain_mill": "Grain Mill",
	&"bakery": "Bakery & Brewery",
	&"bakery_t2": "Bakery & Brewery II",
	&"date_grove": "Date Palm Grove",
	&"fishery": "Nile Fishery",
	&"flax_field": "Flax Field",
	&"loom_workshop": "Loom Workshop",
	&"rope_maker": "Rope Maker",
	&"sailmaker": "Sailmaker",
	&"timber_camp": "Timber Camp",
	&"sawmill": "Sawmill",
	&"sand_dredger": "Sand Dredger",
	&"mortar_mixer": "Mortar Mixer",
	&"ink_workshop": "Ink Workshop",
	&"copper_mine": "Copper Mine",
	&"copper_smelter": "Copper Smelter",
	&"tin_mine": "Tin Mine",
	&"bronze_foundry": "Bronze Foundry",
	&"toolmaker": "Toolmaker",
	&"gold_mine": "Gold Mine",
	&"gold_refinery": "Gold Refinery",
	&"jeweler": "Royal Jeweler",
	&"wheelwright": "Wheelwright",
	&"warehouse": "Warehouse",
	&"river_port": "River Port",
	&"house_of_life": "House of Life",
	&"survey_obelisk": "Survey Obelisk",
	&"worker_hut": "Workers' Hut",
	&"artisan_house": "Artisans' Residence",
	&"noble_villa": "Noble Villa",
	&"city_well": "City Well",
	&"bazaar": "Bazaar",
	&"shrine_of_maat": "Shrine of Ma'at",
	&"royal_garden": "Royal Garden",
	&"sphinx_statue": "Sphinx Statue",
	&"royal_basin": "Royal Basin",
	&"watchtower": "Watchtower",
	&"garrison_post": "Garrison Post",
	&"mastaba": "Royal Mastaba",
	&"step_pyramid": "Step Pyramid",
	&"great_pyramid": "The Great Pyramid",
	&"grand_obelisk": "Grand Obelisk",
	&"solar_temple": "Temple of Ra",
	&"royal_palace": "Royal Palace",
}

const FR_TO_EN: Dictionary = {
	# Main Menu
	"LES CHEMINS DU NIL": "PATHS OF THE NILE",
	"Continuer": "Continue",
	"Nouvelle partie": "New Game",
	"Options": "Options",
	"Crédits": "Credits",
	"Quitter": "Quit",
	"Paisible": "Peaceful",
	"Standard": "Standard",
	"Difficile": "Hard",
	"Vallée classique": "Classic Valley",
	"Delta fertile": "Fertile Delta",
	"Désert aride": "Arid Desert",
	"Graine du monde (aléatoire)": "World Seed (random)",
	"Laissez vide pour un monde aléatoire, ou saisissez un nombre / mot-clé.": "Leave empty for a random world, or enter a number / keyword.",
	"Aléa": "Rand",
	"Générer une graine aléatoire": "Generate a random seed",
	"Fonder la cité": "Found the City",
	"Retour": "Back",
	"Aucune sauvegarde disponible.": "No save file available.",
	"Hauts Faits Pharaoniques": "Pharaonic Achievements",
	"Fermer": "Close",
	"Accompli": "Unlocked",
	"Verrouillé": "Locked",

	# Options Menu
	"Général": "General",
	"Contrôles & Clavier": "Controls & Keyboard",
	"AFFICHAGE": "DISPLAY",
	"Langue": "Language",
	"Mode d'affichage": "Display Mode",
	"Fenêtré": "Windowed",
	"Sans bordure": "Borderless",
	"Plein écran": "Fullscreen",
	"Échelle de l'interface": "UI Scale",
	"AUDIO": "AUDIO",
	"Volume général": "Master Volume",
	"Musique": "Music",
	"Effets sonores": "Sound Effects",
	"Alertes sonores de production": "Production Audio Alerts",
	"CAMÉRA": "CAMERA",
	"Vitesse de la caméra": "Camera Speed",
	"PARTIE": "GAMEPLAY",
	"Sauvegarde automatique (à chaque palier du monument)": "Auto-save (at each monument tier)",
	"Appliquer": "Apply",
	"Réinitialiser": "Reset",
	"Cliquez sur une touche pour la modifier (les flèches restent toujours actives).": "Click any key to rebind it (arrow keys always remain active).",
	"Appuyez sur la nouvelle touche souhaitée (Échap pour annuler)...": "Press the desired new key (Esc to cancel)...",
	"Appuyez...": "Press key...",

	# Keybinding Labels
	"Haut (déplacement)": "Move Up",
	"Bas (déplacement)": "Move Down",
	"Gauche (déplacement)": "Move Left",
	"Droite (déplacement)": "Move Right",
	"Interagir / Récolter": "Interact / Gather",
	"Arbre des technologies": "Tech Tree",
	"Tableau de bord impérial": "Imperial Dashboard",
	"Inventaire des ressources": "Resource Inventory",
	"Centrer sur le Monument": "Focus Monument",
	"Pipette (copier bâtiment)": "Pipette (Copy Building)",
	"Afficher / Masquer minicarte": "Toggle Minimap",
	"Déplacer bâtiment / Monument": "Relocate Building / Monument",
	"Outil de démolition": "Demolish Tool",
	"Aide & Raccourcis": "Help & Shortcuts",

	# Pause Menu
	"Partie en pause": "Game Paused",
	"Reprendre": "Resume",
	"Sauvegarder": "Save",
	"Charger": "Load",
	"Aide & raccourcis (F1)": "Help & Shortcuts (F1)",
	"Menu principal": "Main Menu",
	"Lancer une nouvelle partie ?\nLa progression non sauvegardée sera perdue.": "Start a new game?\nUnsaved progress will be lost.",
	"Retourner au menu principal ?\nDes modifications n'ont pas été sauvegardées.": "Return to the main menu?\nUnsaved changes will be lost.",
	"Quitter Kemet ?\nDes modifications n'ont pas été sauvegardées.": "Quit Kemet?\nUnsaved changes will be lost.",
	"Confirmer": "Confirm",
	"Annuler": "Cancel",

	# Achievements
	"Architecte Éclair": "Lightning Architect",
	"Achever la Grande Pyramide en moins de 120 minutes de jeu.": "Complete the Great Pyramid in under 120 minutes of play.",
	"Règne d'Airain": "Iron Reign",
	"Achever la Grande Pyramide en Mode Difficile.": "Complete the Great Pyramid in Hard Mode.",
	"Seigneur des Deux Rives": "Lord of the Two Banks",
	"Bâtir au moins 12 édifices opérationnels sur la Rive Ouest et transporter 500 cargaisons par bateaux.": "Build at least 12 operational buildings on the West Bank and ship 500 cargoes by boat.",
	"Cité Radieuse de Maât": "Radiant City of Ma'at",
	"Atteindre au moins 180 citoyens avec un moral global ≥ 90 % sans aucune pénurie essentielle.": "Reach at least 180 citizens with ≥ 90% overall morale and no essential shortages.",
	"Cour des Nobles": "Court of Nobles",
	"Maintenir au moins 5 Demeures de Nobles actives et reliées au réseau.": "Maintain at least 5 active, road-connected Noble Villas.",
	"Amiral du Nil": "Admiral of the Nile",
	"Accomplir 6 expéditions maritimes étrangères et opérer simultanément 4 navires sur le Nil.": "Complete 6 foreign maritime expeditions and operate 4 Nile vessels simultaneously.",
	"Bouclier de Kemet": "Shield of Kemet",
	"Repousser 10 raids de pillards et neutraliser tous les camps de bandits de la carte (hors Mode Paisible).": "Repel 10 bandit raids and neutralize all bandit camps on the map (excluding Peaceful Mode).",
	"Grand Scribe d'Alexandrie": "Grand Scribe of Alexandria",
	"Débloquer au moins 30 technologies dans l'arbre des savoirs.": "Unlock at least 30 technologies in the tech tree.",
	"Maître de la Nécropole": "Master of the Necropolis",
	"Achever la Grande Pyramide ainsi qu'au moins une Merveille régionale (Obélisque, Temple de Rê ou Palais royal).": "Complete the Great Pyramid as well as at least one Regional Wonder (Obelisk, Temple of Ra, or Royal Palace).",
	"Apogée de Kemet": "Apex of Kemet",
	"Atteindre 2 000 points de Prospérité et 25 000 ressources produites au total.": "Reach 2,000 Prosperity points and 25,000 total lifetime resources produced.",
}


static func is_en() -> bool:
	return TranslationServer.get_locale().begins_with("en")


static func t(fr_text: String, en_text: String = "") -> String:
	if not is_en():
		return fr_text
	if not en_text.is_empty():
		return en_text
	return str(FR_TO_EN.get(fr_text, fr_text))


static func item_name(item_id: StringName, fallback_fr: String) -> String:
	if not is_en():
		return fallback_fr
	return str(ITEM_EN.get(item_id, fallback_fr))


static func building_name(building_id: StringName, fallback_fr: String) -> String:
	if not is_en():
		return fallback_fr
	return str(BUILDING_EN.get(building_id, fallback_fr))
