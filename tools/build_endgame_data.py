"""Builds DungeonBookForever/EndgameData.lua:
  1. Tarnished Undermine Real (WoW Forever 1.60.1): Currency ID 3469, Pix Xizzix Booty Bay
     vendor catalog (36 items with costs & armor/class metadata), 74 daily boss kill HQT IDs
     across 8 high-level dungeons, and weekly "In Demand" Reals quests.
  2. Tier Sets (WoW Forever 1.60.1 & Classic Era 1.15.9):
     - Tier 0 (Dungeon Set 1, 8 pieces per class, cross-referenced with DungeonLoot.lua bosses)
     - Tier 0.5 (Dungeon Set 2, 8 pieces per class including Forever multi-spec variants + upgrade quests)
     - Tier 0.5 29-step sequential Quest Chain (faction & class aware with NPC coords)
     - Tier 1 (WoW Forever Phase 1 18 custom sets + Mount Hyjal Loren Ravenlock token quests;
               Classic Era Molten Core Tier 1 + Blackwing Lair/Onyxia Tier 2)

Sources (cached in .cache/, git-ignored):
  - AllTheThings (MIT licence, https://github.com/ATTWoWAddon/AllTheThings):
      .contrib/.db/forever/expansion features/undermine trader.lua
      .contrib/.db/forever/dungeons & raids/0.5 - dungeon sets.lua
      .contrib/.db/forever/zones/kalimdor/mount hyjal.lua
      .contrib/.db/standard/01 - Dungeons Raids/01 - Classic/0.5 Tier 0.5 Sets.lua
  - Blizzard DB2 tables via wago.tools (Item.db2, ItemSparse.db2, ItemSet.db2)
  - DungeonBookForever/DungeonLoot.lua (already built from MIT AllTheThings + CC BY 4.0 Efficient Games)

Usage:
    python tools/build_endgame_data.py
"""
import csv
import os
import re
import sys
import urllib.parse
import urllib.request

TOOLS_DIR = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(TOOLS_DIR)
CACHE = os.path.join(ROOT, ".cache")
DB2_DIR = os.path.join(CACHE, "db2")
ATT_FOREVER_DIR = os.path.join(CACHE, "att", "forever")
ATT_CLASSIC_DIR = os.path.join(CACHE, "att", "classic")
OUT_PATH = os.path.join(ROOT, "DungeonBookForever", "EndgameData.lua")
LOOT_PATH = os.path.join(ROOT, "DungeonBookForever", "DungeonLoot.lua")

BUILD_FOREVER = "1.60.1.71542"
BUILD_ERA = "1.15.9.71313"

SLOT_ORDER = {"Head": 1, "Shoulder": 2, "Chest": 3, "Wrist": 4, "Hands": 5, "Waist": 6, "Legs": 7, "Feet": 8}
INV_SLOT = {
    0: "Misc", 1: "Head", 2: "Neck", 3: "Shoulder", 5: "Chest", 6: "Waist", 7: "Legs", 8: "Feet",
    9: "Wrist", 10: "Hands", 11: "Finger", 12: "Trinket", 13: "One-Hand", 14: "Shield", 15: "Ranged",
    16: "Back", 17: "Two-Hand", 20: "Chest", 21: "Main Hand", 22: "Off Hand", 23: "Off Hand", 28: "Relic",
}
CLASSES = ["WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID"]
CLASS_MASK_BIT = {
    "WARRIOR": 1, "PALADIN": 2, "HUNTER": 4, "ROGUE": 8, "PRIEST": 16,
    "SHAMAN": 64, "MAGE": 128, "WARLOCK": 256, "DRUID": 1024,
}

# Classic ItemSet IDs for Tier 0, Tier 0.5 (Era), Tier 1 (Era), Tier 2 (Era)
T0_SETS = {
    "MAGE": 181, "PRIEST": 182, "WARLOCK": 183, "ROGUE": 184, "DRUID": 185,
    "HUNTER": 186, "SHAMAN": 187, "PALADIN": 188, "WARRIOR": 189,
}
T05_ERA_SETS = {
    "WARRIOR": 511, "ROGUE": 512, "DRUID": 513, "PRIEST": 514, "HUNTER": 515,
    "PALADIN": 516, "MAGE": 517, "WARLOCK": 518, "SHAMAN": 519,
}
T1_ERA_SETS = {
    "MAGE": 201, "PRIEST": 202, "WARLOCK": 203, "ROGUE": 204, "DRUID": 205,
    "HUNTER": 206, "SHAMAN": 207, "PALADIN": 208, "WARRIOR": 209,
}
T2_ERA_SETS = {
    "MAGE": 210, "PRIEST": 211, "WARLOCK": 212, "ROGUE": 213, "DRUID": 214,
    "HUNTER": 215, "SHAMAN": 216, "PALADIN": 217, "WARRIOR": 218,
}

# WoW Forever Phase 1 Tier 1 sets from ItemSet.db2 (2098..2115), grouped by class & spec label
T1_FOREVER_SETS = {
    "MAGE":    [(2098, None)],
    "ROGUE":   [(2099, None)],
    "WARLOCK": [(2100, None)],
    "HUNTER":  [(2101, None)],
    "WARRIOR": [(2102, "DPS"), (2103, "Tank")],
    "PRIEST":  [(2104, "Healer"), (2105, "Shadow")],
    "PALADIN": [(2106, "Retribution"), (2107, "Holy"), (2108, "Protection")],
    "SHAMAN":  [(2109, "Restoration"), (2110, "Enhancement"), (2111, "Elemental")],
    "DRUID":   [(2112, "Restoration"), (2113, "Feral Tank"), (2114, "Balance"), (2115, "Feral DPS")],
}

