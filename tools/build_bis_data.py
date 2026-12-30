"""Builds DungeonBookForever/BisData.lua: the best items of every class and spec, slot by slot, for every level, before
raids and in raids, and where each one comes from; once for WoW Forever and once for Classic Era.

Sources, downloaded into .cache/ (git-ignored):
- WoWSims, https://github.com/wowsims/forever and https://github.com/wowsims/classic, MIT licence (its notice is in
  DungeonBookForever/THIRD-PARTY-NOTICES.txt): the stats of the items, the gear sets its authors picked for each spec and
  the worth of each stat ("EP weights") measured with the simulator. The item sources in WoWSims' database are NOT used:
  part of them comes from databases under the GPL.
- AllTheThings, https://github.com/ATTWoWAddon/AllTheThings, MIT licence: quests, vendors, reputations, crafting, PvP and
  world drops.
- DungeonBookForever/DungeonLoot.lua, made by build_dungeon_loot.py: which boss drops what. Run that script first.
- The game's own item table (ItemSparse, through wago.tools): the level an item needs on Classic Era.

How a list is made: every item a spec can wear gets the sum of its stats times their worth. The item WoWSims' own set
wears comes first; the others follow by that sum. Set bonuses and "chance on hit" effects are not in the sum.
Specs WoWSims has no weights for use the estimates below and are marked as such ("est").

Usage:
    python tools/build_bis_data.py            uses what is in .cache/, downloads what is missing
    python tools/build_bis_data.py --check    also prints where the picks of the sets stand in our own order
    python tools/build_bis_data.py --refresh  downloads everything again
"""
import concurrent.futures
import csv
import io
import json
import os
import re
import sys
import urllib.parse

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_dungeon_loot as loot  # noqa: E402
from build_dungeon_loot import Call, Table  # noqa: E402

OUT_PATH = os.path.join(loot.ROOT, "DungeonBookForever", "BisData.lua")
CHECK = "--check" in sys.argv

WOWSIMS = {
    "forever": ("wowsims/forever", "30d602ae319d20f5af5ba4a708874035738d548d"),
    "era": ("wowsims/classic", "7779ebbf79dc7f1341e6ab939b28a3402c9a730a"),
}
ATT_COMMIT = "db47e08eae8304e8f48430b2eecd49812d0ed9ce"
ATT_FOLDERS = {
    "forever": [".contrib/.db/forever/" + d for d in (
        "zones", "crafted items", "world drops", "pvp", "expansion features", "world events", "holidays", "professions",
        "dungeons & raids", "character")],
    "era": [".contrib/.db/standard/" + d for d in (
        "01 - Dungeons Raids/01 - Classic", "02 - Outdoor Zones/01 Kalimdor", "02 - Outdoor Zones/02 Eastern Kingdoms",
        "02 - Outdoor Zones/0.3 - Common Vendor Items.lua", "03 - World Drops/01 Rooted/1 - Classic.lua",
        "08 - PvP/01 Classic PvP.lua", "08 - PvP/Battlegrounds/Alterac Valley.lua",
        "08 - PvP/Battlegrounds/Arathi Basin.lua", "08 - PvP/Battlegrounds/Warsong Gulch.lua",
        "09 - Crafted Items/01 - Classic.lua")],
}

# ------------------------------------------------------------------------------------------------ the specs

# What a hand holds: (hand types, weapon types); hand 1 main, 2 one-hand, 3 off hand, 4 two-hand
AXE, DAGGER, FIST, MACE, HELD, POLEARM, SHIELD, STAFF, SWORD = range(1, 10)
ALL_1H = (AXE, DAGGER, FIST, MACE, SWORD)
MH = lambda *t: ("MH", (1, 2), t or ALL_1H)            # noqa: E731
OH = lambda *t: ("OH", (2, 3), t or ALL_1H)            # noqa: E731
OFF = lambda *t: ("OH", (3,), t or (HELD, SHIELD))     # noqa: E731
TWO = ("2H", (4,), (AXE, MACE, POLEARM, STAFF, SWORD))
CASTER = (MH(), OFF(HELD), TWO)

ARMOR = {"WARRIOR": 4, "PALADIN": 4, "HUNTER": 3, "SHAMAN": 3, "ROGUE": 2, "DRUID": 2, "PRIEST": 1, "MAGE": 1, "WARLOCK": 1}
CLASS_ID = {"WARRIOR": 1, "PALADIN": 2, "HUNTER": 3, "ROGUE": 4, "PRIEST": 5, "SHAMAN": 7, "MAGE": 8, "WARLOCK": 9, "DRUID": 11}
# (weapon types in one hand, weapon types in two hands, ranged weapon types): the class' own proficiencies
WEAPONS = {
    "WARRIOR": ((AXE, DAGGER, FIST, MACE, SHIELD, SWORD, HELD), (AXE, MACE, POLEARM, STAFF, SWORD), (1, 2, 3, 4)),
    "PALADIN": ((AXE, MACE, SHIELD, SWORD, HELD), (AXE, MACE, POLEARM, SWORD), (7,)),
    "HUNTER": ((AXE, DAGGER, FIST, SWORD, HELD), (AXE, POLEARM, STAFF, SWORD), (1, 2, 3)),
    "ROGUE": ((AXE, DAGGER, FIST, MACE, SWORD, HELD), (), (1, 2, 3, 4)),
    "PRIEST": ((DAGGER, MACE, HELD), (STAFF,), (5,)),
    "SHAMAN": ((AXE, DAGGER, FIST, MACE, SHIELD, HELD), (AXE, MACE, STAFF), (8,)),
    "MAGE": ((DAGGER, SWORD, HELD), (STAFF,), (5,)),
    "WARLOCK": ((DAGGER, SWORD, HELD), (STAFF,), (5,)),
    "DRUID": ((DAGGER, FIST, MACE, HELD), (MACE, POLEARM, STAFF), (6,)),
}
ERA_NO_AXE = {"ROGUE"}  # rogues swing one-handed axes on WoW Forever only
ERA_NO_POLEARM = {"DRUID"}

F = "ui/specs/"


def ep(path, const):
    return ("ep", path, const)


HEAL = {"HealingPower": 1.0, "CritRating": 0.3, "HasteRating": 0.45, "Intellect": 0.3, "MP5": 0.6}
ERA_HEAL = {"HealingPower": 1.0, "SpellPower": 1.0, "SpellCrit": 7, "Intellect": 0.35, "MP5": 3.0}
ERA_HUNTER = {"RangedAttackPower": 1.0, "AttackPower": 1.0, "Agility": 2.4, "MeleeHit": 32, "MeleeCrit": 28,
              "Intellect": 0.1, "RangedDps": 12.0, "Stamina": 0.05}
ERA_TANK = {"Stamina": 2.3, "Armor": 0.17, "BonusArmor": 0.17, "Defense": 3.3, "Dodge": 26, "Parry": 26, "Block": 13,
            "BlockValue": 1.4, "Strength": 1.2, "Agility": 2.0, "AttackPower": 0.3, "MeleeHit": 12, "MeleeCrit": 8}

