"""Builds DungeonBookForever/DungeonQuests.lua: built-in fallback & supplement dungeon quest catalog
for every dungeon and raid, once for WoW Forever and once for Classic Era.

Source, cached in .cache/att/ (git-ignored):
- AllTheThings, https://github.com/ATTWoWAddon/AllTheThings, MIT licence (its notice is in
  DungeonBookForever/THIRD-PARTY-NOTICES.txt).

Reuses the AllTheThings preprocessor, tokenizer, AST parser and timeline evaluator from
tools/build_dungeon_loot.py so both generators stay strictly in sync.

Usage:
    python tools/build_dungeon_quests.py
"""
import os
import re
import sys

TOOLS_DIR = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(TOOLS_DIR)
OUT_PATH = os.path.join(ROOT, "DungeonBookForever", "DungeonQuests.lua")

if TOOLS_DIR not in sys.path:
    sys.path.insert(0, TOOLS_DIR)

import build_dungeon_loot as bdl  # noqa: E402

# Classic Era / WoW Forever outdoor uiMapID lookup for AllTheThings MAP.* and bare zone constants
OUTDOOR_MAPS = {
    # Kalimdor (1414)
    "DUROTAR": 1411,
    "MULGORE": 1412,
    "THE_BARRENS": 1413,
    "KALIMDOR": 1414,
    "TELDRASSIL": 1438,
    "DARKSHORE": 1439,
    "ASHENVALE": 1440,
    "THOUSAND_NEEDLES": 1441,
    "STONETALON_MOUNTAINS": 1442,
    "DESOLACE": 1443,
    "FERALAS": 1444,
    "DUSTWALLOW_MARSH": 1445,
    "TANARIS": 1446,
    "CAVERNS_OF_TIME": 1446,
    "AZSHARA": 1447,
    "FELWOOD": 1448,
    "UNGORO_CRATER": 1449,
    "MOONGLADE": 1450,
    "SILITHUS": 1451,
    "AHNQIRAJ_THE_FALLEN_KINGDOM": 1451,
    "WINTERSPRING": 1452,
    "ORGRIMMAR": 1454,
    "THUNDER_BLUFF": 1456,
    "DARNASSUS": 1457,
    "MOUNT_HYJAL": 2482,
    "SHENDRALAS": 2652,
    # Eastern Kingdoms (1415)
    "EASTERN_KINGDOMS": 1415,
    "ALTERAC_MOUNTAINS": 1416,
    "ARATHI_HIGHLANDS": 1417,
    "BADLANDS": 1418,
    "BLASTED_LANDS": 1419,
    "TIRISFAL_GLADES": 1420,
    "SILVERPINE_FOREST": 1421,
    "WESTERN_PLAGUELANDS": 1422,
    "EASTERN_PLAGUELANDS": 1423,
    "HILLSBRAD_FOOTHILLS": 1424,
    "THE_HINTERLANDS": 1425,
    "DUN_MOROGH": 1426,
    "SEARING_GORGE": 1427,
    "BURNING_STEPPES": 1428,
    "ELWYNN_FOREST": 1429,
    "DEADWIND_PASS": 1430,
    "DUSKWOOD": 1431,
    "LOCH_MODAN": 1432,
    "REDRIDGE_MOUNTAINS": 1433,
    "STRANGLETHORN_VALE": 1434,
    "SWAMP_OF_SORROWS": 1435,
    "WESTFALL": 1436,
    "WETLANDS": 1437,
    "STORMWIND_CITY": 1453,
    "IRONFORGE": 1455,
    "UNDERCITY": 1458,
    "RIVERGLADES": 2548,
}

# Outdoor approach maps (coordinates are in sub-map space, not outdoor zone space: route to entrance)
APPROACH_INSIDE_MAPS = {
    "BLACKROCK_MOUNTAIN",
    "BLACKROCK_MOUNTAIN_LEVEL3",
    "DEADMINES_OUTDOORS",
    "MARAUDON_OUTDOOR_LEVEL1",
    "MARAUDON_OUTDOOR_LEVEL2",
    "ULDAMAN_OUTDOORS",
    "ZULGURUB_OUTDOORS",
}

ALLIANCE_RACE_IDS = {"ALLIANCE_ONLY", "ALLIANCE_PALADINS", "ALLIANCE_SHAMANS", "HUMAN", "DWARF", "NIGHTELF", "GNOME", "DRAENEI"}
HORDE_RACE_IDS = {"HORDE_ONLY", "HORDE_SHAMANS", "HORDE_PALADINS", "ORC", "UNDEAD", "TAUREN", "TROLL", "BLOODELF", "GOBLIN"}
VALID_CLASSES = {"WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID"}


