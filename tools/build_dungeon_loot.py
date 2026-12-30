"""Builds DungeonBookForever/DungeonLoot.lua: what the bosses, rare creatures, chests and other creatures of every dungeon
and raid drop, once for WoW Forever and once for Classic Era.

Sources, downloaded into .cache/ (git-ignored):
- AllTheThings, https://github.com/ATTWoWAddon/AllTheThings, MIT licence (its notice is in
  DungeonBookForever/THIRD-PARTY-NOTICES.txt): which creature or chest drops which item.
  WoW Forever: .contrib/.db/forever/dungeons & raids/
  Classic Era: .contrib/.db/standard/01 - Dungeons Raids/01 - Classic/
- EG Link output by Efficient Games, https://github.com/JIVESCORP/eg-link-output-wowf, CC BY 4.0: the levels,
  portrait display IDs and observed item drop rates players saw on WoW Forever.
- The Classic Era client's own item table (ItemSparse, through wago.tools): item names, quality, level and slot.

Usage:
    python tools/build_dungeon_loot.py            uses what is in .cache/, downloads what is missing; AllTheThings' files
                                                  again when ATT_COMMIT is not the commit they are from
    python tools/build_dungeon_loot.py --refresh  downloads everything again
"""
import csv
import io
import json
import os
import re
import sys
import urllib.parse
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CACHE = os.path.join(ROOT, ".cache")
OUT_PATH = os.path.join(ROOT, "DungeonBookForever", "DungeonLoot.lua")
REFRESH = "--refresh" in sys.argv
ATT_READY = False  # AllTheThings' files were looked at in this run

ATT_REPO = "ATTWoWAddon/AllTheThings"
ATT_COMMIT = "db47e08eae8304e8f48430b2eecd49812d0ed9ce"  # build_bis_data.py has its own: move both together
ATT_DIRS = {
    "forever": ".contrib/.db/forever/dungeons & raids",
    "era": ".contrib/.db/standard/01 - Dungeons Raids/01 - Classic",
}
EG_REPO = "JIVESCORP/eg-link-output-wowf"
EG_BUILDS = 6  # the newest WoW Forever builds whose creature levels & display IDs are read
BUILD_ERA = "1.15.9.71313"
BUILD_FOREVER = "1.60.1.71542"
BUILD_RETAIL_JEC = "12.1.7.71586"

# The client each table is for: its version (for AllTheThings' "#if AFTER 4.0.3" lines and timelines)
CLIENT_VERSION = {"forever": (1, 60, 1), "era": (1, 15, 9)}
EXPANSIONS = {
    "TBC": (2, 0, 1), "WRATH": (3, 0, 2), "CATA": (4, 0, 1), "MOP": (5, 0, 4), "WOD": (6, 0, 2), "LEGION": (7, 0, 3),
    "BFA": (8, 0, 1), "SL": (9, 0, 1), "DF": (10, 0, 2), "TWW": (11, 0, 2), "MID": (12, 0, 0),
}
# Build flags AllTheThings tests with "#if": both clients are of the Classic family, neither is TBC or Wrath
FLAGS = {"ANYCLASSIC": True, "TBC": False, "WRATH": False, "OBJECTIVES": False}

# Our dungeon keys, in the Book's words: name, levels, raid, WoW Forever only, entrance map/coords, and instance MapID
META = {
    "ragefirechasm":          ("Ragefire Chasm", 13, 18, False, False, 1454, 0.526, 0.490, 389),
    "hallofthanes":           ("The Hall of Thanes", 13, 20, False, True, 1455, 0.277, 0.479, 3065),
    "ruinsoflordaeron":       ("Ruins of Lordaeron", 15, 22, False, True, 1458, 0.725, 0.114, 2999),
    "deadmines":              ("The Deadmines", 17, 26, False, False, 1436, 0.425, 0.717, 36),
    "wailingcaverns":         ("Wailing Caverns", 17, 24, False, False, 1413, 0.462, 0.362, 43),
    "shadowfangkeep":         ("Shadowfang Keep", 22, 30, False, False, 1421, 0.448, 0.678, 33),
    "blackfathomdeeps":       ("Blackfathom Deeps", 24, 32, False, False, 1440, 0.145, 0.142, 48),
    "stockade":               ("The Stockade", 24, 32, False, False, 1453, 0.423, 0.590, 34),
    "excavationsitewetlands": ("Excavation Site: Wetlands", 26, 33, False, True, 1437, 0.478, 0.562, 2998),
    "cityofdalaran":          ("City of Dalaran", 28, 35, False, True, 1416, 0.085, 0.593, 2959),
    "scarletmonastery":       ("Scarlet Monastery", 26, 45, False, False, 1420, 0.854, 0.322, 189),
    "gnomeregan":             ("Gnomeregan", 29, 38, False, False, 1426, 0.243, 0.398, 90),
    "razorfenkraul":          ("Razorfen Kraul", 29, 38, False, False, 1413, 0.429, 0.902, 47),
    "drownedcity":            ("The Drowned City", 35, 42, False, True, 1434, 0.213, 0.278, 2970),
    "razorfendowns":          ("Razorfen Downs", 37, 46, False, False, 1413, 0.491, 0.941, 129),
    "kroldokstronghold":      ("Krol'dok Stronghold", 40, 47, False, True, 2548, 0.375, 0.373, 3039),
    "uldaman":                ("Uldaman", 41, 51, False, False, 1418, 0.428, 0.134, 70),
    "zulfarrak":              ("Zul'Farrak", 44, 54, False, False, 1446, 0.387, 0.200, 209),
    "maraudon":               ("Maraudon", 46, 55, False, False, 1443, 0.291, 0.625, 349),
    "alcazprison":            ("Alcaz Prison", 48, 55, False, True, 1445, 0.753, 0.141, 2994),
    "templeofatalhakkar":     ("The Temple of Atal'Hakkar", 50, 56, False, False, 1435, 0.699, 0.536, 109),
    "blackrockdepths":        ("Blackrock Depths", 52, 60, False, False, 1427, 0.348, 0.853, 230),
    "blackrockspire":         ("Blackrock Spire", 55, 60, False, False, 1427, 0.348, 0.853, 229),
    "blackmawhold":           ("Blackmaw Hold", 55, 60, False, True, 1447, 0.386, 0.332, 2974),
    "diremaul":               ("Dire Maul", 55, 60, False, False, 1444, 0.589, 0.415, 429),
    "scholomance":            ("Scholomance", 58, 60, False, False, 1422, 0.697, 0.732, 289),
    "stratholme":             ("Stratholme", 58, 60, False, False, 1423, 0.308, 0.144, 329),
    "shapersterrace":         ("The Shaper's Terrace", 58, 60, False, True, 1449, 0.481, 0.061, 3001),
    "onyxiaslair":            ("Onyxia's Lair", 60, 60, True, False, 1445, 0.526, 0.768, 249),
    "moltencore":             ("Molten Core", 60, 60, True, False, 1427, 0.348, 0.853, 409),
    "blackwinglair":          ("Blackwing Lair", 60, 60, True, False, 1427, 0.348, 0.853, 469),
    "zulgurub":               ("Zul'Gurub", 60, 60, True, False, 1434, 0.539, 0.176, 309),
    "ruinsofahnqiraj":        ("Ruins of Ahn'Qiraj", 60, 60, True, False, 1451, 0.286, 0.924, 509),
    "templeofahnqiraj":       ("Temple of Ahn'Qiraj", 60, 60, True, False, 1451, 0.286, 0.924, 531),
    "naxxramas":              ("Naxxramas", 60, 60, True, False, 1423, 0.398, 0.258, 533),
    "barrowdeeps":            ("Barrow Deeps", 60, 60, True, True, 2482, 0.460, 0.560, 3052),
    "hyjalsummit":            ("Hyjal Summit", 60, 60, True, True, 2482, 0.630, 0.240, 2981),
}