# class -> [(key, name in English, name in Turkish, weights before raids, weights in raids, sets before raids, sets in
# raids, hands)]. A dict of weights instead of ep(...) is an estimate of ours.
# The names of the specs are the game's own and stay as they are in Turkish; only what we add to them is translated.
SPECS = {
    "forever": {
        "WARRIOR": [
            ("arms", "Arms", "Arms", ep(F + "warrior/dps/presets.ts", "PreBiSArmsEpWeights"),
             ep(F + "warrior/dps/presets.ts", "BiSArmsEpWeights"),
             ["warrior/dps/gear_sets/prebis_arms.gear.json"], ["warrior/dps/gear_sets/bis_arms.gear.json"], (TWO,)),
            ("fury", "Fury", "Fury", ep(F + "warrior/dps/presets.ts", "PreBiSFuryEpWeights"),
             ep(F + "warrior/dps/presets.ts", "BiSFuryEpWeights"),
             ["warrior/dps/gear_sets/prebis_fury.gear.json"], ["warrior/dps/gear_sets/bis_fury.gear.json"], (MH(), OH())),
            ("prot", "Protection", "Protection", ep(F + "warrior/protection/presets.ts", "PreBiSBalancedEpWeights"),
             ep(F + "warrior/protection/presets.ts", "BiSBalancedEpWeights"),
             ["warrior/protection/gear_sets/prebis_balanced.gear.json"],
             ["warrior/protection/gear_sets/bis_balanced.gear.json"], (MH(), OFF(SHIELD))),
        ],
        "PALADIN": [
            ("holy", "Holy", "Holy", dict(HEAL, Spirit=0.05, CritRating=0.5), None, [], [], (MH(), OFF(SHIELD, HELD))),
            ("prot", "Protection", "Protection",
             {"Stamina": 1.15, "Armor": 0.07, "BonusArmor": 0.07, "ArmorNoMods": 0.07, "DefenseRating": 0.45,
              "DodgeRating": 0.2, "ParryRating": 0.2, "BlockRating": 0.15, "BlockValue": 0.7, "SpellDamage": 0.45,
              "HolyDamage": 0.45, "Strength": 0.5, "Agility": 0.5, "AttackPower": 0.2, "ExpertiseRating": 0.8,
              "HitRating": 0.6, "CritRating": 0.35, "HasteRating": 0.25, "Intellect": 0.2, "MainHandDps": 0.8}, None,
             ["paladin/protection/gear_sets/balanced_bis.gear.siml"], [], (MH(), OFF(SHIELD))),
            ("ret", "Retribution", "Retribution", ep(F + "paladin/retribution/presets.ts", "UnsealedWrathEpWeights"), None,
             ["paladin/retribution/gear_sets/default.gear.siml"],
             ["paladin/retribution/gear_sets/p1_unsealed_wrath.gear.siml"], (TWO,)),
        ],
        "HUNTER": [
            ("ranged", "Ranged (BM / MM)", "Menzilli (BM / MM)", ep(F + "hunter/dps/presets.ts", "TurretEpWeights"), None,
             ["hunter/dps/gear_sets/prebis_turret.gear.siml"], ["hunter/dps/gear_sets/bis_turret.gear.siml"],
             (TWO, MH(), OH())),
            ("weave", "Melee weaving", "Yakın + menzilli", ep(F + "hunter/dps/presets.ts", "WeaveEpWeights"), None,
             ["hunter/dps/gear_sets/prebis_weave.gear.siml"], ["hunter/dps/gear_sets/bis_weave.gear.siml"], (TWO,)),
            ("melee", "Melee (Survival)", "Yakın dövüş (Survival)", ep(F + "hunter/dps/presets.ts", "MeleeEpWeights"), None,
             ["hunter/dps/gear_sets/prebis_melee.gear.siml"], ["hunter/dps/gear_sets/bis_melee.gear.siml"], (MH(), OH())),
        ],
        "ROGUE": [
            ("mutilate", "Assassination", "Assassination", ep(F + "rogue/dps/presets.ts", "EP_PRESET_ASSASSINATION"), None,
             ["rogue/dps/gear_sets/muti/muti_preraid.gear.json"], ["rogue/dps/gear_sets/muti/muti.gear.json"],
             (MH(DAGGER), OH(DAGGER))),
            ("sinister", "Combat (Sinister Strike)", "Combat (Sinister Strike)",
             ep(F + "rogue/dps/presets.ts", "EP_PRESET_COMBAT_SINISTER"), None,
             ["rogue/dps/gear_sets/sinister/sinister_preraid.gear.json"],
             ["rogue/dps/gear_sets/sinister/sinister_ar.gear.json"], (MH(AXE, FIST, MACE, SWORD), OH())),
            ("backstab", "Combat (Backstab)", "Combat (Backstab)", ep(F + "rogue/dps/presets.ts", "EP_PRESET_COMBAT_DAGS"),
             None, ["rogue/dps/gear_sets/backstab/backstab_preraid.gear.json"],
             ["rogue/dps/gear_sets/backstab/backstab.gear.json"], (MH(DAGGER), OH())),
            ("hemo", "Subtlety", "Subtlety", ep(F + "rogue/dps/presets.ts", "EP_PRESET_SUBTLETY"), None,
             ["rogue/dps/gear_sets/hemo/hemo_preraid.gear.json"], ["rogue/dps/gear_sets/hemo/hemo.gear.json"], (MH(), OH())),
        ],
        "PRIEST": [
            ("disc", "Discipline", "Discipline", ep(F + "priest/healer/presets.ts", "DiscRaidHealingEpWeights"), None,
             ["priest/healer/gear_sets/preraid.gear.json"], [], CASTER),
            ("holy", "Holy", "Holy", ep(F + "priest/healer/presets.ts", "HolyRaidHealingEpWeights"), None,
             ["priest/healer/gear_sets/preraid.gear.json"], [], CASTER),
            ("shadow", "Shadow", "Shadow", ep(F + "priest/dps/presets.ts", "ShadowEpWeights"), None,
             ["priest/dps/gear_sets/pre_raid.gear.siml"], ["priest/dps/defaults.siml"], CASTER),
        ],
        "SHAMAN": [
            ("ele", "Elemental", "Elemental", ep(F + "shaman/elemental/presets.ts", "DefaultEpWeights"), None,
             ["shaman/elemental/gear_sets/pre_raid.gear.siml"], ["shaman/elemental/defaults.siml"],
             (MH(), OFF(SHIELD, HELD), TWO)),
            ("enh", "Enhancement", "Enhancement", ep(F + "shaman/enhancement/presets.ts", "PreRaidEpWeights"), None,
             ["shaman/enhancement/gear_sets/pre_raid.gear.siml"], ["shaman/enhancement/defaults.siml"], (TWO,)),
            ("resto", "Restoration", "Restoration", dict(HEAL, Spirit=0.05, MP5=0.7), None, [], [],
             (MH(), OFF(SHIELD, HELD), TWO)),
        ],
        "MAGE": [
            ("arcane", "Arcane", "Arcane",
             {"SpellDamage": 1.0, "ArcaneDamage": 1.0, "Intellect": 0.35, "Spirit": 0.1, "HitRating": 1.2,
              "CritRating": 0.65, "HasteRating": 0.9, "SpellPiercing": 1.5, "MP5": 0.2}, None,
             ["mage/dps/gear_sets/preraid.gear.json"], ["mage/dps/gear_sets/raidArcane.gear.json"], CASTER),
            ("fire", "Fire", "Fire",
             {"SpellDamage": 1.0, "FireDamage": 1.0, "Intellect": 0.25, "Spirit": 0.02, "HitRating": 1.2,
              "CritRating": 0.85, "HasteRating": 0.9, "SpellPiercing": 1.5, "MP5": 0.05}, None,
             ["mage/dps/gear_sets/preraidFire.gear.json"], ["mage/dps/gear_sets/raidFire.gear.json"], CASTER),
            ("frost", "Frost", "Frost",
             {"SpellDamage": 1.0, "FrostDamage": 1.0, "Intellect": 0.25, "Spirit": 0.02, "HitRating": 1.2,
              "CritRating": 0.75, "HasteRating": 0.9, "SpellPiercing": 1.5, "MP5": 0.05}, None,
             ["mage/dps/gear_sets/preraidFrost.gear.json"], ["mage/dps/gear_sets/raidFrost.gear.json"], CASTER),
        ],
        "WARLOCK": [
            ("aff", "Affliction", "Affliction",
             {"SpellDamage": 1.0, "ShadowDamage": 1.0, "Intellect": 0.2, "Stamina": 0.02, "HitRating": 1.25,
              "CritRating": 0.5, "HasteRating": 0.7, "SpellPiercing": 1.8}, None,
             ["warlock/dps/gear_sets/aff_wrack_preraid.gear.json"], ["warlock/dps/gear_sets/aff_wrack.gear.json"], CASTER),
            ("demo", "Demonology", "Demonology",
             {"SpellDamage": 1.0, "ShadowDamage": 0.9, "FireDamage": 0.1, "Intellect": 0.25, "Stamina": 0.05,
              "HitRating": 1.25, "CritRating": 0.6, "HasteRating": 0.8, "SpellPiercing": 1.8}, None,
             ["warlock/dps/gear_sets/demo_shadow_brand_preraid.gear.json"],
             ["warlock/dps/gear_sets/demo_shadow_brand.gear.json"], CASTER),
            ("destro", "Destruction", "Destruction",
             {"SpellDamage": 1.0, "ShadowDamage": 0.5, "FireDamage": 0.5, "Intellect": 0.2, "Stamina": 0.02,
              "HitRating": 1.25, "CritRating": 0.75, "HasteRating": 0.85, "SpellPiercing": 1.8}, None,
             ["warlock/dps/gear_sets/destro_preraid.gear.json"], ["warlock/dps/gear_sets/destro.gear.json"], CASTER),
        ],
        "DRUID": [
            ("balance", "Balance", "Balance", ep(F + "druid/balance/presets.ts", "DefaultEpWeights"), None,
             ["druid/balance/gear_sets/pre_raid.gear.siml"], ["druid/balance/defaults.siml"], CASTER),
            ("cat", "Feral (Cat)", "Feral (Kedi)", ep(F + "druid/feral_ep.ts", "CatEp"), None,
             ["druid/feralcat/gear_sets/cat.gear.siml"], [], (TWO, MH(), OFF(HELD))),
            ("bear", "Feral (Bear)", "Feral (Ayı)", ep(F + "druid/feralbear/ep.ts", "BearEp"), None,
             ["druid/feralbear/gear_sets/bear.gear.siml"], [], (TWO, MH(), OFF(HELD))),
            ("resto", "Restoration", "Restoration", dict(HEAL, Spirit=0.35), None, [], [], CASTER),
        ],
    },
    "era": {
        "WARRIOR": [
            ("arms", "Arms", "Arms",
             {"Strength": 2.3, "Agility": 1.5, "AttackPower": 1.0, "MeleeHit": 22, "MeleeCrit": 25, "MainHandDps": 14.0},
             None, [], [], (TWO,)),
            ("fury", "Fury", "Fury", ep("ui/warrior/sim.ts", "epWeights"), None,
             ["ui/warrior/gear_sets/p0.bis.gear.json"], ["ui/warrior/gear_sets/phase_6.gear.json"], (MH(), OH())),
            ("prot", "Protection", "Protection", dict(ERA_TANK, MainHandDps=4.0), None,
             ["ui/tank_warrior/gear_sets/p0.bis.gear.json"], [], (MH(), OFF(SHIELD))),
        ],
        "PALADIN": [
            ("holy", "Holy", "Holy", dict(ERA_HEAL, SpellCrit=9), None, [], [], (MH(), OFF(SHIELD, HELD))),
            ("prot", "Protection", "Protection", dict(ERA_TANK, SpellPower=0.7, HolyPower=0.7, Intellect=0.3, MainHandDps=2.0),
             None, [], [], (MH(), OFF(SHIELD))),
            ("ret", "Retribution", "Retribution",
             {"Strength": 2.5, "Agility": 1.3, "AttackPower": 1.0, "MeleeHit": 22, "MeleeCrit": 25, "SpellPower": 0.35,
              "HolyPower": 0.35, "Intellect": 0.15, "MainHandDps": 12.0}, None, [], [], (TWO,)),
        ],
        "HUNTER": [
            ("ranged", "Ranged", "Menzilli", ERA_HUNTER, None, ["ui/hunter/gear_sets/p0.bis.gear.json"], [],
             (TWO, MH(), OH())),
        ],
        "ROGUE": [
            ("sinister", "Sinister Strike", "Sinister Strike", ep("ui/rogue/sim.ts", "epWeights"), None,
             ["ui/rogue/gear_sets/combat_sinister_strike_prebis.gear.json"], [], (MH(FIST, MACE, SWORD), OH())),
            ("backstab", "Backstab", "Backstab", ep("ui/rogue/sim.ts", "epWeights"), None,
             ["ui/rogue/gear_sets/combat_backstab_prebis.gear.json"], [], (MH(DAGGER), OH())),
        ],
        "PRIEST": [
            ("heal", "Healing (Holy / Disc)", "Şifa (Holy / Disc)", dict(ERA_HEAL, Spirit=0.7), None, [], [], CASTER),
            ("shadow", "Shadow", "Shadow", ep("ui/shadow_priest/sim.ts", "epWeights"), None,
             ["ui/shadow_priest/gear_sets/p0.bis.gear.json"], [], CASTER),
        ],
        "SHAMAN": [
            ("ele", "Elemental", "Elemental", ep("ui/elemental_shaman/sim.ts", "epWeights"), None, [],
             ["ui/elemental_shaman/gear_sets/phase_6.gear.json"], (MH(), OFF(SHIELD, HELD), TWO)),
            ("enh", "Enhancement", "Enhancement",
             {"Strength": 2.3, "Agility": 1.5, "AttackPower": 1.0, "MeleeHit": 20, "MeleeCrit": 22, "Intellect": 0.1,
              "MainHandDps": 13.0}, None, [], [], (TWO,)),
            ("resto", "Restoration", "Restoration", ERA_HEAL, None, [], [], (MH(), OFF(SHIELD, HELD), TWO)),
        ],
        "MAGE": [
            ("frost", "Frost", "Frost",
             {"SpellPower": 1.0, "SpellDamage": 1.0, "FrostPower": 1.0, "Intellect": 0.3, "Spirit": 0.05, "SpellHit": 14,
              "SpellCrit": 9, "MP5": 0.3}, None, ["ui/mage/gear_sets/p0.bis.gear.json"], [], CASTER),
            ("fire", "Fire", "Fire",
             {"SpellPower": 1.0, "SpellDamage": 1.0, "FirePower": 1.0, "Intellect": 0.3, "Spirit": 0.05, "SpellHit": 14,
              "SpellCrit": 11, "MP5": 0.3}, None, ["ui/mage/gear_sets/p0.bis.gear.json"], [], CASTER),
        ],
        "WARLOCK": [
            ("shadow", "Shadow Bolt", "Shadow Bolt", ep("ui/warlock/sim.ts", "epWeights"), None,
             ["ui/warlock/gear_sets/prebis.gear.json"], [], CASTER),
        ],
        "DRUID": [
            ("balance", "Balance", "Balance", ep("ui/balance_druid/sim.ts", "epWeights"), None,
             ["ui/balance_druid/gear_sets/p0.bis.gear.json"], [], CASTER),
            ("cat", "Feral (Cat)", "Feral (Kedi)",
             {"Strength": 2.4, "Agility": 2.4, "AttackPower": 1.0, "FeralAttackPower": 1.0, "MeleeHit": 22, "MeleeCrit": 25,
              "Intellect": 0.2, "Spirit": 0.1}, None, [], ["ui/feral_druid/gear_sets/p6.bis.gear.json"],
             (TWO, MH(), OFF(HELD))),
            ("bear", "Feral (Bear)", "Feral (Ayı)",
             {"Stamina": 2.6, "Armor": 0.42, "BonusArmor": 0.17, "ArmorNoMods": 0.17, "Agility": 2.6, "Strength": 1.6,
              "AttackPower": 0.5, "FeralAttackPower": 0.5, "Defense": 1.6, "Dodge": 26, "MeleeHit": 14, "MeleeCrit": 9},
             None, [], [], (TWO, MH(), OFF(HELD))),
            ("resto", "Restoration", "Restoration", dict(ERA_HEAL, Spirit=0.5), None, [], [], CASTER),
        ],
    },
}