# Forever Tier 1 Token mapping (from ATT mount hyjal.lua + barrow deeps.lua + hyjal summit.lua + onyxia's lair.lua)
T1_TOKEN_CLASS_GROUP = {
    "WARRIOR": "HARBINGER", "WARLOCK": "HARBINGER", "SHAMAN": "HARBINGER",
    "ROGUE": "SENTINEL",    "PRIEST": "SENTINEL",   "PALADIN": "SENTINEL",
    "MAGE": "WARDEN",       "HUNTER": "WARDEN",     "DRUID": "WARDEN",
}
T1_TOKEN_SLOTS = [
    {
        "slot": "Head", "boss": "Onyxia", "dungeonKey": "onyxiaslair", "dungeonName": "Onyxia's Lair",
        "HARBINGER": (98969, 279033, "Corrupted Helm of the Harbinger", "The Eyes of the Spire"),
        "SENTINEL":  (98974, 279032, "Corrupted Helm of the Sentinel",  "The Eyes of the Spire"),
        "WARDEN":    (98970, 279031, "Corrupted Helm of the Warden",    "The Eyes of the Spire"),
    },
    {
        "slot": "Shoulder", "boss": "Kathris the Haunted", "dungeonKey": "hyjalsummit", "dungeonName": "Hyjal Summit",
        "HARBINGER": (98981, 279030, "Corrupted Pauldrons of the Harbinger", "The Weight of the World"),
        "SENTINEL":  (98979, 279029, "Corrupted Pauldrons of the Sentinel",  "The Weight of the World"),
        "WARDEN":    (99004, 279028, "Corrupted Pauldrons of the Warden",    "The Weight of the World"),
    },
    {
        "slot": "Chest", "boss": "The Wild King", "dungeonKey": "hyjalsummit", "dungeonName": "Hyjal Summit",
        "HARBINGER": (99019, 279026, "Corrupted Chestguard of the Harbinger", "Heart of Flesh, Heart of Stone"),
        "SENTINEL":  (99025, 279025, "Corrupted Chestguard of the Sentinel",  "Heart of Flesh, Heart of Stone"),
        "WARDEN":    (99020, 279024, "Corrupted Chestguard of the Warden",    "Heart of Flesh, Heart of Stone"),
    },
    {
        "slot": "Hands", "boss": "Ravus", "dungeonKey": "barrowdeeps", "dungeonName": "Barrow Deeps",
        "HARBINGER": (99015, 279036, "Corrupted Gloves of the Harbinger", "Blood Pact"),
        "SENTINEL":  (99010, 279035, "Corrupted Gloves of the Sentinel",  "Blood Pact"),
        "WARDEN":    (99008, 279034, "Corrupted Gloves of the Warden",    "Blood Pact"),
    },
    {
        "slot": "Legs", "boss": "Cache of the Warden", "dungeonKey": "barrowdeeps", "dungeonName": "Barrow Deeps",
        "HARBINGER": (99027, 279039, "Corrupted Leggings of the Harbinger", "A Kingly Tribute"),
        "SENTINEL":  (99030, 279038, "Corrupted Leggings of the Sentinel",  "A Kingly Tribute"),
        "WARDEN":    (99033, 279037, "Corrupted Leggings of the Warden",    "A Kingly Tribute"),
    },
    {
        "slot": "Feet", "boss": "Tracker Stillwind", "dungeonKey": "hyjalsummit", "dungeonName": "Hyjal Summit",
        "HARBINGER": (99036, 279042, "Corrupted Boots of the Harbinger", "The Path of Frost"),
        "SENTINEL":  (99039, 279041, "Corrupted Boots of the Sentinel",  "The Path of Frost"),
        "WARDEN":    (99042, 279040, "Corrupted Boots of the Warden",    "The Path of Frost"),
    },
]

# ATT daily real inst() ID -> DungeonBookForever key + display name (ordered by dungeon level)
REAL_INST_ORDER = [
    (237,  "templeofatalhakkar", "The Temple of Atal'Hakkar"),
    (228,  "blackrockdepths",    "Blackrock Depths"),
    (229,  "blackrockspire",     "Blackrock Spire"),
    (2974, "blackmawhold",       "Blackmaw Hold"),
    (230,  "diremaul",           "Dire Maul"),
    (246,  "scholomance",        "Scholomance"),
    (236,  "stratholme",         "Stratholme"),
    (3001, "shapersterrace",     "The Shaper's Terrace"),
]