# The markers AllTheThings puts on a dungeon's wings, and the wing's name in English and Turkish
WING_MARKERS = {
    "SCARLET_MONASTERY_GRAVEYARD_HEADER": ("Graveyard", "Mezarlık"),
    "SCARLET_MONASTERY_LIBRARY_HEADER": ("Library", "Kütüphane"),
    "SCARLET_MONASTERY_ARMORY_HEADER": ("Armory", "Cephanelik"),
    "SCARLET_MONASTERY_CATHEDRAL_HEADER": ("Cathedral", "Katedral"),
    "LOWER_BLACKROCK_SPIRE": ("Lower (LBRS)", "Alt (LBRS)"),
    "UPPER_BLACKROCK_SPIRE": ("Upper (UBRS)", "Üst (UBRS)"),
    "WARPWOOD_QUARTER": ("East", "Doğu"),
    "CAPITAL_GARDENS": ("West", "Batı"),
    "GORDOK_COMMONS": ("North", "Kuzey"),
    "MAIN_GATE": ("Main Gate", "Ana Kapı"),
    "SERVICE_ENTRANCE": ("Service Gate", "Servis Kapısı"),
}

# Groups that hold no loot of the dungeon's creatures
SKIP_HEADERS = {
    "QUESTS", "VENDORS", "FACTIONS", "ACHIEVEMENTS", "SPECIAL", "REWARDS", "PROFESSIONS", "WORLD_BOSSES",
    "CELESTIAL_DUNGEON_DIFFICULTY", "TIER_ZERO_POINT_FIVE_SETS", "HOLIDAYS", "FLIGHT_PATHS", "EXPLORATION",
}
TRASH_HEADERS = {"ZONE_DROPS", "COMMON_BOSS_DROPS"}
# Friendly people of a raid whose quest rewards and wares AllTheThings files beside the bosses: not fought, no loot
NOT_FOUGHT = {
    14347,  # Highlord Demitrian (Molten Core)
    15471,  # Lieutenant General Andorov (Ruins of Ahn'Qiraj)
    16365,  # Master Craftsman Omarion (Naxxramas)
}
# Ordinary creatures AllTheThings lists beside the bosses: what they drop goes with the other creatures' drops
NOT_BOSSES = {
    6575,  # Scarlet Trainee (Scarlet Monastery)
    3864,  # Fel Steed (Shadowfang Keep)
    4627,  # Arugal's Voidwalker (Shadowfang Keep)
}
# Machines that turn one punch card into the next one (Gnomeregan's Matrix Punchographs): no chests
NOT_CHESTS = {142345, 142475, 142476, 142696}
SKIP_CALLS = {
    "q", "qa", "qh", "ach", "achWithRep", "objective", "iensemble", "title", "spell", "recipe", "qs", "heir", "faction",
    "pet", "mount", "toy", "fp", "explo", "exploration", "flightpath", "mapped", "currency", "follower",
}

INV_SLOTS = {
    1: "Head", 2: "Neck", 3: "Shoulder", 4: "Shirt", 5: "Chest", 6: "Waist", 7: "Legs", 8: "Feet", 9: "Wrist",
    10: "Hands", 11: "Finger", 12: "Trinket", 13: "One-Hand", 14: "Shield", 15: "Ranged", 16: "Back", 17: "Two-Hand",
    18: "Bag", 19: "Tabard", 20: "Chest", 21: "Main Hand", 22: "Off Hand", 23: "Held In Off-hand", 24: "Ammo",
    25: "Thrown", 26: "Ranged", 28: "Relic",
}


# ------------------------------------------------------------------------------------------------ downloads

def http_get(url: str) -> bytes:
    req = urllib.request.Request(url, headers={"User-Agent": "DungeonBookForever-build-tool/1.0"})
    with urllib.request.urlopen(req, timeout=60) as resp:
        return resp.read()


def cached(path: str, url: str) -> bytes:
    if REFRESH or not os.path.exists(path):
        os.makedirs(os.path.dirname(path), exist_ok=True)
        data = http_get(url)
        with open(path, "wb") as f:
            f.write(data)
    with open(path, "rb") as f:
        return f.read()


def gh_api(path: str):
    return json.loads(http_get("https://api.github.com/repos/" + path).decode("utf-8"))


def att_folder(client: str) -> str:
    return os.path.join(CACHE, "att", "forever" if client == "forever" else "classic")