# ------------------------------------------------------------------------------------------------ WoWSims

STAT_NAMES = {
    "forever": """Strength Agility Stamina Intellect HealingPower SpellDamage ArcaneDamage FireDamage FrostDamage HolyDamage
        NatureDamage ShadowDamage SpellPiercing Spirit AttackPower RangedAttackPower FeralAttackPower HitRating CritRating
        HasteRating ArmorPenetration ExpertiseRating DefenseRating BlockRating BlockValue DodgeRating ParryRating Armor
        BonusArmor Health Mana MP5 ArcaneResistance FireResistance FrostResistance NatureResistance ShadowResistance
        PhysicalDamage ArmorNoMods HP5""".split(),
    "era": """Strength Agility Stamina Intellect Spirit SpellPower ArcanePower FirePower FrostPower HolyPower NaturePower
        ShadowPower MP5 SpellHit SpellCrit SpellHaste SpellPenetration AttackPower MeleeHit MeleeCrit MeleeHaste
        ArmorPenetration Expertise Mana Energy Rage Armor RangedAttackPower Defense Block BlockValue Dodge Parry Resilience
        Health ArcaneResistance FireResistance FrostResistance NatureResistance ShadowResistance BonusArmor HealingPower
        SpellDamage FeralAttackPower""".split(),
}
SLOTS = {1: "HEAD", 2: "NECK", 3: "SHOULDER", 4: "BACK", 5: "CHEST", 6: "WRIST", 7: "HANDS", 8: "WAIST", 9: "LEGS",
         10: "FEET", 11: "FINGER", 12: "TRINKET", 14: "RANGED"}