# 29-step Tier 0.5 Upgrade Quest Chain (shared steps from ATT 0.5 - dungeon sets.lua & 0.5 Tier 0.5 Sets.lua)
# Class-specific upgrade steps use placeholders replaced per-class & client (Forever vs Era)
T05_CHAIN_STEPS = [
    # (step, title, qA, qH, qClassKey, npcA, mapA, xA, yA, npcH, mapH, xH, yH)
    (1,  "An Earnest Proposition", None, None, "earnest",
         "Deliana", 1455, 0.435, 0.525, "Mokvar", 1454, 0.350, 0.380),
    (2,  "A Supernatural Device", 8922, 8923, None,
         "Deliana", 1455, 0.435, 0.525, "Mokvar", 1454, 0.350, 0.380),
    (3,  "The Ectoplasmic Distiller", 8921, 8921, None,
         "Mux Manascrambler", 1446, 0.524, 0.272, "Mux Manascrambler", 1446, 0.524, 0.272),
    (4,  "Hunting for Ectoplasm", 8924, 8924, None,
         "Mux Manascrambler", 1446, 0.524, 0.272, "Mux Manascrambler", 1446, 0.524, 0.272),
    (5,  "A Portable Power Source", 8925, 8925, None,
         "Mux Manascrambler", 1446, 0.524, 0.272, "Mux Manascrambler", 1446, 0.524, 0.272),
    (6,  "A Shifty Merchant", 8928, 8928, None,
         "Mux Manascrambler", 1446, 0.524, 0.272, "Mux Manascrambler", 1446, 0.524, 0.272),
    (7,  "Return to Deliana / Mokvar", 8977, 8978, None,
         "Mux Manascrambler", 1446, 0.524, 0.272, "Mux Manascrambler", 1446, 0.524, 0.272),
    (8,  "Just Compensation", None, None, "compensation",
         "Deliana", 1455, 0.435, 0.525, "Mokvar", 1454, 0.350, 0.380),
    (9,  "In Search of Anthion", 8929, 8930, None,
         "Deliana", 1455, 0.435, 0.525, "Mokvar", 1454, 0.350, 0.380),
    (10, "Dead Man's Plea", 8945, 8945, None,
         "Anthion Harmon", 1423, 0.262, 0.113, "Anthion Harmon", 1423, 0.262, 0.113),
    (11, "Proof of Life", 8946, 8946, None,
         "Anthion Harmon", 1423, 0.262, 0.113, "Anthion Harmon", 1423, 0.262, 0.113),
    (12, "Anthion's Strange Request", 8947, 8947, None,
         "Anthion Harmon", 1423, 0.262, 0.113, "Anthion Harmon", 1423, 0.262, 0.113),
    (13, "Anthion's Old Friend", 8948, 8948, None,
         "Anthion Harmon", 1423, 0.262, 0.113, "Anthion Harmon", 1423, 0.262, 0.113),
    (14, "Falrin's Vendetta", 8949, 8949, None,
         "Falrin Treeshaper", 1444, 0.589, 0.415, "Falrin Treeshaper", 1444, 0.589, 0.415),
    (15, "The Instigator's Enchantment", 8950, 8950, None,
         "Falrin Treeshaper", 1444, 0.589, 0.415, "Falrin Treeshaper", 1444, 0.589, 0.415),
    (16, "The Challenge", 9015, 9015, None,
         "Anthion Harmon", 1423, 0.262, 0.113, "Anthion Harmon", 1423, 0.262, 0.113),
    (17, "Anthion's Parting Words", None, None, "anthion",
         "Anthion Harmon", 1423, 0.262, 0.113, "Anthion Harmon", 1423, 0.262, 0.113),
    (18, "Bodley's Unfortunate Fate", 8960, 9032, None,
         "Deliana", 1455, 0.435, 0.525, "Mokvar", 1454, 0.350, 0.380),
    (19, "Three Kings of Flame", 8961, 8961, None,
         "Bodley", 1427, 0.348, 0.853, "Bodley", 1427, 0.348, 0.853),
    (20, "Components of Importance", None, None, "comp1",
         "Bodley", 1427, 0.348, 0.853, "Bodley", 1427, 0.348, 0.853),
    (21, "The Left Piece of Lord Valthalak's Amulet", None, None, "left",
         "Bodley", 1427, 0.348, 0.853, "Bodley", 1427, 0.348, 0.853),
    (22, "I See Alcaz Island In Your Future...", 8970, 8970, None,
         "Bodley", 1427, 0.348, 0.853, "Bodley", 1427, 0.348, 0.853),
    (23, "More Components of Importance", None, None, "comp2",
         "Bodley", 1427, 0.348, 0.853, "Bodley", 1427, 0.348, 0.853),
    (24, "The Right Piece of Lord Valthalak's Amulet", None, None, "right",
         "Bodley", 1427, 0.348, 0.853, "Bodley", 1427, 0.348, 0.853),
    (25, "Final Preparations", 8994, 8994, None,
         "Bodley", 1427, 0.348, 0.853, "Bodley", 1427, 0.348, 0.853),
    (26, "Mea Culpa, Lord Valthalak", 8995, 8995, None,
         "Bodley", 1427, 0.348, 0.853, "Bodley", 1427, 0.348, 0.853),
    (27, "Return to Bodley", 8996, 8996, None,
         "Spirit of Lord Valthalak", 1427, 0.348, 0.853, "Spirit of Lord Valthalak", 1427, 0.348, 0.853),
    (28, "Back to the Beginning", 8997, 8998, None,
         "Bodley", 1427, 0.348, 0.853, "Bodley", 1427, 0.348, 0.853),
    (29, "Saving the Best for Last", None, None, "saving",
         "Deliana", 1455, 0.435, 0.525, "Mokvar", 1454, 0.350, 0.380),
]

T05_CLASS_SHARED_Q = {
    "comp1": {
        "WARRIOR": 8962, "MAGE": 8962,
        "WARLOCK": 8963, "DRUID": 8963,
        "HUNTER": 8964, "ROGUE": 8964,
        "PALADIN": 8965, "PRIEST": 8965, "SHAMAN": 8965,
    },
    "left": {
        "WARRIOR": 8966, "MAGE": 8966,
        "WARLOCK": 8967, "DRUID": 8967,
        "HUNTER": 8968, "ROGUE": 8968,
        "PALADIN": 8969, "PRIEST": 8969, "SHAMAN": 8969,
    },
    "comp2": {
        "WARRIOR": 8985, "ROGUE": 8985,
        "DRUID": 8986, "PALADIN": 8986, "SHAMAN": 8986,
        "PRIEST": 8987, "MAGE": 8987,
        "HUNTER": 8988, "WARLOCK": 8988,
    },
    "right": {
        "DRUID": 8989, "PALADIN": 8989, "SHAMAN": 8989,
        "WARRIOR": 8990, "ROGUE": 8990,
        "PRIEST": 8991, "MAGE": 8991,
        "HUNTER": 8992, "WARLOCK": 8992,
    },
}


def fetch_cached(local_path: str, url: str) -> str:
    os.makedirs(os.path.dirname(local_path), exist_ok=True)
    if not os.path.exists(local_path):
        print(f"Downloading {os.path.basename(local_path)}...")
        req = urllib.request.Request(url, headers={"User-Agent": "DungeonBookForever-Builder/1.0"})
        data = urllib.request.urlopen(req, timeout=60).read()
        with open(local_path, "wb") as f:
            f.write(data)
    with open(local_path, "r", encoding="utf-8", errors="replace") as f:
        return f.read()


def lua_str(s: str) -> str:
    if s is None:
        return '""'
    s = str(s).replace("\\", "\\\\").replace('"', '\\"').replace("\r", "").replace("\n", " ")
    return f'"{s}"'