def clean_quest_name(comment: str) -> str:
    s = (comment or "").strip()
    if not s:
        return ""
    s = re.sub(r"\s*\[(?:A|H|Alliance|Horde|QS!?|PQI!?|QI!?|RECIPE!?|Friendly|Honored|Revered|Exalted)\]\s*", " ", s, flags=re.I)
    s = re.sub(r"\s*\((?:QS!?|PQI!?|QI!?|RECIPE!?|A|H|Alliance|Horde)\)\s*", " ", s, flags=re.I)
    s = re.sub(r"\s+", " ", s).strip()
    if len(s) > 1 and s[0] == '"' and s[-1] == '"':
        s = s[1:-1]
    return s


def clean_entity_name(comment: str) -> str:
    s = (comment or "").split(" / ")[0]
    s = re.sub(r"\s*<[^>]*>", "", s)
    s = re.sub(r"\s*\((?:QS!?|PQI!?|QI!?|RECIPE!?|A|H)\)", "", s, flags=re.I)
    s = re.sub(r"\s*\[[^\]]*\]", "", s)
    return re.sub(r"\s+", " ", s).strip()


def clean_objective(comment: str) -> str:
    s = (comment or "").strip()
    if not s:
        return ""
    s = re.sub(r"^\d+/\d+\s+", "", s)
    s = re.sub(r"\s*\((?:QS!?|PQI!?|QI!?)\)", "", s, flags=re.I)
    return re.sub(r"\s+", " ", s).strip()


def norm_map_const(val) -> str | None:
    if isinstance(val, tuple) and val[0] == "id":
        name = val[1]
        if name.startswith("MAP."):
            name = name[4:]
        return name
    return None


def parse_level(val) -> tuple[int, int]:
    """Return (questLevel, requiredLevel) from ATT's lvl field."""
    if isinstance(val, int) and val > 0:
        return val, val
    if isinstance(val, float) and val > 0:
        iv = int(val)
        return iv, iv
    if isinstance(val, bdl.Call) and val.name == "lvlsquish" and val.args:
        return parse_level(val.args[0])
    if isinstance(val, bdl.Table):
        nums = [int(x) for x in val.items if isinstance(x, (int, float)) and x > 0]
        if len(nums) >= 2:
            return max(nums[0], nums[1]), min(nums[0], nums[1])
        if len(nums) == 1:
            return nums[0], nums[0]
    return 0, 0


def parse_faction_and_class_from_races(val) -> tuple[str | None, str | None]:
    if val is None:
        return None, None
    if isinstance(val, bdl.Call):
        # e.g. exclude(UNDEAD) -> playable by multiple races, leave unrestricted
        return None, None
    ids = []
    if isinstance(val, tuple) and val[0] == "id":
        ids = [val[1]]
    elif isinstance(val, bdl.Table):
        for it in val.items:
            if isinstance(it, tuple) and it[0] == "id":
                ids.append(it[1])
    if not ids:
        return None, None
    is_a = any(i in ALLIANCE_RACE_IDS for i in ids)
    is_h = any(i in HORDE_RACE_IDS for i in ids)
    fac = "A" if (is_a and not is_h) else ("H" if (is_h and not is_a) else None)
    cls = None
    if any("PALADIN" in i for i in ids):
        cls = "PALADIN"
    elif any("SHAMAN" in i for i in ids):
        cls = "SHAMAN"
    return fac, cls


def parse_classes(val) -> list[str]:
    out = []
    if isinstance(val, tuple) and val[0] == "id" and val[1] in VALID_CLASSES:
        out.append(val[1])
    elif isinstance(val, bdl.Table):
        for it in val.items:
            if isinstance(it, tuple) and it[0] == "id" and it[1] in VALID_CLASSES and it[1] not in out:
                out.append(it[1])
    return out


def line_comment_for_field(tokens, comments, start_line: int, field_name: str, val_int: int) -> str:
    """Find inline comment on the line where `field_name = val_int` or `val_int,` appears near start_line."""
    best = ""
    for idx, (kind, val, line) in enumerate(tokens):
        if line < start_line or line > start_line + 120:
            continue
        if kind == "number":
            try:
                num = int(val, 0)
            except ValueError:
                continue
            if num == val_int and line in comments:
                # Prefer a line whose preceding token mentions field_name or sits right inside the table
                if idx >= 2 and tokens[idx - 1][1] == "=" and tokens[idx - 2][1] == field_name:
                    return comments[line]
                if not best:
                    best = comments[line]
    return best