SLOT_ORDER = ["HEAD", "NECK", "SHOULDER", "BACK", "CHEST", "WRIST", "HANDS", "WAIST", "LEGS", "FEET", "FINGER", "TRINKET",
              "2H", "MH", "OH", "RANGED"]
GEAR_ORDER = ["HEAD", "NECK", "SHOULDER", "BACK", "CHEST", "WRIST", "HANDS", "WAIST", "LEGS", "FEET", "FINGER", "FINGER",
              "TRINKET", "TRINKET", "MH", "OH", "RANGED"]
SIML_SLOTS = {"head", "neck", "shoulder", "back", "chest", "wrist", "hands", "waist", "legs", "feet", "finger1", "finger2",
              "trinket1", "trinket2", "main_hand", "off_hand", "ranged"}


# The two databases number the classes and the ranged weapons their own way: Classic Era's, in WoW Forever's numbers
ERA_CLASS = {1: 11, 2: 3, 3: 8, 4: 2, 5: 5, 6: 4, 7: 7, 8: 9, 9: 1}
ERA_RANGED = {1: 1, 2: 2, 3: 3, 4: 6, 5: 7, 6: 4, 7: 8, 8: 5}


def sims_file(client, path):
    repo, commit = WOWSIMS[client]
    return loot.cached(os.path.join(loot.CACHE, "wowsims", client, *path.split("/")),
                       f"https://raw.githubusercontent.com/{repo}/{commit}/{path}").decode("utf-8")


def parse_weights(client, path, const):
    """The numbers of 'export const NAME = ... Stats.fromMap({ [Stat.StatStrength]: 2.2, ... })', without comments"""
    text = re.sub(r"//[^\n]*", "", sims_file(client, path))
    start = re.search(r"\b" + re.escape(const) + r"\b\s*[:=]", text)
    if not start:
        raise SystemExit(f"{path}: {const} is gone")
    i = text.index("Stats.fromMap(", start.end()) + len("Stats.fromMap(")
    depth, j = 1, i
    while depth:
        depth += (text[j] == "(") - (text[j] == ")")
        j += 1
    out = {k: float(v) for k, v in re.findall(r"\[(?:Pseudo)?Stat\.(?:Pseudo)?Stat(\w+)\]:\s*(-?[\d.]+)", text[i:j])}
    if not out:
        raise SystemExit(f"{path}: {const} has no numbers")
    return out