def load_db2():
    item_f_txt = fetch_cached(
        os.path.join(DB2_DIR, f"{BUILD_FOREVER}_Item.csv"),
        f"https://wago.tools/db2/Item/csv?build={BUILD_FOREVER}",
    )
    item_e_txt = fetch_cached(
        os.path.join(DB2_DIR, f"{BUILD_ERA}_Item.csv"),
        f"https://wago.tools/db2/Item/csv?build={BUILD_ERA}",
    )
    sparse_f_txt = fetch_cached(
        os.path.join(DB2_DIR, f"{BUILD_FOREVER}_ItemSparse.csv"),
        f"https://wago.tools/db2/ItemSparse/csv?build={BUILD_FOREVER}",
    )
    sparse_e_txt = fetch_cached(
        os.path.join(DB2_DIR, f"{BUILD_ERA}_ItemSparse.csv"),
        f"https://wago.tools/db2/ItemSparse/csv?build={BUILD_ERA}",
    )
    itemset_f_txt = fetch_cached(
        os.path.join(DB2_DIR, f"{BUILD_FOREVER}_ItemSet.csv"),
        f"https://wago.tools/db2/ItemSet/csv?build={BUILD_FOREVER}",
    )
    itemset_e_txt = fetch_cached(
        os.path.join(DB2_DIR, f"{BUILD_ERA}_ItemSet.csv"),
        f"https://wago.tools/db2/ItemSet/csv?build={BUILD_ERA}",
    )

    items = {}
    for txt in (item_e_txt, item_f_txt):
        for r in csv.DictReader(txt.splitlines()):
            iid = int(r["ID"])
            items[iid] = {
                "classID": int(r.get("ClassID") or 0),
                "subClassID": int(r.get("SubclassID") or 0),
                "invType": int(r.get("InventoryType") or 0),
                "icon": int(r.get("IconFileDataID") or 0),
            }

    sparse = {}
    for txt in (sparse_e_txt, sparse_f_txt):
        for r in csv.DictReader(txt.splitlines()):
            iid = int(r["ID"])
            nm = (r.get("Display_lang") or "").strip()
            if nm:
                sparse[iid] = {
                    "name": nm,
                    "q": int(r.get("OverallQualityID") or 3),
                    "invType": int(r.get("InventoryType") or 0),
                    "allowClass": int(r.get("AllowableClass") or -1),
                }

    def parse_sets(txt):
        out = {}
        for r in csv.DictReader(txt.splitlines()):
            sid = int(r["ID"])
            iids = []
            for idx in range(10):
                v = r.get(f"ItemID_{idx}")
                if v and v.isdigit() and int(v) > 0:
                    iids.append(int(v))
            out[sid] = {"name": (r.get("Name_lang") or "").strip(), "items": iids}
        return out

    return items, sparse, parse_sets(itemset_f_txt), parse_sets(itemset_e_txt)


def parse_loot_sources():
    """Index itemID -> (bossName, dungeonKey, dungeonName, wing) from our already-generated DungeonLoot.lua."""
    with open(LOOT_PATH, "r", encoding="utf-8") as f:
        txt = f.read()

    # Load dungeon display names from tools/build_dungeon_loot.py META
    sys.path.insert(0, TOOLS_DIR)
    import build_dungeon_loot as bdl
    d_names = {k: v[0] for k, v in bdl.META.items()}

    out = {"forever": {}, "era": {}}
    for mode in ("forever", "era"):
        marker = f"ns.DUNGEON_LOOT_SOURCES.{mode} = function() return {{"
        start = txt.find(marker)
        if start < 0:
            continue
        end = txt.find("\nns.DUNGEON_LOOT_SOURCES.", start + len(marker))
        sec = txt[start:end] if end > 0 else txt[start:]
        cur_dkey = None
        for ln in sec.splitlines():
            dm = re.match(r"^\t([a-z0-9_]+)\s*=\s*\{", ln)
            if dm and dm.group(1) not in ("bosses", "wings"):
                cur_dkey = dm.group(1)
                continue
            if not cur_dkey:
                continue
            bm = re.search(r'n="([^"]+)"', ln)
            sm = re.search(r's="([^"]+)"', ln)
            wm = re.search(r'w="([^"]+)"', ln)
            tm = re.search(r'\bt="([^"]+)"', ln)
            if bm and sm:
                bname = bm.group(1)
                wing = wm.group(1) if wm else None
                for tup in sm.group(1).split(";"):
                    parts = tup.split("|")
                    if parts and parts[0].isdigit():
                        iid = int(parts[0])
                        if iid not in out[mode]:
                            out[mode][iid] = (bname, cur_dkey, d_names.get(cur_dkey, cur_dkey), wing)
            elif tm:
                for tup in tm.group(1).split(";"):
                    parts = tup.split("|")
                    if parts and parts[0].isdigit():
                        iid = int(parts[0])
                        if iid not in out[mode]:
                            out[mode][iid] = ("Trash Drops", cur_dkey, d_names.get(cur_dkey, cur_dkey), None)
    return out


def parse_undermine_reals(items_db, sparse_db):
    ut_path = os.path.join(ATT_FOREVER_DIR, "undermine trader.lua")
    ut = fetch_cached(
        ut_path,
        "https://raw.githubusercontent.com/ATTWoWAddon/AllTheThings/master/"
        + urllib.parse.quote(".contrib/.db/forever/expansion features/undermine trader.lua"),
    )

    # 1. Daily boss HQTs grouped by inst(ID)
    inst_bosses = {}
    for m in re.finditer(r"inst\((\d+),\s*\{([\s\S]*?)\n\t{5}\}\)", ut):
        inst_id = int(m.group(1))
        body = m.group(2)
        bosses = []
        for hm in re.finditer(r"hqt\((\d+),\s*name\(HEADERS\.NPC,\s*(\d+)\)\),\s*--\s*([^\n]+)", body):
            hq = int(hm.group(1))
            npc = int(hm.group(2))
            nm = re.sub(r"\s*\(.*?\)\s*", "", hm.group(3)).strip()
            nm = re.sub(r"\s*<[^>]+>", "", nm).strip()
            bosses.append((hq, npc, nm))
        inst_bosses[inst_id] = bosses

    daily_dungeons = []
    for inst_id, dkey, dname in REAL_INST_ORDER:
        daily_dungeons.append((dkey, dname, inst_bosses.get(inst_id, [])))

    # 2. Weekly & intro quests
    weekly_quests = []
    q_block = ut[ut.find("n(QUESTS,"):ut.find("n(VENDORS,")]
    for qm in re.finditer(r"q\((\d+),\s*\{\s*--\s*([^\n]+)\n([\s\S]*?)\n\t{3}\}\)", q_block):
        qid = int(qm.group(1))
        qname = qm.group(2).strip()
        qbody = qm.group(3)
        is_weekly = "isWeekly = true" in qbody
        objs = [om.group(1).strip() for om in re.finditer(r"objective\(\d+,\s*\{\s*--\s*0/1\s*([^\n]+)", qbody)]
        weekly_quests.append((qid, qname, is_weekly, objs))

    # 3. Pix Xizzix vendor items: tur(cost, i(itemID...)) -- Name
    vendor_items = []
    v_block = ut[ut.find("n(VENDORS,"):]
    for vm in re.finditer(r"tur\((\d+),\s*i\((\d+)[^\n]*--\s*([^\n]+)", v_block):
        cost = int(vm.group(1))
        iid = int(vm.group(2))
        att_name = vm.group(3).strip()
        im = items_db.get(iid, {})
        sp = sparse_db.get(iid, {})
        nm = sp.get("name") or att_name
        inv = im.get("invType") or sp.get("invType") or 0
        slot = "Crate" if iid == 272151 else INV_SLOT.get(inv, "Misc")
        cid = im.get("classID", 4)
        sub = im.get("subClassID", 0) if cid == 4 else 0
        # Default quality: crate=2, 100-real belts=4 (epic), others=3 (rare); overridden by ItemSparse & live client!
        if sp.get("q"):
            q = sp["q"]
        elif iid == 272151:
            q = 2
        elif cost == 100:
            q = 4
        else:
            q = 3
        # Class restriction from Relic subclass (7=Libram->PALADIN, 8=Idol->DRUID, 9=Totem->SHAMAN) or AllowableClass
        cls = None
        if cid == 4 and sub == 7:
            cls = "PALADIN"
        elif cid == 4 and sub == 8:
            cls = "DRUID"
        elif cid == 4 and sub == 9:
            cls = "SHAMAN"
        elif sp.get("allowClass", -1) > 0:
            mask = sp["allowClass"]
            hits = [c for c, bit in CLASS_MASK_BIT.items() if (mask & bit) != 0]
            if len(hits) == 1:
                cls = hits[0]
        vendor_items.append({
            "id": iid, "cost": cost, "q": q, "slot": slot, "sub": sub, "cls": cls, "name": nm,
        })

    return daily_dungeons, weekly_quests, vendor_items