def download_att():
    """Both clients' files at ATT_COMMIT. commit.txt is written last, so a broken download starts again the next time"""
    commit_path = os.path.join(CACHE, "att", "commit.txt")
    if os.path.exists(commit_path):
        os.remove(commit_path)
    for client, path in ATT_DIRS.items():
        folder = att_folder(client)
        os.makedirs(folder, exist_ok=True)
        listing = [f for f in gh_api(f"{ATT_REPO}/contents/{urllib.parse.quote(path)}?ref={ATT_COMMIT}")
                   if f["type"] == "file" and f["name"].endswith(".lua")]
        for f in listing:
            data = http_get(f["download_url"])
            with open(os.path.join(folder, f["name"]), "wb") as out:
                out.write(data)
        # A dungeon's file that is gone there; files other tools keep here (undermine trader.lua) stay
        for name in set(os.listdir(folder)) - {f["name"] for f in listing}:
            if file_key(name) in META:
                os.remove(os.path.join(folder, name))
    with open(commit_path, "w", encoding="utf-8") as f:
        f.write(ATT_COMMIT[:10])


def load_att(client: str) -> dict[str, str]:
    global ATT_READY
    if not ATT_READY and (REFRESH or att_commit() != ATT_COMMIT[:10]):
        download_att()
    ATT_READY = True
    folder = att_folder(client)
    files = {}
    for name in sorted(os.listdir(folder)):
        with open(os.path.join(folder, name), encoding="utf-8") as f:
            files[name] = f.read()
    return files


def load_items() -> dict[int, dict]:
    raw = cached(os.path.join(CACHE, "db2", BUILD_ERA + "_ItemSparse.csv"),
                 f"https://wago.tools/db2/ItemSparse/csv?build={BUILD_ERA}").decode("utf-8", "ignore")
    items = {}
    for r in csv.DictReader(io.StringIO(raw)):
        items[int(r["ID"])] = {
            "name": r.get("Display_lang") or "",
            "q": int(r.get("OverallQualityID") or 1),
            "ilvl": int(r.get("ItemLevel") or 0),
            "slot": INV_SLOTS.get(int(r.get("InventoryType") or 0), ""),
        }
    return items


def norm_boss_name(s: str) -> str:
    return re.sub(r"[^a-z0-9]", "", (s or "").lower())


def load_forever_levels() -> tuple[dict[int, int], dict[int, int]]:
    """Creature levels & display IDs players observed on WoW Forever's newest builds (Efficient Games CC BY 4.0)"""
    index = json.loads(cached(os.path.join(CACHE, "eglink", "index.json"),
                              f"https://raw.githubusercontent.com/{EG_REPO}/main/data/index.json"))
    wowf_index = index["products"].get("wowf", {})
    builds = [b for b, ds in wowf_index.items() if "creatures" in ds]
    builds.sort(key=lambda b: tuple(int(x) for x in b.split(".")))
    counts: dict[int, dict[int, int]] = {}
    displays: dict[int, int] = {}
    for b in builds[-EG_BUILDS:]:
        data = json.loads(cached(os.path.join(CACHE, "eglink", b + "_creatures.json"),
                                 f"https://raw.githubusercontent.com/{EG_REPO}/main/data/wowf/{b}/creatures.json"))
        for npc, rec in (data.get("creatures") or {}).items():
            levels = rec.get("levels") or (rec.get("combatLog") or {}).get("levels") or {}
            for lv, n in levels.items():
                if str(lv).isdigit() and int(lv) > 0:
                    c = counts.setdefault(int(npc), {})
                    c[int(lv)] = c.get(int(lv), 0) + (n if isinstance(n, int) else 1)
    det_builds = [b for b, ds in wowf_index.items() if "creature_details.enUS" in ds]
    det_builds.sort(key=lambda b: tuple(int(x) for x in b.split(".")))
    for b in det_builds[-EG_BUILDS:]:
        data = json.loads(cached(os.path.join(CACHE, "eglink", b + "_creature_details.json"),
                                 f"https://raw.githubusercontent.com/{EG_REPO}/main/data/wowf/{b}/creature_details.enUS.json"))
        for npc, rec in (data.get("creatures") or {}).items():
            disps = rec.get("displays") or []
            if disps and isinstance(disps[0], dict):
                did = int(disps[0].get("displayId") or 0)
                if did > 0:
                    displays[int(npc)] = did
    return {npc: max(c, key=lambda lv: (c[lv], lv)) for npc, c in counts.items()}, displays


def load_eg_drop_rates():
    """Observed boss/chest item drop rates aggregated across Efficient Games (CC BY 4.0) loot.json builds."""
    index = json.loads(cached(os.path.join(CACHE, "eglink", "index.json"),
                              f"https://raw.githubusercontent.com/{EG_REPO}/main/data/index.json"))
    enc_k: dict[int, int] = {}
    enc_d: dict[int, dict[int, int]] = {}
    name_k: dict[str, int] = {}
    name_d: dict[str, dict[int, int]] = {}
    npc_w: dict[int, int] = {}
    npc_d: dict[int, dict[int, int]] = {}
    obj_w: dict[int, int] = {}
    obj_d: dict[int, dict[int, int]] = {}

    for prod in ("wowf", "wow_classic_beta"):
        pdict = index.get("products", {}).get(prod, {})
        builds = [b for b, ds in pdict.items() if "loot" in ds]
        builds.sort(key=lambda b: tuple(int(x) for x in b.split(".")))
        for b in builds:
            data = json.loads(cached(
                os.path.join(CACHE, "eglink_loot", f"{prod}_{b}_loot.json"),
                f"https://raw.githubusercontent.com/{EG_REPO}/main/data/{prod}/{b}/loot.json",
            ))
            for k, rec in (data.get("rolls") or {}).items():
                m = re.match(r"^encounter:(\d+)\|threshold:(\d+)$", k)
                if not m or int(m.group(2)) > 2:
                    continue
                eid = int(m.group(1))
                ks = int(rec.get("kills") or 0)
                if ks <= 0:
                    continue
                enc_k[eid] = enc_k.get(eid, 0) + ks
                ed = enc_d.setdefault(eid, {})
                nm = norm_boss_name((rec.get("names") or {}).get("enUS") or "")
                if nm:
                    name_k[nm] = name_k.get(nm, 0) + ks
                    nd = name_d.setdefault(nm, {})
                else:
                    nd = None
                for iid_s, irec in (rec.get("items") or {}).items():
                    if str(iid_s).isdigit():
                        d = int(irec.get("drops") or 0)
                        if d > 0:
                            iid = int(iid_s)
                            ed[iid] = ed.get(iid, 0) + d
                            if nd is not None:
                                nd[iid] = nd.get(iid, 0) + d
            for k, rec in (data.get("sources") or {}).items():
                if "|spell:" in k:
                    continue  # skip skinning / pickpocket / gathering spells
                ws = int(rec.get("windows") or 0)
                if ws <= 0:
                    continue
                mn = re.match(r"^npc:(\d+)(?:\||$)", k)
                if mn:
                    nid = int(mn.group(1))
                    npc_w[nid] = npc_w.get(nid, 0) + ws
                    sd = npc_d.setdefault(nid, {})
                    for iid_s, irec in (rec.get("items") or {}).items():
                        if str(iid_s).isdigit():
                            d = int(irec.get("drops") or 0)
                            if d > 0:
                                sd[int(iid_s)] = sd.get(int(iid_s), 0) + d
                    continue
                mo = re.match(r"^object:(\d+)(?:\||$)", k)
                if mo:
                    oid = int(mo.group(1))
                    obj_w[oid] = obj_w.get(oid, 0) + ws
                    od = obj_d.setdefault(oid, {})
                    for iid_s, irec in (rec.get("items") or {}).items():
                        if str(iid_s).isdigit():
                            d = int(irec.get("drops") or 0)
                            if d > 0:
                                od[int(iid_s)] = od.get(int(iid_s), 0) + d

    return {
        "enc_k": enc_k, "enc_d": enc_d,
        "name_k": name_k, "name_d": name_d,
        "npc_w": npc_w, "npc_d": npc_d,
        "obj_w": obj_w, "obj_d": obj_d,
    }