def load_sims(client):
    """id -> {name, slot, armor, hand, weapon, ranged, q, ilvl, req, classes, stats{}, dps, hit, speed}"""
    era_sparse = {}
    if client == "era":
        raw = loot.cached(os.path.join(loot.CACHE, "db2", loot.BUILD_ERA + "_ItemSparse.csv"),
                          f"https://wago.tools/db2/ItemSparse/csv?build={loot.BUILD_ERA}").decode("utf-8", "ignore")
        for r in csv.DictReader(io.StringIO(raw)):
            era_sparse[int(r["ID"])] = int(r.get("RequiredLevel") or 0)
    names = STAT_NAMES[client]
    out = {}
    for x in json.loads(sims_file(client, "assets/database/db.json"))["items"]:
        if not x.get("type") or (client == "era" and x["id"] not in era_sparse):
            continue
        base = x.get("scalingOptions", {}).get("0", x) if client == "forever" else x
        raw = base.get("stats") or {}
        pairs = raw.items() if isinstance(raw, dict) else enumerate(raw)
        stats = {names[int(k)]: v for k, v in pairs if v and int(k) < len(names)}
        for eff in x.get("itemEffects") or []:
            # What a use or a proc adds, spread over the time between two of them
            extra = ((eff.get("scalingOptions") or {}).get("0") or {}).get("stats") or {}
            dur, use, proc = eff.get("effectDurationMs") or 0, eff.get("onUse") or {}, eff.get("proc") or {}
            share = 0
            if use.get("cooldownMs"):
                share = dur / use["cooldownMs"]
            elif proc.get("ppm"):
                share = min(1, proc["ppm"] * dur / 60000)
            for k, v in extra.items():
                stats[names[int(k)]] = stats.get(names[int(k)], 0) + v * share
        lo, hi, speed = base.get("weaponDamageMin") or 0, base.get("weaponDamageMax") or 0, x.get("weaponSpeed") or 0
        ilvl = base.get("ilvl") or 0
        classes, ranged = x.get("classAllowlist") or [], x.get("rangedWeaponType") or 0
        if client == "era":
            classes, ranged = [ERA_CLASS[c] for c in classes], ERA_RANGED.get(ranged, 0)
        # Quest rewards need level 0 or 1: the level of their quest is about five under the item's
        req = (x.get("reqLvl") if client == "forever" else era_sparse[x["id"]]) or 0
        out[x["id"]] = {
            "id": x["id"], "name": x["name"], "type": x["type"], "armor": x.get("armorType") or 0,
            "hand": x.get("handType") or 0, "weapon": x.get("weaponType") or 0, "ranged": ranged,
            "q": x.get("quality") or 1, "ilvl": ilvl, "lvl": max(1, min(60, req if req > ilvl - 13 else ilvl - 5)), "classes": classes, "stats": stats,
            "phase": x.get("phase") or 1, "fac": {1: "A", 2: "H"}.get(x.get("factionRestriction"), ""),
            "dps": (lo + hi) / 2 / speed if speed else 0, "hit": (lo + hi) / 2, "speed": speed,
        }
    return out


def load_set(client, path, items, slugs):
    """[(slot, itemID)] of one of WoWSims' gear sets"""
    full = path if path.startswith("ui/") else F + path
    text = sims_file(client, full)
    out = []
    if path.endswith(".json"):
        for slot, entry in zip(GEAR_ORDER, json.loads(text)["items"]):
            if entry and entry.get("id"):
                out.append((slot, entry["id"]))
    else:
        for line in text.splitlines():
            m = re.match(r"\s*(\w+)\s+([a-z0-9_]+)", line)
            if not m or m.group(1) not in SIML_SLOTS:
                continue
            if "gear:" in text and not line.startswith(" "):
                continue
            s = m.group(2)
            iid = slugs.get(s)
            if iid is None:
                raise SystemExit(f"{path}: no item is called {s}")
            slot = re.sub(r"\d$", "", m.group(1)).upper()
            out.append(({"MAIN_HAND": "MH", "OFF_HAND": "OH"}.get(slot, slot), iid))
    # A two-hander stands under "main hand" in the sets
    return [("2H" if s == "MH" and items.get(i, {}).get("hand") == 4 else s, i) for s, i in out]


# ------------------------------------------------------------------------------------------------ where items come from

def own_loot(client):
    """itemID -> [(dungeon key, boss or None)] from our DungeonLoot.lua, and the dungeons that are raids"""
    with open(loot.OUT_PATH, encoding="utf-8") as f:
        text = f.read()
    start = text.index(f"DUNGEON_LOOT_SOURCES.{client} = function()")
    end = text.find("DUNGEON_LOOT_SOURCES.", start + 30)
    tokens, _ = loot.tokenize(text[start:end if end > 0 else len(text)])
    p = loot.Parser(tokens)
    p.i = next(i for i, t in enumerate(tokens) if t[1] == "return") + 1
    data = p.table()
    where, raids, names = {}, set(), {}

    def text_of(value):
        """A string of the file: the tokenizer hands it over with its quotes and escapes"""
        value = value if isinstance(value, str) else ""
        if value[:1] in ("'", '"'):
            value = value[1:-1]
        return re.sub(r"\\(.)", r"\1", value)

    def add(packed, key, boss):
        for part in packed.split(";"):
            if part:
                where.setdefault(int(part.split("|")[0]), []).append((key, boss))

    def bosses(tbl, key):
        for b in (tbl.fields["bosses"].items if isinstance(tbl.fields.get("bosses"), Table) else []):
            add(text_of(b.fields.get("s")), key, text_of(b.fields.get("n")))
        add(text_of(tbl.fields.get("t")), key, None)

    for key, d in data.fields.items():
        names[key] = text_of(d.fields.get("name"))
        if isinstance(d.fields.get("isRaid"), tuple) and d.fields["isRaid"][1] == "true":
            raids.add(key)
        bosses(d, key)
        for w in (d.fields["wings"].items if isinstance(d.fields.get("wings"), Table) else []):
            bosses(w, key)
    return where, raids, names


def att_world(client):
    """path -> text of AllTheThings' files outside our dungeon loot"""
    folder = os.path.join(loot.CACHE, "att_world", client)
    listing = json.loads(loot.cached(
        os.path.join(loot.CACHE, "att_world", "tree.json"),
        f"https://api.github.com/repos/{loot.ATT_REPO}/git/trees/{ATT_COMMIT}?recursive=1"))["tree"]
    paths = [t["path"] for t in listing if t["type"] == "blob" and t["path"].endswith(".lua")
             and any(t["path"] == d or t["path"].startswith(d + "/") for d in ATT_FOLDERS[client])]

    def fetch(path):
        return path, loot.cached(os.path.join(folder, *path.split("/")[2:]),
                                 f"https://raw.githubusercontent.com/{loot.ATT_REPO}/{ATT_COMMIT}/{urllib.parse.quote(path)}"
                                 ).decode("utf-8")
    with concurrent.futures.ThreadPoolExecutor(8) as pool:
        return dict(pool.map(fetch, paths))