def parse_t05_file(filepath, items_db, sparse_db):
    """Parse ATT 0.5 dungeon sets Lua file -> per-class upgrade quests & reward sets."""
    with open(filepath, "r", encoding="utf-8") as f:
        txt = f.read()

    # Split per cl(CLASS, { ... }) regardless of tab depth (Forever=1 tab, Classic Era=3 tabs)
    cl_matches = list(re.finditer(r"^(\t+)cl\(([A-Z]+),\s*\{", txt, re.M))
    q_sec_m = re.search(r"^\t+n\(QUESTS,", txt, re.M)
    q_sec_pos = q_sec_m.start() if q_sec_m else len(txt)

    class_quests = {}  # class -> { earnest/compensation/anthion/saving: [qA, qH] }
    class_t05_sets = {}  # class -> list of (specName, [itemDicts])

    q_name_map = {
        "An Earnest Proposition": "earnest",
        "Just Compensation": "compensation",
        "Anthion's Parting Words": "anthion",
        "Saving the Best for Last": "saving",
    }

    for idx, cm in enumerate(cl_matches):
        base_tabs = cm.group(1)
        cls = cm.group(2)
        pos = cm.start()
        end_pos = cl_matches[idx + 1].start() if idx + 1 < len(cl_matches) else q_sec_pos
        sec = txt[pos:end_pos]
        class_quests[cls] = {}

        # Match either `<tabs>\t{ -- <Quest Name>` OR `<tabs>\tq(<id>, { -- <Quest Name> [A]/[H]`
        q_indent = re.escape(base_tabs + "\t")
        q_blocks = list(re.finditer(
            rf"^{q_indent}(?:q\((\d+),\s*)?\{{\s*--\s*([^\n]+)", sec, re.M
        ))
        slot_variants = {}  # spec_key -> list of (itemId, name, qTitle, qId)

        for bi, bm in enumerate(q_blocks):
            direct_qid = int(bm.group(1)) if bm.group(1) else None
            raw_title = bm.group(2).strip()
            clean_title = re.sub(r"\s*\[[AH]\]\s*$", "", raw_title).strip()
            qkey = q_name_map.get(clean_title)
            if not qkey:
                continue
            b_end = q_blocks[bi + 1].start() if bi + 1 < len(q_blocks) else len(sec)
            body = sec[bm.start():b_end]

            pair = class_quests[cls].get(qkey, [None, None])
            if direct_qid:
                if "[A]" in raw_title or "ALLIANCE_ONLY" in body:
                    pair[0] = direct_qid
                elif "[H]" in raw_title or "HORDE_ONLY" in body:
                    pair[1] = direct_qid
                else:
                    if not pair[0]:
                        pair[0] = direct_qid
                    if not pair[1]:
                        pair[1] = direct_qid
            else:
                mA = re.search(r"allianceQuestData\s*=\s*q\((\d+)", body)
                mH = re.search(r"hordeQuestData\s*=\s*q\((\d+)", body)
                if mA:
                    pair[0] = int(mA.group(1))
                if mH:
                    pair[1] = int(mH.group(1))
            class_quests[cls][qkey] = pair
            rep_qid = pair[0] or pair[1] or direct_qid

            # Extract reward items inside the quest's top-level `groups = { ... }`
            g_indent = re.escape(base_tabs + "\t\t")
            gm_list = list(re.finditer(rf"^{g_indent}groups\s*=\s*\{{", body, re.M))
            if not gm_list:
                continue
            g_body = body[gm_list[-1].start():]
            item_indent = re.escape(base_tabs + "\t\t\t")
            sub_indent = re.escape(base_tabs + "\t\t\t\t")
            # Check if rewards are wrapped in spec bundle items `i(227xxx, { -- <Spec> ... Set`
            bundles = list(re.finditer(
                rf"^{item_indent}i\((\d+),\s*\{{\s*--\s*([^\n]+)\n([\s\S]*?)\n{item_indent}\}}\),",
                g_body, re.M
            ))
            if bundles:
                for bnd in bundles:
                    btitle = bnd.group(2).strip()
                    spec = btitle.split()[0]
                    cm_spec = re.search(rf"^{sub_indent}--\s*([^\n]+)", bnd.group(3), re.M)
                    if cm_spec and len(cm_spec.group(1).strip()) <= 24:
                        spec = cm_spec.group(1).strip()
                    elif spec.endswith("'s"):
                        spec = spec[:-2]
                    for im in re.finditer(r"i\((\d+)\),?\s*--\s*([^\n]+)", bnd.group(3)):
                        slot_variants.setdefault(spec, []).append((int(im.group(1)), im.group(2).strip(), clean_title, rep_qid))
            else:
                # Direct items at `groups` top level (either inline `groups = { i(22108) }, -- Name` or multi-line)
                direct = [(int(im.group(1)), im.group(2).strip()) for im in re.finditer(rf"^{item_indent}i\((\d+)\),?\s*--\s*([^\n]+)", g_body, re.M)]
                if not direct:
                    # Single-line Classic Era style: `groups = { i(22108) }, -- Feralheart Bracers`
                    m1 = re.search(r"groups\s*=\s*\{\s*i\((\d+)\)\s*\},?\s*--\s*([^\n]+)", g_body)
                    if m1:
                        direct = [(int(m1.group(1)), m1.group(2).strip())]
                for di, (iid, inm) in enumerate(direct):
                    slot_variants.setdefault(f"_direct_{di}", []).append((iid, inm, clean_title, rep_qid))

        named_specs = [k for k in slot_variants.keys() if not k.startswith("_direct_")]
        direct_keys = sorted([k for k in slot_variants.keys() if k.startswith("_direct_")])
        if named_specs:
            assembled = []
            for si, spec in enumerate(named_specs):
                rows = list(slot_variants[spec])
                dk = f"_direct_{si}"
                if dk in slot_variants:
                    rows.extend(slot_variants[dk])
                by_slot = {}
                for iid, inm, qtitle, qid in rows:
                    im = items_db.get(iid, {})
                    sp = sparse_db.get(iid, {})
                    inv = im.get("invType") or sp.get("invType") or 0
                    slot = INV_SLOT.get(inv, "Misc")
                    if slot in SLOT_ORDER and slot not in by_slot:
                        by_slot[slot] = {
                            "id": iid, "slot": slot,
                            "q": sp.get("q") or (4 if slot in ("Head", "Chest", "Hands", "Feet") else 3),
                            "name": sp.get("name") or inm,
                            "src": qtitle, "questId": qid,
                        }
                pieces = sorted(by_slot.values(), key=lambda x: SLOT_ORDER.get(x["slot"], 99))
                assembled.append((spec, pieces))
            class_t05_sets[cls] = assembled
        else:
            by_slot = {}
            for dk in direct_keys:
                for iid, inm, qtitle, qid in slot_variants[dk]:
                    im = items_db.get(iid, {})
                    sp = sparse_db.get(iid, {})
                    inv = im.get("invType") or sp.get("invType") or 0
                    slot = INV_SLOT.get(inv, "Misc")
                    if slot in SLOT_ORDER and slot not in by_slot:
                        by_slot[slot] = {
                            "id": iid, "slot": slot,
                            "q": sp.get("q") or (4 if slot in ("Head", "Chest", "Hands", "Feet") else 3),
                            "name": sp.get("name") or inm,
                            "src": qtitle, "questId": qid,
                        }
            pieces = sorted(by_slot.values(), key=lambda x: SLOT_ORDER.get(x["slot"], 99))
            class_t05_sets[cls] = [(None, pieces)]

    return class_quests, class_t05_sets