def extract_coords(tbl: bdl.Table) -> tuple[int | None, float | None, float | None, bool]:
    """Return (uiMapID, nx, ny, saw_inside_map) from ATT's coord / coords fields."""
    candidates = []
    c = tbl.fields.get("coord")
    if isinstance(c, bdl.Table):
        candidates.append(c)
    cs = tbl.fields.get("coords")
    if isinstance(cs, bdl.Table):
        for it in cs.items:
            if isinstance(it, bdl.Table):
                candidates.append(it)
    saw_inside = False
    for entry in candidates:
        if len(entry.items) >= 3 and isinstance(entry.items[0], (int, float)) and isinstance(entry.items[1], (int, float)):
            x, y = float(entry.items[0]), float(entry.items[1])
            mconst = norm_map_const(entry.items[2])
            if mconst in OUTDOOR_MAPS and 0 < x <= 100 and 0 < y <= 100:
                return OUTDOOR_MAPS[mconst], round(x / 100.0, 4), round(y / 100.0, 4), False
            if mconst is not None or isinstance(entry.items[2], int):
                saw_inside = True
    return None, None, None, saw_inside


class QuestExtractor:
    def __init__(self, version, tokens, comments, dungeon_key):
        self.version = version
        self.tokens = tokens
        self.comments = comments
        self.dungeon_key = dungeon_key
        self.quests = {}      # qid -> quest dict
        self.order = []       # insertion order of qids
        self.pre_names = {}   # qid -> name from sourceQuest/sourceQuests comments

    def walk(self, node, inherited_fac=None, inherited_cls=None):
        if isinstance(node, bdl.Table):
            if not bdl.available(node, self.version):
                return
            fac, rcls = parse_faction_and_class_from_races(node.fields.get("races"))
            cls_list = parse_classes(node.fields.get("classes"))
            if rcls and rcls not in cls_list:
                cls_list.append(rcls)
            efac = fac or inherited_fac
            ecls = cls_list or inherited_cls
            g = node.fields.get("groups")
            for child in (g.items if isinstance(g, bdl.Table) else []) + node.items:
                self.walk(child, efac, ecls)
            return

        if not isinstance(node, bdl.Call):
            return

        name, args = node.name, node.args
        tables = bdl.table_args(node)
        if tables and not bdl.available(tables[0], self.version):
            return

        first = args[0] if args else None
        ident = first[1] if isinstance(first, tuple) and first[0] == "id" else None

        if name == "applyclassicphase":
            if ident and ident.startswith("PHASE_"):
                for a in args[1:]:
                    self.walk(a, inherited_fac, inherited_cls)
            return
        if name == "d":
            d = str(ident or first)
            if any(w in d for w in ("HEROIC", "CHALLENGE", "MYTHIC", "TIMEWALKING", "LFR")):
                return
        if name in ("n", "n_conditional") and ident in ("HOLIDAYS", "WORLD_BOSSES", "CELESTIAL_DUNGEON_DIFFICULTY", "TIER_ZERO_POINT_FIVE_SETS", "ACHIEVEMENTS"):
            return

        if name in ("q", "qa", "qh") and isinstance(first, int) and first > 0:
            tbl = tables[0] if tables else bdl.Table([], {})
            # Skip repeatable / daily / weekly / unobtainable quests (matches Questie mode filter)
            if tbl.fields.get("repeatable") or tbl.fields.get("isDaily") or tbl.fields.get("isWeekly"):
                return
            u_val = tbl.fields.get("u")
            if isinstance(u_val, tuple) and any(tag in u_val[1] for tag in ("REMOVED", "UNOBTAINABLE", "NEVER_IMPLEMENTED")):
                return

            qid = first
            qname = clean_quest_name(self.comments.get(node.line, ""))
            if not qname:
                qname = f"Quest #{qid}"

            fac, rcls = parse_faction_and_class_from_races(tbl.fields.get("races"))
            if name == "qa":
                fac = "A"
            elif name == "qh":
                fac = "H"
            fac = fac or inherited_fac

            cls_list = parse_classes(tbl.fields.get("classes"))
            if rcls and rcls not in cls_list:
                cls_list.append(rcls)
            if not cls_list and inherited_cls:
                cls_list = list(inherited_cls)

            qlv, rlv = parse_level(tbl.fields.get("lvl"))

            # Prerequisite quests
            pre = []
            sq = tbl.fields.get("sourceQuest")
            if isinstance(sq, int) and sq > 0:
                pre.append(sq)
                c = clean_quest_name(line_comment_for_field(self.tokens, self.comments, node.line, "sourceQuest", sq))
                if c:
                    self.pre_names.setdefault(sq, c)
            sqs = tbl.fields.get("sourceQuests")
            if isinstance(sqs, bdl.Table):
                for it in sqs.items:
                    if isinstance(it, int) and it > 0 and it not in pre:
                        pre.append(it)
                        c = clean_quest_name(line_comment_for_field(self.tokens, self.comments, node.line, "sourceQuests", it))
                        if c:
                            self.pre_names.setdefault(it, c)

            # Quest giver NPC & starter item
            gid, gname = None, ""
            qg = tbl.fields.get("qg")
            if isinstance(qg, int) and qg > 0:
                gid = qg
                gname = clean_entity_name(line_comment_for_field(self.tokens, self.comments, node.line, "qg", qg))
            else:
                qgs = tbl.fields.get("qgs")
                if isinstance(qgs, bdl.Table):
                    for it in qgs.items:
                        if isinstance(it, int) and it > 0:
                            gid = it
                            gname = clean_entity_name(line_comment_for_field(self.tokens, self.comments, node.line, "qgs", it))
                            break

            si, sname = None, ""
            qs = tbl.fields.get("qs")
            if isinstance(qs, int) and qs > 0:
                si = qs
                sname = clean_entity_name(line_comment_for_field(self.tokens, self.comments, node.line, "qs", qs))

            mid, nx, ny, saw_inside = extract_coords(tbl)
            # If the quest has no outdoor coordinates (only inside-dungeon map or giver/drop inside), mark as inside
            inside = bool(saw_inside or (mid is None and (gid is not None or si is not None)))

            # Collect short objective summary from direct objective(...) children
            objs = []
            g = tbl.fields.get("groups")
            if isinstance(g, bdl.Table):
                for child in g.items:
                    if isinstance(child, bdl.Call) and child.name == "objective":
                        ot = clean_objective(self.comments.get(child.line, ""))
                        if ot and ot not in objs:
                            objs.append(ot)
                        if len(objs) >= 2:
                            break
            summary = ", ".join(objs)
            if len(summary) > 92:
                summary = summary[:89].rsplit(" ", 1)[0] + "..."

            rec = {
                "id": qid,
                "n": qname,
                "lv": qlv,
                "rlv": rlv,
                "f": fac,
                "cl": ",".join(cls_list) if cls_list else None,
                "pre": pre,
                "m": mid,
                "x": nx,
                "y": ny,
                "ins": inside,
                "gid": gid,
                "gn": gname,
                "si": si,
                "sin": sname,
                "o": summary,
            }

            if qid not in self.quests:
                self.quests[qid] = rec
                self.order.append(qid)
            else:
                # Merge fuller data if the same quest appeared twice
                cur = self.quests[qid]
                if not cur["m"] and rec["m"]:
                    cur["m"], cur["x"], cur["y"], cur["ins"] = rec["m"], rec["x"], rec["y"], rec["ins"]
                if not cur["gid"] and rec["gid"]:
                    cur["gid"], cur["gn"] = rec["gid"], rec["gn"]
                if not cur["o"] and rec["o"]:
                    cur["o"] = rec["o"]
                if not cur["pre"] and rec["pre"]:
                    cur["pre"] = rec["pre"]
            return

        # Propagate any enclosing table's faction/class constraints (e.g. a faction header)
        efac, ecls = inherited_fac, inherited_cls
        if tables:
            fac, rcls = parse_faction_and_class_from_races(tables[0].fields.get("races"))
            cls_list = parse_classes(tables[0].fields.get("classes"))
            if rcls and rcls not in cls_list:
                cls_list.append(rcls)
            efac = fac or inherited_fac
            ecls = cls_list or inherited_cls
        for a in args:
            if isinstance(a, (bdl.Table, bdl.Call)):
                self.walk(a, efac, ecls)