PROFESSIONS = {"ALCHEMY", "BLACKSMITHING", "ENCHANTING", "ENGINEERING", "LEATHERWORKING", "TAILORING", "COOKING", "FISHING",
               "MINING", "FIRST_AID", "SKINNING", "HERBALISM", "POISONS", "LOCKPICKING", "ARMORSMITHING", "WEAPONSMITHING"}
# What counts first when an item has several sources
RANK = {"d": 0, "t": 1, "q": 2, "r": 3, "u": 3, "v": 4, "c": 4, "n": 5, "b": 5, "p": 6, "z": 7, "e": 8, "w": 9}
WORLD_BOSSES = {"WORLD_BOSSES", "DRAGONS_OF_NIGHTMARE"}
# Wares behind a raid: the crafts and the reputations that need it
RAID_FACTIONS = {"Zandalar Tribe", "Brood of Nozdormu", "Cenarion Circle", "Hydraxian Waterlords", "Argent Dawn"}


def title(words):
    small = {"of", "the", "and", "to", "in"}
    parts = words.replace("_", " ").lower().split()
    return " ".join(w if w in small and i else w[:1].upper() + w[1:] for i, w in enumerate(parts))


class WorldWalker:
    """Notes for every i(ID) of a file what gives it: the nearest quest, creature, vendor, craft or reputation around it"""

    def __init__(self, version, comments, locals_, found):
        self.version, self.comments, self.locals, self.found = version, comments, dict(locals_), found

    def name_at(self, line):
        # "Armaments of War [MAGE / PRIEST]" comes out of clean_name() cut in the bracket
        return re.sub(r"\s*[\[(][^\])]*$", "", loot.clean_name(self.comments.get(line, ""))).strip(" -")

    @staticmethod
    def side(tbl):
        """'A' or 'H' when only one faction gets what is in this table"""
        r = tbl.fields.get("races") if isinstance(tbl, Table) else None
        if isinstance(r, tuple):
            if "ALLIANCE" in r[1]:
                return "A"
            if "HORDE" in r[1]:
                return "H"
        elif isinstance(r, Table):
            got = {x[1] for x in r.items if isinstance(x, tuple)}
            alliance, horde = {"HUMAN", "DWARF", "NIGHTELF", "GNOME"}, {"ORC", "UNDEAD", "TAUREN", "TROLL"}
            if got and got <= alliance:
                return "A"
            if got and got <= horde:
                return "H"
        return None

    @staticmethod
    def place(tbl):
        """The zone in 'coord = { 64.4, 38.4, MAP.TANARIS }' or in the first of 'coords'"""
        c = tbl.fields.get("coord")
        if c is None and isinstance(tbl.fields.get("coords"), Table):
            c = next(iter(tbl.fields["coords"].items), None)
        last = c.items[-1] if isinstance(c, Table) and c.items else None
        return title(last[1].replace("MAP.", "")) if isinstance(last, tuple) else None

    def note(self, iid, ctx):
        kind = ctx["kind"]
        if not kind:
            return
        entry = (kind, ctx["name"] or "", ctx["zone"] or "", ctx["key"] or "", ctx["side"] or "")
        if entry not in self.found.setdefault(iid, []):
            self.found[iid].append(entry)

    def children(self, tbl, ctx):
        if not isinstance(tbl, Table):
            return
        groups = tbl.fields.get("groups") or tbl.fields.get("g")
        if isinstance(groups, tuple):
            groups = self.locals.get(groups[1])
        if isinstance(groups, Call):
            self.walk(groups, ctx)
        for child in (groups.items if isinstance(groups, Table) else []) + tbl.items:
            self.walk(child, ctx)

    def walk(self, node, ctx):
        if isinstance(node, tuple) and node[1] in self.locals:
            value = self.locals.pop(node[1])
            self.walk(value, ctx)
            self.locals[node[1]] = value
            return
        if isinstance(node, Table):
            if loot.available(node, self.version):
                sub = dict(ctx, side=self.side(node) or ctx["side"])
                # One quest under two numbers: { allianceQuestData = q(1), hordeQuestData = q(2), groups = {...} }
                pair = [node.fields.get(k) for k in ("allianceQuestData", "hordeQuestData")]
                pair = [q for q in pair if isinstance(q, Call)]
                if pair:
                    sub.update(kind="q", name=re.sub(r"\s*[\[(][AH][\])]$", "", self.name_at(pair[0].line)))
                    for q in pair:
                        self.walk(q, dict(sub, side=None))
                self.children(node, sub)
            return
        if not isinstance(node, Call):
            return
        name, args, tables = node.name, node.args, loot.table_args(node)
        if tables and not loot.available(tables[0], self.version):
            return
        first = args[0] if args else None
        ident = first[1] if isinstance(first, tuple) and first[0] == "id" else None
        side = next((s for s in map(self.side, tables) if s), None)
        sub = dict(ctx, side=side or ctx["side"])
        if name == "i":
            if isinstance(first, int):
                self.note(first, sub)
                for t in tables:
                    self.children(t, sub)  # what a token buys
            return
        if name in ("ach", "achWithRep", "title", "spell", "recipe", "fp", "exploration", "explo", "objective", "flightpath"):
            return
        if name in ("q", "qa", "qh") and isinstance(first, int):
            sub["side"] = {"qa": "A", "qh": "H"}.get(name, sub["side"])
            sub.update(kind="q", name=self.name_at(node.line))
        elif name == "prof" and ident:
            sub.update(kind="c" if ctx["crafts"] else ctx["kind"], name=title(ident))
        elif name == "faction":
            sub.update(kind="r", name=self.name_at(node.line) or title((ident or "").replace("FACTION_", "")))
        elif name in ("m", "map") and ident and ctx["zones"]:
            sub["zone"] = title(ident.replace("MAP.", "")) if not ctx["zone"] else ctx["zone"]
        elif name == "n" and ident:
            if ident == "FACTION_HEADER_ALLIANCE":
                sub["side"] = "A"
            elif ident == "FACTION_HEADER_HORDE":
                sub["side"] = "H"
            elif ident == "VENDORS":
                sub.update(kind="v", name=None)
            elif ident in ("RARES", "SPECIAL"):
                sub.update(kind="n", name=None)
            elif ident in WORLD_BOSSES:
                sub.update(kind="b", name=None)
            elif ident == "TREASURES":
                sub.update(kind="z", name=None)
            elif ident in ("ZONE_DROPS", "COMMON_BOSS_DROPS"):
                sub.update(kind="t" if ctx["key"] else "z", name=None)
            elif ident == "UNDERMINE_TRADER":
                sub.update(kind="u", name="Undermine Trader")
            elif ident == "STARTER_GEAR":
                return
        elif name in ("n", "o", "e") and isinstance(first, int):
            if ctx["key"] and ctx["kind"] in (None, "n"):
                sub.update(kind="d", name=self.name_at(node.line))
            if not ctx["zone"] and not ctx["key"]:
                sub["zone"] = next((z for z in map(self.place, tables) if z), None)
            if ctx["kind"] in ("v", "n", "b", "z", "e") and not ctx["name"]:
                sub["name"] = self.name_at(node.line)
        for a in args:
            self.walk(a, sub) if not isinstance(a, Table) else self.children(a, sub)