def parse_mount_hyjal_t1_names():
    mh_path = os.path.join(ATT_FOREVER_DIR, "mount hyjal.lua")
    mh = fetch_cached(
        mh_path,
        "https://raw.githubusercontent.com/ATTWoWAddon/AllTheThings/master/"
        + urllib.parse.quote(".contrib/.db/forever/zones/kalimdor/mount hyjal.lua"),
    )
    names = {}
    for m in re.finditer(r"i\((\d+)\),?\s*--\s*([^\n]+)", mh):
        iid = int(m.group(1))
        if iid >= 280000:
            nm = re.sub(r"\s*\(.*?\)\s*$", "", m.group(2)).strip()
            names[iid] = nm
    return names


def build_t0_pieces(set_id, itemsets, items_db, sparse_db, loot_idx):
    s = itemsets.get(set_id, {})
    pieces = []
    for iid in s.get("items", []):
        im = items_db.get(iid, {})
        sp = sparse_db.get(iid, {})
        inv = im.get("invType") or sp.get("invType") or 0
        slot = INV_SLOT.get(inv, "Misc")
        linfo = loot_idx.get(iid)
        if linfo:
            bname, dkey, dname, wing = linfo
            src = f"{bname} — {dname}" if not wing else f"{bname} — {dname} ({wing})"
        else:
            bname, dkey, src = None, None, "Dungeon Drop"
        pieces.append({
            "id": iid, "slot": slot, "q": sp.get("q") or 3,
            "name": sp.get("name") or f"Item #{iid}",
            "src": src, "dungeonKey": dkey,
        })
    pieces.sort(key=lambda x: SLOT_ORDER.get(x["slot"], 99))
    return s.get("name", "Tier 0"), pieces


def build_forever_t1_pieces(cls, set_id, itemsets, items_db, sparse_db, mh_names):
    s = itemsets.get(set_id, {})
    set_name = s.get("name", "Tier 1")
    tgroup = T1_TOKEN_CLASS_GROUP[cls]
    slot_lookup = {entry["slot"]: entry for entry in T1_TOKEN_SLOTS}
    pieces = []
    for iid in s.get("items", []):
        im = items_db.get(iid, {})
        sp = sparse_db.get(iid, {})
        inv = im.get("invType") or sp.get("invType") or 0
        slot = INV_SLOT.get(inv, "Misc")
        nm = sp.get("name") or mh_names.get(iid) or f"{set_name} ({slot})"
        tinfo = slot_lookup.get(slot)
        if tinfo:
            qid, tok_id, _, qname = tinfo[tgroup]
            src = f"{tinfo['boss']} — {tinfo['dungeonName']}"
            dkey = tinfo["dungeonKey"]
        else:
            qid, tok_id, src, dkey = None, None, "Raid Token", None
        pieces.append({
            "id": iid, "slot": slot, "q": 4, "name": nm,
            "src": src, "dungeonKey": dkey, "questId": qid, "tokenId": tok_id,
        })
    pieces.sort(key=lambda x: SLOT_ORDER.get(x["slot"], 99))
    return set_name, pieces


def build_era_raid_tier(set_id, itemsets, items_db, sparse_db, loot_idx, fallback_src):
    s = itemsets.get(set_id, {})
    pieces = []
    for iid in s.get("items", []):
        im = items_db.get(iid, {})
        sp = sparse_db.get(iid, {})
        inv = im.get("invType") or sp.get("invType") or 0
        slot = INV_SLOT.get(inv, "Misc")
        linfo = loot_idx.get(iid)
        if linfo:
            bname, dkey, dname, _ = linfo
            src = f"{bname} — {dname}"
        else:
            dkey, src = None, fallback_src
        pieces.append({
            "id": iid, "slot": slot, "q": sp.get("q") or 4,
            "name": sp.get("name") or f"Item #{iid}",
            "src": src, "dungeonKey": dkey,
        })
    pieces.sort(key=lambda x: SLOT_ORDER.get(x["slot"], 99))
    return s.get("name", "Raid Set"), pieces