def lookup_drop_rate(rates, eid, boss_name, npc_id, obj_id, item_id, min_obs=3):
    """'drops/observations' (e.g. '3/6') when >= min_obs observations exist, else None.

    The samples are small (all under 30), so the counts are shipped as they are and never as a percentage."""
    if not rates:
        return None
    cands = []
    if eid and rates["enc_k"].get(eid, 0) >= min_obs:
        d = rates["enc_d"].get(eid, {}).get(item_id, 0)
        if d > 0:
            cands.append((rates["enc_k"][eid], d))
    elif boss_name:
        nm = norm_boss_name(boss_name)
        if nm and rates["name_k"].get(nm, 0) >= min_obs:
            d = rates["name_d"].get(nm, {}).get(item_id, 0)
            if d > 0:
                cands.append((rates["name_k"][nm], d))
    if npc_id and rates["npc_w"].get(npc_id, 0) >= min_obs:
        d = rates["npc_d"].get(npc_id, {}).get(item_id, 0)
        if d > 0:
            cands.append((rates["npc_w"][npc_id], d))
    if obj_id and rates["obj_w"].get(obj_id, 0) >= min_obs:
        d = rates["obj_d"].get(obj_id, {}).get(item_id, 0)
        if d > 0:
            cands.append((rates["obj_w"][obj_id], d))
    if not cands:
        return None
    cands.sort(reverse=True)  # pick source with the largest observation sample
    n_obs, drops = cands[0]
    return f"{min(drops, n_obs)}/{n_obs}"


def load_valid_display_ids(build: str) -> set[int]:
    raw = cached(os.path.join(CACHE, "db2", build + "_CreatureDisplayInfo.csv"),
                 f"https://wago.tools/db2/CreatureDisplayInfo/csv?build={build}").decode("utf-8", "ignore")
    return {int(r["ID"]) for r in csv.DictReader(io.StringIO(raw)) if (r.get("ID") or "").isdigit()}


def load_jec_displays() -> dict[str, int]:
    """Classic boss display IDs from Blizzard's JournalEncounterCreature table (validated per client later)"""
    raw = cached(os.path.join(CACHE, "db2", BUILD_RETAIL_JEC + "_JournalEncounterCreature.csv"),
                 f"https://wago.tools/db2/JournalEncounterCreature/csv?build={BUILD_RETAIL_JEC}").decode("utf-8", "ignore")
    by_name: dict[str, int] = {}
    for r in csv.DictReader(io.StringIO(raw)):
        nm = norm_boss_name(r.get("Name_lang") or "")
        did = int(r.get("CreatureDisplayInfoID") or 0)
        if nm and did > 0 and (nm not in by_name or did < by_name[nm]):
            by_name[nm] = did
    return by_name


def load_dungeon_encounters(build: str) -> dict[tuple[int, str], int]:
    """(instanceMapID, normalizedBossName) -> DungeonEncounterID from the client's own DungeonEncounter.db2.
    Prefer standard Classic/Forever DifficultyID (0 or 1) over Season of Discovery raid difficulties (198/201/215)."""
    raw = cached(os.path.join(CACHE, "db2", build + "_DungeonEncounter.csv"),
                 f"https://wago.tools/db2/DungeonEncounter/csv?build={build}").decode("utf-8", "ignore")
    out: dict[tuple[int, str], tuple[int, int]] = {}
    for r in csv.DictReader(io.StringIO(raw)):
        mid = int(r.get("MapID") or 0)
        eid = int(r.get("ID") or 0)
        diff = int(r.get("DifficultyID") or 0)
        nm = norm_boss_name(r.get("Name_lang") or "")
        if mid > 0 and eid > 0 and nm:
            prio = 0 if diff in (0, 1) else 1
            prev = out.get((mid, nm))
            if prev is None or prio < prev[0]:
                out[(mid, nm)] = (prio, eid)
    return {k: v[1] for k, v in out.items()}


# ------------------------------------------------------------------------------------------------ AllTheThings' files

def parse_version(text: str) -> tuple:
    text = text.strip()
    if text in EXPANSIONS:
        return EXPANSIONS[text]
    parts = [int(p) for p in re.findall(r"\d+", text)]
    return tuple(parts) if parts else (99,)


def vless(a: tuple, b: tuple) -> bool:
    n = max(len(a), len(b))
    return tuple(a) + (0,) * (n - len(a)) < tuple(b) + (0,) * (n - len(b))


