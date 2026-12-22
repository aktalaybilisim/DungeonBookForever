"""The addon's picture cards (CurseForge page and gallery): see gallery.py here and store-page.md in the skill.

Every game picture is a crop of a real screenshot; src/ keeps the crops. No character name may be in one.
    python tools/gallery/cards.py [02 05]
"""
import sys

sys.dont_write_bytecode = True
from gallery import HERO, LEFT, crop, page, render, scene

LOGO = "../../../media/DungeonBookForever_logo.png"  # seen from src/

# ---- crops: a screenshot's stamp, then (left, top, right, bottom) in its pixels -------------------------------------
scene("122226_171604", (0, 60, 850, 538), "bg_felwood")  # 16:9, only the world: no window, no name
scene("122226_161047", (0, 30, 850, 508), "bg_hold")
WINDOW = (656, 100, 1528, 702)  # the book, inside its frame
crop("122226_153735", WINDOW, "book")
crop("122226_153753", (668, 198, 1508, 340), "raids")
crop("122226_154938", (340, 264, 1213, 864), "quests")
crop("122226_154938", (1238, 278, 1584, 738), "tracker")
# reserves.png: pasted by the user too (Reserves & Rules, the list of reserved items)
# loot.png: from a picture the user pasted (Blackrock Depths, the mouse over Blackveil Cape); only src/ has it
crop("122226_154030", (693, 545, 990, 714), "menu")
# tiers.png: pasted too (Tier Sets with the class menu open)
crop("122226_154645", (916, 264, 1772, 685), "chain")
crop("122226_153830", WINDOW, "reals")
crop("122226_154354", (62, 124, 1208, 688), "map")


def shot(name, x, y, w):
    return '<img class="abs shot" src=%s.png style="left:%dpx;top:%dpx;width:%dpx">' % (name, x, y, w)


def left(bg, title, texts, pics, width=560):
    """Text left, the thing right."""
    return page(bg, LEFT, '<div class=in style="padding:60px 70px;display:flex;align-items:center"><div style="width:%dpx"><h1 style="font-size:76px">%s</h1>%s</div></div>' % (
        width, title, "".join("<p class=s>%s</p>" % t for t in texts)) + pics)


C = {}

C["01_hero"] = page("bg_hold", HERO, '''
<img class="abs logo" src=%s style="left:60px;top:10px;width:640px;mask-image:linear-gradient(90deg,#0000 0%%,#000 4%%,#000 96%%,#0000 100%%),linear-gradient(#0000 0%%,#000 9%%,#000 92%%,#0000 99%%)">
<div class=abs style="left:96px;top:640px;width:680px"><h1 style="font-size:80px">Every dungeon in one book</h1>
<p class=s>Quests, bosses, loot and the way there, for WoW Forever and Classic Era.</p></div>''' % LOGO + shot("book", 800, 160, 1080))

C["02_book"] = left("bg_felwood", "A card for every dungeon and raid", [
    "Level range, your quests and the number of bosses at a glance.",
    "Star your favourites, or search for any quest, boss or item."],
    shot("book", 690, 60, 1170) + shot("raids", 900, 810, 960))

C["03_quests"] = left("bg_hold", "Every quest, before you go in", [
    "Who gives it, where they stand and what you get.",
    "Quests that lead to another one are listed too, so you miss none."], shot("quests", 690, 130, 1180))

C["04_tracker"] = left("bg_felwood", "Your dungeon, pinned to the screen", [
    "Close the book and keep the list.",
    "The tour takes you from one quest giver to the next, and ticks off what you have done."],
    shot("tracker", 1090, 60, 720), 900)

C["05_loot"] = left("bg_hold", "What every boss drops", [
    "Point at an item to see who drops it and, on WoW Forever, how often players saw it.",
    "Tick <b>Only for me</b> to see just what your class can use."], shot("loot", 690, 130, 1180))

C["06_reserve"] = left("bg_felwood", "Reserve an item with a right click", [
    "Tell your group, or ask the leader, with the item&rsquo;s link and its boss.",
    "Set your loot rules once and announce them with one click."], shot("menu", 1010, 110, 840) + shot("reserves", 690, 660, 1180), 600)

C["07_tiers"] = left("bg_hold", "Tier sets for all nine classes", [
    "Tier 0, 0.5 and 1, piece by piece, and where each one comes from.",
    "Pieces you own are counted for you."], shot("tiers", 690, 130, 1180))

C["08_chain"] = left("bg_felwood", "The Tier&nbsp;0.5 chain, step by step", [
    "All 29 quests in order, and the one you are on.",
    "Click a step for the way to its NPC."], shot("chain", 690, 190, 1180))

C["09_reals"] = left("bg_hold", "Spend your Undermine Reals well", [
    "Everything the vendor in Booty Bay sells, and what it costs.",
    "See which bosses still give you a Real today. WoW Forever only."], shot("reals", 690, 130, 1180))

C["10_map"] = left("bg_felwood", "It shows you the way", [
    "A mark on the game&rsquo;s own map, or in TomTom.",
    "With our Navigator Forever, seen here, you also get the road and an arrow."], shot("map", 690, 210, 1180))

render(C)