def emit_chain_lua(class_quests):
    lines = []
    for step, title, qA, qH, qck, npcA, mapA, xA, yA, npcH, mapH, xH, yH in T05_CHAIN_STEPS:
        parts = [
            f"s = {step}",
            f"n = {lua_str(title)}",
            f"nA = {lua_str(npcA)}", f"mA = {mapA}", f"xA = {xA:.3f}", f"yA = {yA:.3f}",
            f"nH = {lua_str(npcH)}", f"mH = {mapH}", f"xH = {xH:.3f}", f"yH = {yH:.3f}",
        ]
        if qck:
            if qck in T05_CLASS_SHARED_Q:
                cm = ", ".join(f"{c} = {qid}" for c, qid in T05_CLASS_SHARED_Q[qck].items())
                parts.append(f"qC = {{ {cm} }}")
            else:
                cmA, cmH = [], []
                for c in CLASSES:
                    pair = class_quests.get(c, {}).get(qck)
                    if pair:
                        if pair[0]:
                            cmA.append(f"{c} = {pair[0]}")
                        if pair[1]:
                            cmH.append(f"{c} = {pair[1]}")
                if cmA:
                    parts.append("qCA = { " + ", ".join(cmA) + " }")
                if cmH:
                    parts.append("qCH = { " + ", ".join(cmH) + " }")
        else:
            parts.append(f"qA = {qA}")
            parts.append(f"qH = {qH}")
        lines.append("\t\t\t{ " + ", ".join(parts) + " },")
    return lines


def emit_pieces_lua(pieces):
    out = []
    for p in pieces:
        parts = [
            f"id = {p['id']}",
            f"sl = {lua_str(p['slot'])}",
            f"q = {p['q']}",
            f"n = {lua_str(p['name'])}",
            f"src = {lua_str(p['src'])}",
        ]
        if p.get("dungeonKey"):
            parts.append(f"dk = {lua_str(p['dungeonKey'])}")
        if p.get("questId"):
            parts.append(f"qid = {p['questId']}")
        if p.get("tokenId"):
            parts.append(f"tok = {p['tokenId']}")
        out.append("\t\t\t\t\t{ " + ", ".join(parts) + " },")
    return out