def build_client(client: str):
    version = bdl.CLIENT_VERSION[client]
    result = {}
    all_pre_names = {}
    files = [(f, t, False) for f, t in bdl.load_att(client).items()]
    if client == "forever":
        # Same fallback as build_dungeon_loot.py: classic raid files fill commented-out Forever raids
        files += [(f, t, True) for f, t in bdl.load_att("era").items()]
    for filename, text, fallback in files:
        key = bdl.file_key(filename)
        if key not in bdl.META:
            continue
        if client == "era" and bdl.META[key][4]:
            continue
        if fallback and key in result:
            continue
        tokens, comments = bdl.tokenize(bdl.preprocess(text, version))
        root = bdl.find_root(tokens)
        ex = QuestExtractor(version, tokens, comments, key)
        if root is not None:
            for t in bdl.table_args(root):
                ex.walk(t)
        # Also pick up legacy top-level n(QUESTS, ...) tables (e.g. Classic Scholomance / Scarlet Monastery)
        for idx, (tk, tv, _) in enumerate(tokens):
            if tk == "name" and tv == "n" and idx + 2 < len(tokens) and tokens[idx + 1][1] == "(" and tokens[idx + 2][1] == "QUESTS":
                p = bdl.Parser(tokens)
                p.i = idx
                ex.walk(p.expr())
        if not ex.order:
            continue
        if key not in result or len(ex.order) > len(result[key].order):
            result[key] = ex
            all_pre_names.update(ex.pre_names)
    return result, all_pre_names