def condition(cond: str, version: tuple) -> bool:
    cond = cond.strip()
    if cond.startswith("NOT "):
        return not condition(cond[4:], version)
    m = re.match(r"^(AFTER|BEFORE)\s+(.+)$", cond)
    if m:
        v = parse_version(m.group(2))
        return (not vless(version, v)) if m.group(1) == "AFTER" else vless(version, v)
    if cond in FLAGS:
        return FLAGS[cond]
    print("  unknown condition, taken as false:", cond)
    return False


def preprocess(text: str, version: tuple) -> str:
    """Keeps the lines AllTheThings' "-- #if" blocks give this client; the others become empty lines"""
    out, stack = [], []  # each frame: [parent_active, taken, active]
    active = True
    for line in text.split("\n"):
        m = re.match(r"^\s*--\s*#(if|elseif|else|endif)\b(.*)$", line, re.I)
        if m:
            kind, cond = m.group(1).lower(), m.group(2)
            if kind == "if":
                c = condition(cond, version)
                stack.append([active, c, active and c])
            elif kind == "elseif" and stack:
                f = stack[-1]
                c = (not f[1]) and condition(cond, version)
                f[2] = f[0] and c
                f[1] = f[1] or c
            elif kind == "else" and stack:
                f = stack[-1]
                f[2] = f[0] and not f[1]
                f[1] = True
            elif kind == "endif" and stack:
                stack.pop()
            active = stack[-1][2] if stack else True
            out.append("")
            continue
        out.append(line if active else "")
    return "\n".join(out)


TOKEN = re.compile(r"""
    (?P<ws>[ \t\r]+) | (?P<nl>\n)
  | (?P<lcomment>--\[(?P<leq>=*)\[.*?\](?P=leq)\])
  | (?P<comment>--[^\n]*)
  | (?P<lstring>\[(?P<seq>=*)\[.*?\](?P=seq)\])
  | (?P<string>"(?:\\.|[^"\\\n])*"|'(?:\\.|[^'\\\n])*')
  | (?P<number>0[xX][0-9a-fA-F]+|\d+\.?\d*(?:[eE][-+]?\d+)?)
  | (?P<name>[A-Za-z_][A-Za-z0-9_]*(?:\.[A-Za-z_][A-Za-z0-9_]*)*)
  | (?P<op>\.\.\.|\.\.|==|~=|<=|>=|[{}()\[\],;=+\-*/%^#<>:.])
""", re.S | re.X)


def tokenize(text: str):
    tokens, comments, line, pos = [], {}, 1, 0
    while pos < len(text):
        m = TOKEN.match(text, pos)
        if not m:
            raise ValueError(f"cannot read line {line}: {text[pos:pos + 40]!r}")
        kind = m.lastgroup if m.lastgroup not in ("leq", "seq") else ("lcomment" if m.group("lcomment") else "lstring")
        val = m.group(0)
        if kind == "nl":
            line += 1
        elif kind == "comment":
            comments.setdefault(line, val[2:].strip())
        elif kind in ("lcomment",):
            line += val.count("\n")
        elif kind in ("lstring", "string"):
            tokens.append(("str", val, line))
            line += val.count("\n")
        elif kind != "ws":
            tokens.append((kind, val, line))
        pos = m.end()
    return tokens, comments


class Call:
    def __init__(self, name, args, line):
        self.name, self.args, self.line = name, args, line


class Table:
    def __init__(self, items, fields):
        self.items, self.fields = items, fields


class Parser:
    BINARY = {"..", "+", "-", "*", "/", "%", "^", "==", "~=", "<=", ">=", "<", ">", "and", "or"}

    def __init__(self, tokens):
        self.t, self.i = tokens, 0

    def peek(self, k=0):
        j = self.i + k
        return self.t[j] if j < len(self.t) else ("eof", "", 0)

    def take(self):
        tok = self.peek()
        self.i += 1
        return tok

    def expect(self, val):
        tok = self.take()
        if tok[1] != val:
            raise ValueError(f"expected {val!r} at line {tok[2]}, found {tok[1]!r}")

    def expr(self):
        first = self.primary()
        while self.peek()[1] in self.BINARY:
            self.take()
            self.primary()
        return first

    def primary(self):
        kind, val, line = self.peek()
        if val in ("-", "not", "#"):
            self.take()
            return self.primary()
        if val == "{":
            return self.table()
        if val == "(":
            self.take()
            e = self.expr()
            self.expect(")")
            return self.postfix(e)
        if val == "function":
            self.skip_function()
            return None
        self.take()
        if kind == "number":
            return float(val) if "." in val else int(val, 0)
        if kind == "str":
            return val
        if kind == "name":
            return self.postfix(("id", val, line))
        raise ValueError(f"unexpected {val!r} at line {line}")

    def postfix(self, e):
        while True:
            val = self.peek()[1]
            if val == "(":
                self.take()
                args = []
                while self.peek()[1] != ")":
                    args.append(self.expr())
                    if self.peek()[1] == ",":
                        self.take()
                self.expect(")")
                name = e[1] if isinstance(e, tuple) and e[0] == "id" else "?"
                e = Call(name, args, e[2] if isinstance(e, tuple) else 0)
            elif val == "[":
                self.take()
                self.expr()
                self.expect("]")
            elif val == ":":
                self.take()
                self.take()
            else:
                return e

    def table(self):
        self.expect("{")
        items, fields = [], {}
        while self.peek()[1] != "}":
            k0, k1 = self.peek(), self.peek(1)
            if k0[0] == "name" and k1[1] == "=":
                self.take()
                self.take()
                fields[k0[1]] = self.expr()
            elif k0[1] == "[":
                self.take()
                key = self.expr()
                self.expect("]")
                self.expect("=")
                fields[str(key)] = self.expr()
            else:
                items.append(self.expr())
            if self.peek()[1] in (",", ";"):
                self.take()
        self.expect("}")
        return Table(items, fields)

    def skip_function(self):
        depth = 0
        while True:
            kind, val, _ = self.take()
            if kind == "eof":
                return
            if val in ("function", "if", "do"):
                depth += 1
            elif val == "end":
                depth -= 1
                if depth == 0:
                    return