def main():
    items_db, sparse_db, sets_f, sets_e = load_db2()
    loot_idx = parse_loot_sources()
    daily_dungeons, weekly_quests, vendor_items = parse_undermine_reals(items_db, sparse_db)

    t05_f_quests, t05_f_sets = parse_t05_file(
        os.path.join(ATT_FOREVER_DIR, "0.5 - dungeon sets.lua"), items_db, sparse_db
    )
    t05_e_quests, t05_e_sets = parse_t05_file(
        os.path.join(ATT_CLASSIC_DIR, "0.5 Tier 0.5 Sets.lua"), items_db, sparse_db
    )
    mh_names = parse_mount_hyjal_t1_names()

    lines = [
        "-- Generated by tools/build_endgame_data.py from AllTheThings (MIT) and Blizzard DB2.",
        "-- Do not edit by hand; re-run `python tools/build_endgame_data.py` to refresh.",
        "local _, ns = ...",
        "",
        "ns.UNDERMINE_REALS = {",
        "\tcurrencyID = 3469,",
        "\ticon = 133799,",
        "\tmaxCap = 165,",
        '\tvendor = { npcId = 227853, name = "Pix Xizzix", mapID = 1434, nx = 0.285, ny = 0.758 },',
        "\tvendorItems = {",
    ]
    for vi in vendor_items:
        cls_part = f", cls = {lua_str(vi['cls'])}" if vi["cls"] else ""
        lines.append(
            f"\t\t{{ id = {vi['id']}, cost = {vi['cost']}, q = {vi['q']}, sl = {lua_str(vi['slot'])}, "
            f"sub = {vi['sub']}{cls_part}, n = {lua_str(vi['name'])} }},"
        )
    lines.append("\t},")
    lines.append("\tdailyDungeons = {")
    total_daily_bosses = 0
    for dkey, dname, bosses in daily_dungeons:
        total_daily_bosses += len(bosses)
        b_strs = [f"{{ hqt = {hq}, id = {npc}, n = {lua_str(nm)} }}" for hq, npc, nm in bosses]
        lines.append(f"\t\t{{ key = {lua_str(dkey)}, name = {lua_str(dname)}, bosses = {{ {', '.join(b_strs)} }} }},")
    lines.append("\t},")
    lines.append("\tweeklyQuests = {")
    for qid, qname, is_weekly, objs in weekly_quests:
        o_str = ", ".join(lua_str(o) for o in objs)
        lines.append(
            f"\t\t{{ id = {qid}, n = {lua_str(qname)}, weekly = {'true' if is_weekly else 'false'}, "
            f"objs = {{ {o_str} }} }},"
        )
    lines.append("\t},")
    lines.append("}")
    lines.append("")

    # Tier Sets Data
    lines.append("ns.TIER_SETS_DATA = {")
    lines.append("\tt05Chain = {")
    lines.append("\t\tforever = {")
    lines.extend(emit_chain_lua(t05_f_quests))
    lines.append("\t\t},")
    lines.append("\t\tera = {")
    lines.extend(emit_chain_lua(t05_e_quests))
    lines.append("\t\t},")
    lines.append("\t},")

    # Forever Tier 1 Token Quests
    lines.append("\tt1Tokens = {")
    lines.append('\t\tnpcId = 268044, name = "Loren Ravenlock", mapID = 2482, nx = 0.686, ny = 0.476,')
    cg_str = ", ".join(f"{c} = {lua_str(g)}" for c, g in T1_TOKEN_CLASS_GROUP.items())
    lines.append(f"\t\tclassGroup = {{ {cg_str} }},")
    lines.append("\t\tslots = {")
    for slot_rec in T1_TOKEN_SLOTS:
        g_parts = []
        for grp in ("HARBINGER", "SENTINEL", "WARDEN"):
            qid, tok_id, tok_nm, qnm = slot_rec[grp]
            g_parts.append(
                f"{grp} = {{ q = {qid}, tok = {tok_id}, tokName = {lua_str(tok_nm)}, qName = {lua_str(qnm)} }}"
            )
        lines.append(
            f"\t\t\t{{ sl = {lua_str(slot_rec['slot'])}, boss = {lua_str(slot_rec['boss'])}, "
            f"dk = {lua_str(slot_rec['dungeonKey'])}, dn = {lua_str(slot_rec['dungeonName'])}, "
            + ", ".join(g_parts) + " },"
        )
    lines.append("\t\t},")
    lines.append("\t},")

    # Forever per-class Tier 0 / Tier 0.5 / Tier 1
    lines.append("\tforever = {")
    f_t05_cnt, f_t1_cnt = 0, 0
    for cls in CLASSES:
        lines.append(f"\t\t{cls} = {{")
        # Tier 0
        t0_name, t0_pieces = build_t0_pieces(T0_SETS[cls], sets_f, items_db, sparse_db, loot_idx["forever"])
        lines.append(f'\t\t\t{{ tier = "t0", label = "Tier 0", name = {lua_str(t0_name)}, items = {{')
        lines.extend(emit_pieces_lua(t0_pieces))
        lines.append("\t\t\t} },")
        # Tier 0.5 (all spec variants from Forever 0.5 - dungeon sets.lua)
        t05_base_name = sets_f.get(T05_ERA_SETS[cls], {}).get("name", "Tier 0.5")
        for spec, pieces in t05_f_sets.get(cls, []):
            if not pieces:
                continue
            f_t05_cnt += 1
            sp_part = f", spec = {lua_str(spec)}" if spec else ""
            lines.append(f'\t\t\t{{ tier = "t05", label = "Tier 0.5", name = {lua_str(t05_base_name)}{sp_part}, items = {{')
            lines.extend(emit_pieces_lua(pieces))
            lines.append("\t\t\t} },")
        # Tier 1 (Forever Phase 1 sets)
        for sid, spec in T1_FOREVER_SETS[cls]:
            f_t1_cnt += 1
            t1_name, t1_pieces = build_forever_t1_pieces(cls, sid, sets_f, items_db, sparse_db, mh_names)
            sp_part = f", spec = {lua_str(spec)}" if spec else ""
            lines.append(f'\t\t\t{{ tier = "t1", label = "Tier 1", name = {lua_str(t1_name)}{sp_part}, items = {{')
            lines.extend(emit_pieces_lua(t1_pieces))
            lines.append("\t\t\t} },")
        lines.append("\t\t},")
    lines.append("\t},")

    # Classic Era per-class Tier 0 / Tier 0.5 / Tier 1 / Tier 2
    lines.append("\tera = {")
    for cls in CLASSES:
        lines.append(f"\t\t{cls} = {{")
        t0_name, t0_pieces = build_t0_pieces(T0_SETS[cls], sets_e, items_db, sparse_db, loot_idx["era"])
        lines.append(f'\t\t\t{{ tier = "t0", label = "Tier 0", name = {lua_str(t0_name)}, items = {{')
        lines.extend(emit_pieces_lua(t0_pieces))
        lines.append("\t\t\t} },")
        # Era Tier 0.5: prefer ATT quest-linked items; fall back to ItemSet.db2 511..519
        t05_name = sets_e.get(T05_ERA_SETS[cls], {}).get("name", "Tier 0.5")
        e_list = t05_e_sets.get(cls, [])
        e_pieces = e_list[0][1] if (e_list and len(e_list[0][1]) >= 8) else []
        if len(e_pieces) < 8:
            # Fill missing slots from ItemSet.db2
            have_slots = {p["slot"] for p in e_pieces}
            q_by_slot = {
                "Wrist": "An Earnest Proposition", "Waist": "Just Compensation", "Hands": "Just Compensation",
                "Feet": "Anthion's Parting Words", "Legs": "Anthion's Parting Words", "Shoulder": "Anthion's Parting Words",
                "Head": "Saving the Best for Last", "Chest": "Saving the Best for Last",
            }
            for iid in sets_e.get(T05_ERA_SETS[cls], {}).get("items", []):
                im = items_db.get(iid, {})
                sp = sparse_db.get(iid, {})
                inv = im.get("invType") or sp.get("invType") or 0
                slot = INV_SLOT.get(inv, "Misc")
                if slot in SLOT_ORDER and slot not in have_slots:
                    e_pieces.append({
                        "id": iid, "slot": slot, "q": sp.get("q") or 3,
                        "name": sp.get("name") or f"Item #{iid}",
                        "src": q_by_slot.get(slot, "Tier 0.5 Quest"),
                    })
            e_pieces.sort(key=lambda x: SLOT_ORDER.get(x["slot"], 99))
        lines.append(f'\t\t\t{{ tier = "t05", label = "Tier 0.5", name = {lua_str(t05_name)}, items = {{')
        lines.extend(emit_pieces_lua(e_pieces))
        lines.append("\t\t\t} },")
        t1_name, t1_pieces = build_era_raid_tier(T1_ERA_SETS[cls], sets_e, items_db, sparse_db, loot_idx["era"], "Molten Core")
        lines.append(f'\t\t\t{{ tier = "t1", label = "Tier 1", name = {lua_str(t1_name)}, items = {{')
        lines.extend(emit_pieces_lua(t1_pieces))
        lines.append("\t\t\t} },")
        t2_name, t2_pieces = build_era_raid_tier(T2_ERA_SETS[cls], sets_e, items_db, sparse_db, loot_idx["era"], "Blackwing Lair")
        lines.append(f'\t\t\t{{ tier = "t2", label = "Tier 2", name = {lua_str(t2_name)}, items = {{')
        lines.extend(emit_pieces_lua(t2_pieces))
        lines.append("\t\t\t} },")
        lines.append("\t\t},")
    lines.append("\t},")
    lines.append("}")
    lines.append("")

    with open(OUT_PATH, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(lines))

    print(
        f"Wrote {OUT_PATH}: {len(vendor_items)} Pix Xizzix items, "
        f"{total_daily_bosses} daily Real bosses across {len(daily_dungeons)} dungeons, "
        f"{len(weekly_quests)} Real quests, "
        f"{len(T05_CHAIN_STEPS)} Tier 0.5 chain steps, "
        f"{f_t05_cnt} Forever T0.5 spec sets, {f_t1_cnt} Forever T1 sets."
    )


if __name__ == "__main__":
    main()