def emit_client(lines: list[str], client: str, data: dict, pre_names: dict):
    lines.append(f"ns.DUNGEON_QUEST_SOURCES.{client} = function() return {{")
    lines.append("\tdungeons = {")
    d_count, q_count = 0, 0
    known_qids = set()
    referenced_pres = set()
    for key in bdl.META:
        ex = data.get(key)
        if not ex or not ex.order:
            continue
        lines.append(f"\t\t{key} = {{")
        for qid in ex.order:
            q = ex.quests[qid]
            known_qids.add(qid)
            parts = [f"id={q['id']}", f"n={bdl.lua_str(q['n'])}"]
            if q["lv"]:
                parts.append(f"lv={q['lv']}")
            if q["rlv"] and q["rlv"] != q["lv"]:
                parts.append(f"rlv={q['rlv']}")
            if q["f"]:
                parts.append(f"f={bdl.lua_str(q['f'])}")
            if q["cl"]:
                parts.append(f"cl={bdl.lua_str(q['cl'])}")
            if q["pre"]:
                parts.append("pre={" + ",".join(str(p) for p in q["pre"]) + "}")
                referenced_pres.update(q["pre"])
            if q["m"]:
                parts.append(f"m={q['m']},x={q['x']},y={q['y']}")
            elif q["ins"]:
                parts.append("ins=true")
            if q["gid"]:
                parts.append(f"gid={q['gid']}")
            if q["gn"]:
                parts.append(f"gn={bdl.lua_str(q['gn'])}")
            if q["si"]:
                parts.append(f"si={q['si']}")
            if q["sin"]:
                parts.append(f"sin={bdl.lua_str(q['sin'])}")
            if q["o"]:
                parts.append(f"o={bdl.lua_str(q['o'])}")
            lines.append("\t\t\t{" + ",".join(parts) + "},")
            q_count += 1
        lines.append("\t\t},")
        d_count += 1
    lines.append("\t},")

    # Emit external pre-quest names (quests referenced by pre={...} that live outside the dungeon files)
    ext_ids = sorted(pid for pid in referenced_pres if pid not in known_qids and pid in pre_names)
    if ext_ids:
        lines.append("\tpreNames = {")
        for pid in ext_ids:
            lines.append(f"\t\t[{pid}]={bdl.lua_str(pre_names[pid])},")
        lines.append("\t},")
    lines.append("} end")
    print(f"  {client}: {d_count} dungeons/raids, {q_count} quests, {len(ext_ids)} external pre-quest names")


def main():
    lines = [
        "-- Made by tools/build_dungeon_quests.py: do not edit by hand.",
        "-- Quests: AllTheThings (https://github.com/ATTWoWAddon/AllTheThings), MIT licence: see THIRD-PARTY-NOTICES.txt.",
        "-- Built-in fallback & supplement quest catalog so every dungeon's quests show even without Questie.",
        "-- Fields: id, n=name, lv=level, rlv=reqLevel, f=faction(A/H), cl=classes, pre={preQids},",
        "--         m/x/y=outdoor giver map & coords, ins=starts inside, gid/gn=NPC id/name, si/sin=starter item, o=summary.",
        f"-- AllTheThings commit {bdl.att_commit()}.",
        "local _, ns = ...",
        "",
        "-- Each client's table is built lazily the first time Core.getQuestCatalog() asks for it",
        "ns.DUNGEON_QUEST_SOURCES = {}",
        "",
    ]
    for client in ("forever", "era"):
        print(f"Reading AllTheThings quests for {client}...")
        data, pre_names = build_client(client)
        emit_client(lines, client, data, pre_names)
        lines.append("")
    with open(OUT_PATH, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(lines))
    print("Wrote", OUT_PATH)


if __name__ == "__main__":
    main()