def find_root(tokens):
    for idx, (kind, val, _) in enumerate(tokens):
        if kind == "name" and val in ("inst", "instanceroot") and idx + 1 < len(tokens) and tokens[idx + 1][1] == "(":
            p = Parser(tokens)
            p.i = idx
            return p.expr()
    return None


def file_locals(tokens) -> dict:
    """The calls and tables a file keeps in locals and uses further down: 'local HOOD = i(16908)', or a whole dungeon in
    'local GROUPS = {}' that 'table.insert(GROUPS, ...)' and 'for i,o in ipairs(DATA) do table.insert(GROUPS, o); end' fill"""
    found = {}

    def parse(idx):
        p = Parser(tokens)
        p.i = idx
        try:
            return p.expr()
        except ValueError:
            return None

    for idx, (kind, val, _) in enumerate(tokens):
        if kind != "name":
            continue
        nxt = [t[1] for t in tokens[idx + 1:idx + 16]]
        if val == "local" and len(nxt) > 2 and nxt[1] == "=":
            value = parse(idx + 3)
            if isinstance(value, (Call, Table)):
                found[nxt[0]] = value
        elif val == "for" and len(nxt) > 14 and nxt[1] == "," and nxt[3:6] == ["in", "ipairs", "("] \
                and nxt[7:11] == [")", "do", "table.insert", "("] and nxt[12:15] == [",", nxt[2], ")"]:
            source, target = found.get(nxt[6]), found.get(nxt[11])
            if isinstance(source, Table) and isinstance(target, Table):
                target.items.extend(source.items)
        elif val == "table.insert" and len(nxt) > 3 and nxt[0] == "(" and nxt[2] == ",":
            value, target = parse(idx + 4), found.get(nxt[1])
            if isinstance(value, (Call, Table)) and isinstance(target, Table):
                target.items.append(value)
    return found


# ------------------------------------------------------------------------------------------------ loot

def available(tbl, version: tuple) -> bool:
    """AllTheThings' timeline: the last change at or before this client's version decides; before any, the item
    exists unless its first change adds it"""
    if not isinstance(tbl, Table):
        return True
    u = tbl.fields.get("u")
    if isinstance(u, tuple) and "NEVER_IMPLEMENTED" in u[1]:
        return False
    tl = tbl.fields.get("timeline")
    if not isinstance(tl, Table):
        return True
    events = []
    for it in tl.items:
        name = it[1] if isinstance(it, tuple) else str(it)
        m = re.search(r"(ADDED|REMOVED|DELETED|CREATED)_(\d+)_(\d+)_(\d+)", name)
        if m:
            events.append(((int(m.group(2)), int(m.group(3)), int(m.group(4))), m.group(1) in ("ADDED", "CREATED")))
    if not events:
        return True
    events.sort(key=lambda e: e[0])
    state = not events[0][1]
    for v, added in events:
        if not vless(version, v):
            state = added
    return state


def clean_name(comment: str) -> str:
    name = (comment or "").split(" / ")[0]
    name = re.sub(r"\s*<[^>]*>", "", name)
    name = re.sub(r"\s*\([A-Z0-9 !]+\)", "", name)
    name = re.sub(r"\s*\[[^\]]*\]", "", name)
    name = re.sub(r"\s+Shared Drops$", "", name.strip())
    if len(name) > 1 and name[0] == '"' and name[-1] == '"':
        name = name[1:-1]
    return name


def table_args(call):
    """A call's tables, also one inside a wrapper that hands its fields down: n(10184, bubbleDownFiltered(FIELDS, FILTER, {...})),
    n(ZONE_DROPS, sharedData(FIELDS, {...}))"""
    out = []
    for a in call.args:
        if isinstance(a, Call) and a.name.startswith(("bubbleDown", "sharedData")):
            out += [t for t in a.args if isinstance(t, Table)][-1:]
        elif isinstance(a, Table):
            out.append(a)
    return out