def world_sources(client):
    version = loot.CLIENT_VERSION[client]
    found, unreadable = {}, []
    for path, text in att_world(client).items():
        low = path.lower()
        base = re.sub(r"^[\d.]+\s*-\s*", "", os.path.basename(path)[:-4])
        ctx = {"kind": None, "name": None, "zone": None, "key": None, "side": None, "crafts": False, "zones": False}
        if "outdoor zones" in low or "/zones/" in low:
            ctx.update(zone=title(re.sub(r"\s*\[.*", "", base)), zones=True)
        elif "dungeons" in low:
            key = loot.file_key(os.path.basename(path))
            if key in loot.META:
                ctx.update(key=key)
        elif "crafted items" in low or "/professions/" in low:
            ctx.update(kind="c", name=title(base) if "/professions/" in low else None, crafts=True)
        elif "world drops" in low:
            ctx.update(kind="w")
        elif "battlegrounds" in low:
            ctx.update(kind="p", zone=title(base))
        elif "pvp" in low:
            ctx.update(kind="p")
        elif "holidays" in low or "world events" in low:
            ctx.update(kind="e", name=title(base))
        tokens, comments = loot.tokenize(loot.preprocess(text, version))
        locals_ = loot.file_locals(tokens)
        if ctx["key"]:
            # A dungeon can stand in a variable the file hands over further down
            root = loot.find_root(tokens)
            if root:
                WorldWalker(version, comments, locals_, found).walk(root, ctx)
        depth = 0
        for idx, (kind, val, _) in enumerate(tokens):
            if val in ("(", "{"):
                depth += 1
            elif val in (")", "}"):
                depth -= 1
            elif depth == 0 and kind == "name" and idx + 1 < len(tokens) and tokens[idx + 1][1] == "(" \
                    and (idx == 0 or tokens[idx - 1][1] not in ("function", "=", "local")):
                p = loot.Parser(tokens)
                p.i = idx
                try:
                    WorldWalker(version, comments, locals_, found).walk(p.expr(), ctx)
                except (ValueError, IndexError):
                    unreadable.append(os.path.basename(path))
    if unreadable:
        print(f"  {client}: could not read all of", ", ".join(sorted(set(unreadable))))
    return found


class Sources:
    def __init__(self, client):
        self.client = client
        self.boss, self.raids, self.names = own_loot(client)
        self.world = world_sources(client)
        self.closed = set()
        if client == "forever":
            # The raids of the old world are not open there (Data.lua, FOREVER_INACTIVE_RAIDS)
            with open(os.path.join(loot.ROOT, "DungeonBookForever", "Data.lua"), encoding="utf-8") as f:
                block = re.search(r"FOREVER_INACTIVE_RAIDS\s*=\s*\{(.*?)\n\}", f.read(), re.S).group(1)
            self.closed = set(re.findall(r"(\w+)\s*=\s*true", block))
            assert self.closed

    def of(self, item):
        """(side 'A'/'H'/'', source, source for the Horde or None, raid?) or None when nothing is known"""
        iid = item["id"]
        cands = []
        if self.client == "forever" and item["phase"] > 1 and iid not in self.boss:
            return None  # what WoWSims keeps for a later phase of WoW Forever: the old raids' and Silithus' rewards
        for key, boss in self.boss.get(iid, []):
            if key not in self.closed:
                cands.append(("d" if boss else "t", boss or "", "", key, ""))
        cands += [c for c in self.world.get(iid, []) if c[3] not in self.closed
                  and not (c[0] in ("q", "z", "n") and not c[1] and not c[2] and not c[3])]
        if not cands:
            return None
        # What needs no raid goes first: "before raids" means it can be had there
        cands.sort(key=lambda c: (c[3] in self.raids, RANK[c[0]], c[4] != "", not c[1]))
        sides = {c[4] for c in cands}
        side = item["fac"] or (next(iter(sides)) if len(sides) == 1 else "")
        if side:
            cands = [c for c in cands if c[4] in ("", side)] or cands
        best, horde = cands[0], None
        if best[4] and not side:
            # The Alliance and the Horde get it from different hands
            best = next((c for c in cands if c[4] in ("A", "")), best)
            horde = next((c for c in cands if c[4] in ("H", "")), None)
            if horde == best:
                horde = None
        raid = best[3] in self.raids or best[0] == "b" or (best[0] == "r" and best[1] in RAID_FACTIONS and item["ilvl"] > 63) \
            or (item["q"] >= 4 and item["ilvl"] > 66 and best[0] in ("q", "r", "c", "v", "p"))
        return side, best, horde, raid


# ------------------------------------------------------------------------------------------------ the lists

def score(item, w, slot):
    total = 0
    for stat, v in item["stats"].items():
        if stat in ("Armor", "BonusArmor") and "ArmorNoMods" in w and item["type"] in (2, 11, 12, 13, 14):
            stat = "ArmorNoMods"
        total += v * w.get(stat, 0)
    if item["type"] == 13 and item["speed"]:
        hand = "OffHand" if slot == "OH" else "MainHand"
        total += item["dps"] * w.get(hand + "Dps", 0) + item["hit"] * w.get(hand + "AverageHit", 0) \
            + item["speed"] * w.get(hand + "WeaponSpeed", 0)
    elif item["type"] == 14 and item["ranged"] in (1, 2, 3, 4) and item["speed"]:
        total += item["dps"] * w.get("RangedDps", 0) + item["hit"] * w.get("RangedAverageHit", 0) \
            + w.get("RangedAttacksPerSecond", 0) / item["speed"]
    return total


def groups_of(item, client, cls, hands):
    """The groups of a spec this item belongs to: 'HEAD', 'MH', ..."""
    if item["classes"] and CLASS_ID[cls] not in item["classes"]:
        return []
    if item["type"] == 13:
        one, two, _ = WEAPONS[cls]
        allowed = two if item["hand"] == 4 else one
        if item["weapon"] not in allowed:
            return []
        if client == "era" and ((cls in ERA_NO_AXE and item["weapon"] == AXE)
                                or (cls in ERA_NO_POLEARM and item["weapon"] == POLEARM)):
            return []
        return [g for g, hand, kinds in hands if item["hand"] in hand and item["weapon"] in kinds]
    if item["type"] == 14:
        return ["RANGED"] if item["ranged"] in WEAPONS[cls][2] else []
    if item["type"] in (1, 3, 5, 6, 7, 8, 9, 10) and item["armor"] > ARMOR[cls]:
        return []
    return [SLOTS[item["type"]]]