class Extractor:
    def __init__(self, version, comments, locals_=None):
        self.version, self.comments, self.locals = version, comments, dict(locals_ or {})
        self.entries = []   # {wing, kind, name, npc, items[]}
        self.trash = {}     # wing -> [itemIDs]

    def name_at(self, line):
        return clean_name(self.comments.get(line, ""))

    def new_entry(self, ctx, kind, name, npc, obj=None):
        e = {"wing": ctx["wing"], "kind": kind, "name": name, "npc": npc, "obj": obj, "items": []}
        self.entries.append(e)
        return e["items"]

    def walk_children(self, tbl, ctx):
        if not isinstance(tbl, Table):
            return
        groups = tbl.fields.get("groups")
        if isinstance(groups, tuple):
            groups = self.locals.get(groups[1])
        for child in (groups.items if isinstance(groups, Table) else []) + tbl.items:
            self.walk(child, ctx)

    def walk(self, node, ctx):
        if isinstance(node, tuple) and node[1] in self.locals:
            value = self.locals.pop(node[1])  # (not found again inside itself)
            self.walk(value, ctx)
            self.locals[node[1]] = value
            return
        if isinstance(node, Table):
            if available(node, self.version):
                self.walk_children(node, ctx)
            return
        if not isinstance(node, Call):
            return
        name, args = node.name, node.args
        tables = table_args(node)
        if tables and not available(tables[0], self.version):
            return
        first = args[0] if args else None
        ident = first[1] if isinstance(first, tuple) and first[0] == "id" else None

        if name == "i":
            if ctx["collect"] is not None and isinstance(first, int):
                ctx["collect"].append(first)
            return
        if name in SKIP_CALLS:
            return
        if name == "applyclassicphase":
            if ident and ident.startswith("PHASE_"):
                for a in args[1:]:
                    self.walk(a, ctx)
            return
        if name == "d":
            d = str(ident or first)
            if any(w in d for w in ("HEROIC", "CHALLENGE", "MYTHIC", "TIMEWALKING", "LFR")):
                return
        # A wing of the dungeon
        marker = next((a[1] for a in args if isinstance(a, tuple) and a[0] == "id" and a[1] in WING_MARKERS), None)
        if marker:
            sub = dict(ctx, wing=marker, collect=None, kind=None)
            for t in tables:
                self.walk_children(t, sub)
            return
        if name in ("n", "n_conditional") and ident:
            if ident in SKIP_HEADERS:
                return
            if ident in TRASH_HEADERS:
                sub = dict(ctx, collect=self.trash.setdefault(ctx["wing"], []), kind="trash")
            elif ident == "RARES":
                sub = dict(ctx, kind="rare", collect=None)
            elif ident == "TREASURES":
                sub = dict(ctx, kind="chest", collect=None)
            else:
                # A group of bosses, or the loot they share: items right under it make an entry of their own
                own = None
                for t in tables:
                    groups = t.fields.get("groups")
                    for child in (groups.items if isinstance(groups, Table) else []) + t.items:
                        if isinstance(child, Call) and child.name == "i" and ctx["collect"] is None:
                            if own is None:
                                own = self.new_entry(ctx, "boss",
                                                     self.name_at(node.line) or clean_name(ident.replace("_", " ").title()), None)
                            self.walk(child, dict(ctx, collect=own))
                        else:
                            self.walk(child, ctx)
                return
            for t in tables:
                self.walk_children(t, sub)
            return
        if name in ("n", "n_conditional", "e", "o") and isinstance(first, int):
            if ctx["collect"] is not None:
                # Inside a boss or the trash: its items count there
                for t in tables:
                    self.walk_children(t, ctx)
                return
            kind = ctx["kind"] if ctx["kind"] in ("rare", "chest") else ("chest" if name == "o" else "boss")
            npc = first if name in ("n", "n_conditional") else None
            obj = first if name == "o" else None
            if obj in NOT_CHESTS:
                return
            if npc in NOT_BOSSES:
                for t in tables:
                    self.walk_children(t, dict(ctx, collect=self.trash.setdefault(ctx["wing"], []), kind="trash"))
                return
            if name == "e" and tables:
                cid = tables[0].fields.get("creatureID") or tables[0].fields.get("cr")
                if not isinstance(cid, int):
                    crs = tables[0].fields.get("crs")
                    if isinstance(crs, Table):
                        cid = next((x for x in crs.items if isinstance(x, int)), None)
                npc = cid if isinstance(cid, int) else None
            items = self.new_entry(ctx, kind, self.name_at(node.line), npc, obj)
            for t in tables:
                self.walk_children(t, dict(ctx, collect=items))
            return
        for a in args:
            self.walk(a, ctx)


def file_key(filename: str) -> str:
    base = re.sub(r"\.lua$", "", filename.lower())
    base = re.sub(r"^[\d.]+\s*-?\s*", "", base)
    base = re.sub(r"^the\s+", "", base)
    return re.sub(r"[^a-z0-9]", "", base)


def lua_str(s: str) -> str:
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"') + '"'


def pack(ids, items, names, version_items_only, rate_fn=None):
    """'itemID|quality|itemLevel|slot|name[|fo[|seen]]' (fo='1' when Forever-only; seen e.g. '3/6': dropped in 3 of 6)"""
    out, seen = [], set()
    rate_hits = 0
    for iid in ids:
        if iid in seen:
            continue
        seen.add(iid)
        meta = items.get(iid)
        if meta is None and version_items_only:
            continue  # not in this client's item table
        nm = (meta and meta["name"]) or names.get(iid) or ""
        q, ilvl, slot = (meta["q"], meta["ilvl"], meta["slot"]) if meta else (0, 0, "")
        fo = "" if meta else "1"
        dr = rate_fn(iid) if rate_fn else None
        if dr:
            rate_hits += 1
            tail = f"|{fo}|{dr}"
        elif fo:
            tail = "|1"
        else:
            tail = ""
        out.append(f"{iid}|{q}|{ilvl}|{slot}|{nm.replace('|', '').replace(';', ',')}{tail}")
    return ";".join(out), rate_hits


def item_names(comments, tokens):
    """The name AllTheThings writes after each item, for items the Classic Era table lacks"""
    names = {}
    for idx, (kind, val, line) in enumerate(tokens):
        if kind == "name" and val == "i" and idx + 2 < len(tokens) and tokens[idx + 1][1] == "(" \
                and tokens[idx + 2][0] == "number":
            iid = int(tokens[idx + 2][1], 0)
            if iid not in names and line in comments:
                names[iid] = clean_name(comments[line])
    return names


def build_client(client, items, levels):
    version = CLIENT_VERSION[client]
    result, unknown = {}, []
    files = [(f, t, False) for f, t in load_att(client).items()]
    if client == "forever":
        # AllTheThings keeps WoW Forever's raids of the old world in its Classic files: those fill what is missing
        files += [(f, t, True) for f, t in load_att("era").items()]
    for filename, text, fallback in files:
        key = file_key(filename)
        if key not in META:
            if not fallback:
                unknown.append(filename)
            continue
        if client == "era" and META[key][4]:
            continue
        if fallback and key in result:
            continue
        tokens, comments = tokenize(preprocess(text, version))
        try:
            root = find_root(tokens)
        except ValueError as err:
            raise SystemExit(f"{client}: cannot read {filename}: {err}")
        if root is None:
            unknown.append(filename)
            continue
        ex = Extractor(version, comments, file_locals(tokens))
        ctx = {"wing": None, "collect": None, "kind": None}
        for t in table_args(root):
            ex.walk_children(t, ctx)
        names = item_names(comments, tokens)
        # Some dungeons have a second, nearly empty file under another name: the fuller one is kept
        if key not in result or len(ex.entries) > len(result[key][0].entries):
            result[key] = (ex, names)
    if unknown:
        print(f"  {client}: files left out:", ", ".join(unknown))
    return result