def keep(ranked, src):
    """Which of a slot's items the addon needs: the best in raids, before raids and at every level, for both factions,
    and the best that drop in dungeons"""
    out = set()

    def top(rows, n):
        out.update(i["id"] for i in rows[:n])

    for side in ("A", "H"):
        mine = [i for i in ranked if src[i["id"]][0] in ("", side)]
        free = [i for i in mine if not src[i["id"]][3]]
        dungeon = [i for i in free if src[i["id"]][1][0] in ("d", "t")]
        top(mine, 5)
        top([i for i in mine if src[i["id"]][1][0] in ("d", "t")], 4)
        top(free, 5)
        top(dungeon, 4)
        for lvl in range(10, 60):
            top([i for i in free if i["lvl"] <= lvl], 3)
            top([i for i in dungeon if i["lvl"] <= lvl], 2)
    return out


def src_text(c):
    kind, name, zone, key, _ = c
    clean = lambda s: re.sub(r"[|;^~\"\\]", "", s)  # noqa: E731
    parts = [kind, clean(name), clean(key or zone)]
    while parts and not parts[-1]:
        parts.pop()
    return "^".join(parts)


def build(client):
    items = load_sims(client)
    # The .siml sets write an item by a name of WoWSims' own table
    slugs = json.loads(sims_file(client, "sim/siml/names.json"))["items"] if client == "forever" else {}
    sources = Sources(client)
    src = {i: s for i, s in ((x["id"], sources.of(x)) for x in items.values()) if s}
    print(f"  {client}: {len(items)} items, the source of {len(src)} is known")
    used, classes, report = set(), {}, []
    for cls, specs in SPECS[client].items():
        rows = []
        for key, en, tr, w_pre, w_raid, pre_sets, raid_sets, hands in specs:
            est = isinstance(w_pre, dict)
            w1 = w_pre if est else parse_weights(client, w_pre[1], w_pre[2])
            w2 = w1 if w_raid is None else parse_weights(client, w_raid[1], w_raid[2])
            picks = {"P": {}, "R": {}}
            for flag, sets in (("P", pre_sets), ("R", raid_sets)):
                for path in sets:
                    for slot, iid in load_set(client, path, items, slugs):
                        picks[flag].setdefault(slot, []).append(iid)
            pool = {}
            for x in items.values():
                if x["q"] >= 2 and x["id"] in src:
                    for g in groups_of(x, client, cls, hands):
                        pool.setdefault(g, []).append(x)
            slots = {}
            for g in SLOT_ORDER:
                chosen = set(picks["P"].get(g, [])) | set(picks["R"].get(g, []))
                ranked = sorted((x for x in pool.get(g, []) if score(x, w1, g) > 0 or x["id"] in chosen),
                                key=lambda x: (-(score(x, w1, g) + score(x, w2, g)), -x["ilvl"], x["id"]))
                ids = keep(ranked, src) | chosen
                extra = [items[i] for i in chosen if i in items and i not in src]
                order = sorted({x["id"]: x for x in ranked + extra}.values(),
                               key=lambda x: (-(score(x, w1, g) + score(x, w2, g)), -x["ilvl"], x["id"]))
                entries = []
                for x in order:
                    if x["id"] in ids:
                        flags = "".join(f for f in "PR" if x["id"] in picks[f].get(g, []))
                        entries.append(f"{x['id']}{flags}")
                        used.add(x["id"])
                if entries:
                    slots[g] = ",".join(entries)
                if CHECK:
                    for f in "PR":
                        for iid in picks[f].get(g, []):
                            view = [x["id"] for x in order if f == "R" or x["id"] in chosen or not src[x["id"]][3]]
                            place = view.index(iid) + 1 if iid in view else 0
                            report.append((cls, key, f, g, place, items[iid]["name"] if iid in items else iid,
                                           items[view[0]]["name"] if view else "", iid in src))
            rows.append((key, en, tr, est, bool(pre_sets), bool(raid_sets), slots))
        classes[cls] = rows
    table = []
    for iid in sorted(used):
        x = items[iid]
        side, best, horde, raid = src.get(iid, (x["fac"], None, None, x["ilvl"] > 66))
        fields = [str(iid), str(x["q"]), str(x["ilvl"]), str(x["lvl"]), re.sub(r"[|;~\"\\]", "", x["name"]),
                  side + ("R" if raid else ""), src_text(best) if best else "", src_text(horde) if horde else ""]
        while not fields[-1]:
            fields.pop()
        table.append("|".join(fields))
    if CHECK:
        print_report(client, report)
    print(f"  {client}: {len(table)} items in the lists")
    return classes, table


def print_report(client, report):
    by = {}
    for cls, key, f, g, place, name, first, known in report:
        by.setdefault((cls, key, f), []).append((g, place, name, first, known))
    for (cls, key, f), rows in by.items():
        good = sum(1 for r in rows if 1 <= r[1] <= 3)
        print(f"  {client} {cls} {key} {'before raids' if f == 'P' else 'raids'}: {good}/{len(rows)} of the set in our top 3")
        for g, place, name, first, known in rows:
            if place > 3 or place == 0 or not known:
                print(f"      {g}: {name} is #{place}, first is {first}" + ("" if known else " (source not known)"))


def main():
    out = [
        "-- Dungeon Book Forever: the best items of every class and spec. Made by tools/build_bis_data.py; do not edit.",
        "-- Gear sets, item stats and stat weights: WoWSims (https://github.com/wowsims), MIT licence.",
        "-- Quests, vendors, crafts and world drops: AllTheThings, MIT licence. See THIRD-PARTY-NOTICES.txt.",
        "local ADDON, ns = ...",
        "",
        "ns.BIS_SOURCES = {}",
    ]
    for client in ("forever", "era"):
        print(client)
        classes, table = build(client)
        out += ["", f"ns.BIS_SOURCES.{client} = function()", "    return {",
                "        -- itemID|quality|item level|level needed|name|A or H only, R raid|source[|the Horde's source]"]
        out.append("        items = table.concat({")
        for i in range(0, len(table), 40):
            out.append("            " + loot.lua_str(";".join(table[i:i + 40])) + ",")
        out += ["        }, \";\"),", "        classes = {"]
        for cls, rows in classes.items():
            out.append(f"            {cls} = {{")
            for key, en, tr, est, has_pre, has_raid, slots in rows:
                flags = (", est = true" if est else "") + (", pre = true" if has_pre else "") \
                    + (", raid = true" if has_raid else "")
                out.append(f"                {{ key = {loot.lua_str(key)}, en = {loot.lua_str(en)}, tr = {loot.lua_str(tr)}{flags}, slots = {{")
                for g in SLOT_ORDER:
                    if g in slots:
                        out.append(f"                    [{loot.lua_str(g)}] = {loot.lua_str(slots[g])},")
                out.append("                } },")
            out.append("            },")
        out += ["        },", "    }", "end"]
    text = "\n".join(out) + "\n"
    with open(OUT_PATH, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)
    print(f"wrote {OUT_PATH} ({len(text) // 1024} KB)")


if __name__ == "__main__":
    main()