def emit_entries(lines, ex, names, items, levels, displays, jec_displays, valid_cdi, encounters, rates, inst_id, client, wing, indent):
    order = {"boss": 0, "rare": 1, "chest": 2}
    entries = [e for e in ex.entries if e["wing"] == wing]
    entries.sort(key=lambda e: order.get(e["kind"], 3))  # stable: the bosses in AllTheThings' order
    count = 0
    rate_hits = 0
    for e in entries:
        eid = encounters.get((inst_id, norm_boss_name(e["name"]))) if (inst_id and e["kind"] != "chest") else None
        s, rh = pack(
            e["items"], items, names, client == "era",
            lambda iid, _eid=eid, _bn=e["name"], _npc=e["npc"], _obj=e.get("obj"):
                lookup_drop_rate(rates, _eid, _bn, _npc, _obj, iid)
        )
        if not s or not e["name"] or e["npc"] in NOT_FOUGHT:
            continue
        rate_hits += rh
        parts = [f"n={lua_str(e['name'])}"]
        if e["npc"] and e["kind"] != "chest":
            parts.append(f"id={e['npc']}")
        if e["kind"] != "chest":
            did = displays.get(e["npc"]) if e["npc"] else None
            if not (did and did in valid_cdi):
                did2 = jec_displays.get(norm_boss_name(e["name"]))
                did = did2 if (did2 and did2 in valid_cdi) else None
            if did:
                parts.append(f"d={did}")
            if eid:
                parts.append(f"e={eid}")
        lv = levels.get(e["npc"]) if client == "forever" and e["npc"] else None
        if lv:
            parts.append(f"lv={lv}")
        if e["kind"] != "boss":
            parts.append(f'k="{e["kind"]}"')
        parts.append(f"s={lua_str(s)}")
        lines.append(f"{indent}{{{','.join(parts)}}},")
        count += 1
    return count, rate_hits


def trash_string(ex, wing, items, names, client):
    ids = ex.trash.get(wing, [])
    s, _ = pack(ids, items, names, client == "era")
    if not s:
        return ""
    tuples = [p.split("|") for p in s.split(";")]
    tuples.sort(key=lambda t: (-int(t[1]), -int(t[2]), t[4]))  # as the Book sorts them, so the file reads the same
    return ";".join("|".join(t) for t in tuples)


def emit_client(lines, client, data, items, levels, displays, jec_displays, valid_cdi, encounters, rates):
    lines.append(f"ns.DUNGEON_LOOT_SOURCES.{client} = function() return {{")
    stats = [0, 0, 0]
    for key in META:
        if key not in data:
            continue
        ex, names = data[key]
        name, lo, hi, raid, fo, mid, nx, ny, inst_id = META[key]
        head = f'\t{key} = {{ name={lua_str(name)}, minLvl={lo}, maxLvl={hi},' + (" isRaid=true," if raid else "") \
            + f" mapID={mid}, nx={nx}, ny={ny}, instID={inst_id},"
        lines.append(head)
        present = {e["wing"] for e in ex.entries if e["wing"]} | {k for k, v in ex.trash.items() if k and v}
        lines.append("\t\tbosses = {")
        bc, rh = emit_entries(lines, ex, names, items, levels, displays, jec_displays, valid_cdi, encounters, rates, inst_id, client, None, "\t\t\t")
        stats[0] += bc
        stats[2] += rh
        lines.append("\t\t},")
        t = trash_string(ex, None, items, names, client)
        if t:
            lines.append(f"\t\tt={lua_str(t)},")
        if present:
            lines.append("\t\twings = {")
            for marker, (en, tr) in WING_MARKERS.items():
                if marker not in present:
                    continue
                lines.append(f"\t\t\t{{ n={lua_str(en)}, tr={lua_str(tr)}, bosses = {{")
                wbc, wrh = emit_entries(lines, ex, names, items, levels, displays, jec_displays, valid_cdi, encounters, rates, inst_id, client, marker, "\t\t\t\t")
                stats[0] += wbc
                stats[2] += wrh
                wt = trash_string(ex, marker, items, names, client)
                lines.append("\t\t\t}" + (f", t={lua_str(wt)} }}," if wt else " },"))
            lines.append("\t\t},")
        lines.append("\t},")
        stats[1] += 1
    lines.append("} end")
    print(f"  {client}: {stats[1]} dungeons and raids, {stats[0]} bosses, rares and chests, {stats[2]} observed item drop rates")


def att_commit() -> str:
    """The AllTheThings commit the cached files were downloaded at"""
    try:
        with open(os.path.join(CACHE, "att", "commit.txt"), encoding="utf-8") as f:
            return f.read().strip() or "unknown"
    except OSError:
        return "unknown"


def main():
    print("Reading the Classic Era item table...")
    items = load_items()
    print("Reading boss levels and portrait display IDs (Efficient Games)...")
    levels, displays = load_forever_levels()
    print("Reading observed boss item drop rates (Efficient Games)...")
    rates = load_eg_drop_rates()
    print("Reading Blizzard portrait display IDs and dungeon encounters...")
    jec_displays = load_jec_displays()
    cdi = {"forever": load_valid_display_ids(BUILD_FOREVER), "era": load_valid_display_ids(BUILD_ERA)}
    encs = {"forever": load_dungeon_encounters(BUILD_FOREVER), "era": load_dungeon_encounters(BUILD_ERA)}
    lines = [
        "-- Made by tools/build_dungeon_loot.py: do not edit by hand.",
        "-- Loot: AllTheThings (https://github.com/ATTWoWAddon/AllTheThings), MIT licence: see THIRD-PARTY-NOTICES.txt.",
        "-- Boss levels, portrait display IDs and observed drops: data from Efficient Games (https://efficient.games), licensed under CC BY 4.0.",
        "-- Items, CreatureDisplayInfo & DungeonEncounter: the game's own DB2 tables.",
        "-- An item is 'itemID|quality|itemLevel|slot|name[|fo[|seen]]', separated by ';' (seen='3/6': dropped in 3 of 6 recorded lootings). Boss fields: d=displayID, e=encounterID.",
        f"-- AllTheThings commit {ATT_COMMIT[:10]}.",
        "local _, ns = ...",
        "",
        "-- Each client's table is built the first time the Dungeon Book asks for it (Core.getLootTable)",
        "ns.DUNGEON_LOOT_SOURCES = {}",
        "",
    ]
    for client in ("forever", "era"):
        print(f"Reading AllTheThings for {client}...")
        data = build_client(client, items, levels)
        emit_client(lines, client, data, items, levels, displays, jec_displays, cdi[client], encs[client],
                    rates if client == "forever" else None)  # recorded on Forever: they say nothing about Era
        lines.append("")
    with open(OUT_PATH, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(lines))
    print("Wrote", OUT_PATH)


if __name__ == "__main__":
    main()
