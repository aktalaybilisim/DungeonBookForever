"""Dungeon Book Forever's picture cards (CurseForge page and gallery): 1120x560, four of them moving. See gallery.py here
and store-page.md in the wow-addon skill.

    python tools/gallery/cards.py [02 05]

Every window is a crop of the user's own screenshots; src/ keeps the crops. No player's name may be in one: the names in the
list of rolls are blurred. The films put these crops together as the addon does it, step by step.
"""
import os
import sys

sys.dont_write_bytecode = True
from PIL import Image, ImageFilter

import game_art
from gallery import NOTE, SHOTS, SRC, Film, card, crop, icon, mouse, part, path, red, render, scene

WIN = (872, 602)  # the book inside its frame, in every screenshot


# ---- crops: a screenshot's stamp, then (left, top, right, bottom) in its pixels -------------------------------------
def window(stamp, x, y, name):
    crop(stamp, (x, y, x + WIN[0], y + WIN[1]), name)


def patched(name, stamps, make):
    """src/<name>.png out of several screenshots; kept when they are gone"""
    to = os.path.join(SRC, name + ".png")
    if not all(os.path.exists(SHOTS % s) for s in stamps):
        if os.path.exists(to):
            return
        sys.exit("no screenshots for " + name)
    make([Image.open(SHOTS % s).convert("RGB") for s in stamps]).save(to)


def with_head(height):
    """A page of Blackrock Depths under the head it has when you come from the dungeon cards"""
    def make(ims):
        (page, at), (head, over) = zip(ims, AT)
        im = page.crop((*at, at[0] + WIN[0], at[1] + WIN[1]))
        im.paste(head.crop((*over, over[0] + WIN[0], over[1] + height)), (0, 0))
        return im
    return make


window("122226_153735", 656, 100, "book")
AT = ((916, 114), (565, 213))
patched("page_quests", ("122226_154836", "122226_195144"), with_head(88))
AT = ((339, 261), (565, 213))
patched("page_loot", ("122226_155025", "122226_195144"), with_head(190))
crop("122226_154938", (339 + 8, 261 + 154, 339 + 186, 261 + 186), "close_tracker")  # the button when the tracker is open
crop("122226_154938", (1238, 278, 1584, 738), "tracker")
# loot.png and tiers.png: from pictures the user pasted (Blackrock Depths with the mouse over Blackveil Cape; Tier Sets with
# the class menu open). Only src/ has them.
window("122226_153830", 656, 100, "reals")
crop("122226_154645", (916, 264, 1772, 685), "chain")
crop("122226_154354", (62, 124, 1208, 688), "map")
window("122226_154058", 656, 100, "maraudon")
crop("122226_154030", (693, 545, 990, 714), "menu")
crop("122226_195206", (579, 361, 1397, 560), "rules")
crop("122226_232126", (1528, 691, 1819, 837), "run")

LASH = (53, 412, 300, 433)  # the line of Satyr's Lash in the window, right of its icon


def reserved(ims):
    """The same line once the item is reserved: [HR], as it stands before a reserved item, then the name"""
    im = ims[0].crop((656, 100, 656 + WIN[0], 100 + WIN[1])).crop(LASH)
    name = im.crop((0, 0, 120, im.height))
    im.paste(name, (34, 0))
    im.paste(ims[1].crop((618, 558, 652, 558 + im.height)), (0, 0))
    return im


patched("lash_hr", ("122226_154058", "122226_195144"), reserved)

NAMES = [(847, 341, 919, 356), (828, 384, 900, 399), (828, 427, 888, 442), (846, 470, 918, 485), (828, 512, 888, 527), (843, 555, 950, 570), (828, 598, 888, 613)]


def without_names(ims):
    im = ims[0]
    for b in NAMES:
        im.paste(im.crop(b).filter(ImageFilter.GaussianBlur(4)), b[:2])
    return im.crop((674, 324, 1127, 618))


patched("rolls", ("122426_000901",), without_names)

# Scenes with nothing but the character
CX = 560  # where it stands in the card
for stamp, box, name in (("122026_163322", (655, 415, 1064, 715), "felwood"), ("122226_232126", (836, 345, 1341, 715), "prison")):
    to = os.path.join(SRC, name + ".jpg")
    if os.path.exists(SHOTS % stamp):
        im = Image.open(SHOTS % stamp).convert("RGB").crop(box)
        if name == "felwood":  # (mirrored: on the other side a bright green pool would show beside the window)
            im = im.transpose(Image.FLIP_LEFT_RIGHT)
        im.resize((1515, 1110), Image.LANCZOS).filter(ImageFilter.UnsharpMask(2, 60, 2)).save(to, quality=92, optimize=True)
scene("122226_161047", (0, 30, 850, 508), "bg_hold")
scene("122226_171604", (0, 60, 850, 538), "bg_felwood")


def edit_box(name, kind):
    """The game's own Edit Mode box, blue ("highlight") or yellow ("selected"), as one picture for border-image"""
    to = os.path.join(SRC, name + ".png")
    if os.path.exists(to):
        return
    game = game_art.Casc("wowf")
    of = game_art.atlases(game)

    def piece(n):
        f, *box = of[n % ("editmode-actionbar-%s-nineslice" % kind)]
        return game_art.picture(game.get(f)).crop(box)

    out, corner = Image.new("RGBA", (48, 48)), piece("%s-corner")
    for x, y, im in ((0, 0, corner), (32, 0, corner.transpose(Image.FLIP_LEFT_RIGHT)), (0, 32, corner.transpose(Image.FLIP_TOP_BOTTOM)),
                     (32, 32, corner.transpose(Image.ROTATE_180)), (16, 0, piece("_%s-edgetop")), (16, 32, piece("_%s-edgebottom")),
                     (0, 16, piece("!%s-edgeleft")), (32, 16, piece("!%s-edgeright")), (16, 16, piece("%s-center"))):
        out.paste(im, (x, y))
    out.save(to)


edit_box("edit_blue", "highlight")
edit_box("edit_yellow", "selected")


# ---- parts ---------------------------------------------------------------------------------------------------------
def view(name, x, y, w, h, at=(0, 0), zoom=1.0, border=16, inner="", style=""):
    """A framed piece of a window: w x h in the card with its frame, from the point at of the crop, zoom times its size.
    inner: more things on it, in the crop's own pixels (put())."""
    size = Image.open(os.path.join(SRC, name + ".png")).size
    return ('<div class="shot abs" style="left:%.1fpx;top:%.1fpx;width:%.1fpx;height:%.1fpx;border-width:%dpx;overflow:hidden;%s">'
            '<div class=abs style="left:0;top:0;width:%dpx;height:%dpx;transform-origin:0 0;transform:scale(%.4f) translate(%.1fpx,%.1fpx);background:url(%s.png)">%s</div></div>'
            % (x, y, w, h, border, style, *size, zoom, -at[0], -at[1], name, inner))


def put(name, x, y, alpha=1.0):
    return '<img class=abs src=%s.png style="left:%.1fpx;top:%.1fpx;opacity:%.2f">' % (name, x, y, alpha) if alpha > 0 else ""


def press(t, *clicks):
    """The pointer's size: a little smaller at each click"""
    return 56 - 9 * max([0] + [part(t, c - .12, c) * (1 - part(t, c + .06, c + .2)) for c in clicks])


def say(text, x, y, w=460):
    return '<div class="abs lab" style="left:%dpx;top:%dpx;width:%dpx;text-align:center;font-size:28px">%s</div>' % (x, y, w, text)


C = {}

# ---- cards ---------------------------------------------------------------------------------------------------------
LOGO = '<img src=../../../media/DungeonBookForever_logo.png style="display:block;width:330px;height:330px;margin:-46px 0 -6px 4px;mix-blend-mode:screen;mask-image:linear-gradient(90deg,#0000 2%,#000 12%,#000 88%,#0000 98%),linear-gradient(#0000 2%,#000 10%,#000 94%,#0000);mask-composite:intersect">'
C["01_hero"] = card("Every dungeon in one book", "Quests, bosses, loot and the way there.", scene="bg_hold.jpg",
    art=view("book", 446, 52, 612, 456, (0, 82), .94)).replace("<h1>", LOGO + '<h1 style="font-size:42px">')


BOOK = dict(x=446, y=56, w=612, h=448, at=(0, 38), zoom=.9)


def on_book(x, y):
    """A point of the window -> of the card"""
    return BOOK["x"] + 16 + (x - BOOK["at"][0]) * BOOK["zoom"], BOOK["y"] + 16 + (y - BOOK["at"][1]) * BOOK["zoom"]


def book(t):
    """The cards, a click on Blackrock Depths, its quests, a click on the other tab, its loot"""
    quests, loot = 1.6 < t < 7.2, 4.1 < t < 7.2  # (a page changes at once)
    a, b, home = on_book(170, 325), on_book(265, 207), (1010, 470)
    x = view("book", inner=put("page_quests", 0, 0, quests) + put("page_loot", 0, 0, loot), **BOOK)
    mx, my = path(t, [(0, *home), (.5, *home), (1.4, *a), (2.9, *a), (3.8, *b), (4.7, *b), (5.7, *home), (7.5, *home)])
    return card("Pick a<br>dungeon", "One click opens its quests, bosses and loot.",
                "Its card shows the levels, your quests and how many bosses wait.", scene="bg_felwood.jpg", art=x + mouse(mx, my, press(t, 1.55, 4.05)))


C["02_book"] = Film(book, 7.6, .2, fps=10)

C["03_quests"] = card("Every quest, before you go in", "Who gives it, where they stand and what you get.", kind="top", scene="bg_hold.jpg",
    art=view("page_quests", 62, 204, 996, 292, (0, 257), 1.105))


def tracker(t):
    """A click on Track on Screen, the tracker comes, the book closes, the list stays"""
    on, shut = 1.6 < t < 7.8, 3.6 < t < 7.8  # (windows come and go at once, as in the game)
    x = ""
    if not shut:
        x += view("page_quests", 440, 96, 540, 372, (0, 90), .85, inner=put("close_tracker", 8, 154, on))
    if on:
        x += view("tracker", 714, 62, 344, 440, (0, 0), .902)
    button = (440 + 16 + 95 * .85, 96 + 16 + (170 - 90) * .85)
    home = (620, 505)
    mx, my = path(t, [(0, *home), (.4, *home), (1.4, *button), (2.2, *button), (3.2, *home), (8, *home)])
    word = "1. Track on Screen" if t < 1.75 else "2. Esc closes the book" if t < 3.7 else "The list stays" if t < 7.8 else ""
    return card("Pinned to<br>the screen", "Close the book and keep the list while you play.", "The tour takes you from one quest giver to the next.",
                scene="felwood.jpg", light=1.5, art=x + say(word, 400, 46, 310) + mouse(mx, my, press(t, 1.55)), note=NOTE)


C["04_tracker"] = Film(tracker, 8.2, 5.5, fps=10)

C["05_loot"] = card("What every boss drops", "Point at an item: who drops it, and how often players saw it.", "Tick <b>Only for me</b> to hide what your class cannot use. The counts are for WoW Forever.",
    scene="bg_hold.jpg", art=view("loot", 446, 52, 612, 456, (0, 98), .9))

SHOP = dict(x=446, y=84, w=612, h=330, at=(0, 268), zoom=1.1)


def reserve(t):
    """A right click on the item, Reserve Item, and [HR] stands before its name"""
    z, ox, oy = SHOP["zoom"], SHOP["x"] + 16, SHOP["y"] + 16 - 268 * SHOP["zoom"]
    menu, done = 1.55 < t < 3.65, 3.65 < t < 7.1
    x = view("maraudon", inner=put("lash_hr", LASH[0], LASH[1], done), **SHOP)
    item, pick, home = (ox + 120 * z, oy + 425 * z), (ox + 175 * z, oy + 484 * z), (1010, 505)
    if menu:
        x += view("menu", ox + 28 * z, oy + 436 * z, 297 * z + 20, 169 * z + 20, (0, 0), z, border=10)
    mx, my = path(t, [(0, *home), (.4, *home), (1.35, *item), (2.0, *item), (2.9, *pick), (3.8, *pick), (4.8, *home), (7.2, *home)])
    word = "1. Right-click the item" if t < 1.6 else "2. Reserve Item" if t < 3.7 else "[HR]: it is reserved" if t < 7 else ""
    return card("Reserve<br>an item", "Two clicks, and your group can know what you came for.", "Announce it with its link and boss, or ask the leader for it.",
                scene="bg_felwood.jpg", art=x + say(word, 522, 42) + mouse(mx, my, press(t, 1.5, 3.55)))


C["06_reserve"] = Film(reserve, 7.3, 2.6, fps=10)

C["07_tiers"] = card("Tier sets for all nine classes", "Each piece with the boss or quest it comes from.", kind="top", scene="bg_hold.jpg",
    art=view("tiers", 62, 200, 996, 306, (0, 133), 1.105))

C["08_chain"] = card("Tier 0.5, step by step", "All 29 quests in order, and the one you are on.", "Click a step for the way to its NPC.", scene="bg_felwood.jpg",
    art=view("chain", 446, 52, 612, 456, (0, 0), 1.01))

C["09_reals"] = card("Spend your Reals well", "All that the vendor in Booty Bay sells for Undermine Reals.", kind="top", scene="bg_hold.jpg",
    art=view("reals", 62, 200, 996, 306, (0, 88), 1.105))

C["10_map"] = card("It shows you the way", "A mark on the game's own map, or in TomTom.", "Seen here with our Navigator Forever: it adds the road and an arrow.", scene="bg_felwood.jpg",
    art=view("map", 446, 52, 612, 456, (78, 41), .86))

C["11_run"] = card("Your run at<br>a glance", "Time, experience, loot value and the bosses left.", "It opens by itself when you enter a dungeon.", scene="prison.jpg", light=1.35, note=NOTE,
    art=view("run", 600, 62, 460, 239, (0, 0), 1.52, border=9))

C["12_rolls"] = card("Every roll,<br>on record", "Need, Greed and who won, for every item of the run.", "A roll that looks wrong gets a mark. Your last 30 runs are kept.", scene="bg_hold.jpg",
    art=view("rolls", 446, 66, 612, 408, (0, 0), 1.28))

MENU = ["Options", "AddOns", "Edit Mode", "Support", "Macros"]


def settings(t):
    """Esc, Edit Mode, drag the run window, Save: it stays where it was put"""
    menu, edit = .3 < t < 1.8, 1.8 < t < 5.7
    k = part(t, 3.0, 4.2) if t < 8.2 else 0
    w, h = 340, 176
    x0, y0 = 440 + 266 * k, 150 + 160 * k
    mx, my = path(t, [(0, 1010, 480), (.5, 1010, 480), (1.4, 925, 271), (2.0, 925, 271), (2.8, 600, 240), (3.0, 600, 240), (4.2, 866, 400),
                      (4.5, 866, 400), (5.3, 985, 103), (5.8, 985, 103), (6.8, 1010, 500), (8.4, 1010, 480)])
    x = ""
    if edit:
        x += '<div class=abs style="left:380px;top:9px;width:731px;height:542px;mask-image:linear-gradient(90deg,#0000,#000 25%);background:repeating-linear-gradient(90deg,#fff5 0 1px,#0000 1px 52px) 14px 0,repeating-linear-gradient(#fff5 0 1px,#0000 1px 52px) 0 41px"></div>'
    x += view("run", x0, y0, w, h, (0, 0), (w - 14) / 291, border=7)
    if edit:
        x += ('<div class="abs name" style="left:%.1fpx;top:%.1fpx;width:%dpx;height:%dpx;border:16px solid #0000;border-image:url(edit_%s.png) 16 fill stretch;display:grid;place-items:center;font-size:21px;text-shadow:1px 2px 0 #000,0 0 6px #000;white-space:nowrap">Dungeon Book: Run window</div>'
              % (x0 - 4, y0 - 4, w + 8, h + 8, "yellow" if t > 2.85 else "blue"))
        x += ('<div class="plate abs" style="left:800px;top:34px;width:260px;height:102px;text-align:center;padding-top:12px"><div class=name style="font-size:21px;margin-bottom:7px">HUD Edit Mode</div>%s</div>'
              % red("Save", 42, 5.45 < t < 5.7, "width:190px"))
    if menu:
        x += ('<div class="plate abs" style="left:790px;top:118px;width:270px;padding:16px 0 14px;text-align:center"><div class="name gold" style="font-size:22px;margin-bottom:8px">Game Menu</div>%s</div>'
              % "".join('<div style="height:49px">%s</div>' % red(m, 45, m == "Edit Mode" and 1.5 < t < 1.75, "width:220px") for m in MENU))
    word = "1. Esc, then Edit Mode" if t < 1.8 else "2. Drag the window" if t < 4.5 else "3. Save" if t < 5.7 else "There it stays" if t < 8.2 else ""
    return card("Put it where you want", "The tracker and the run window move in Edit Mode.", "There you also choose their size and when they show.",
                scene="prison.jpg", light=1.35, art=x + say(word, 390, 62, 400) + mouse(mx, my, press(t)), note=NOTE)


C["13_edit_mode"] = Film(settings, 8.4, 3.6, fps=10)

C["14_rules"] = card("Loot rules, said once", "Pick your rules, then announce them with one click.", kind="top", scene="bg_felwood.jpg",
    art=view("rules", 62, 200, 996, 266, (0, 0), 1.178) + '<div class="abs small" style="left:0;width:1120px;top:474px;text-align:center;margin:0">Messages by themselves are off until you tick them.</div>')

# The best weapon at levels 20, 40 and 60 (before raids) on WoW Forever, for one spec of each class: what Bis.getSlotItems
# (Bis.lua) puts first, the same for both factions. The table in docs/curseforge.md names them: change both together.
LEVELS = (20, 40, 60)
BEST = {"Warrior": ("#c79c6e", 1292, 8708, 22384), "Paladin": ("#f58cba", 7230, 1982, 647), "Hunter": ("#abd473", 272999, 13038, 19107),
        "Rogue": ("#fff569", 1935, 2164, 12590), "Priest": ("#ffffff", 272996, 7721, 13360), "Shaman": ("#3f8fff", 2271, 873, 13937),
        "Mage": ("#69ccf0", 2567, 286649, 22383), "Warlock": ("#9d8fdb", 15109, 873, 20069), "Druid": ("#ff7d0a", 2194, 868, 279261)}
game_art.save({}, {"item_%d" % i: i for _, *ids in BEST.values() for i in ids}, {})


def by_class():
    """A column for each class, a row for each level"""
    left, step, top, z = 186, 97, 180, 64
    x = "".join('<div class="abs name gold" style="left:62px;top:%dpx;width:112px;height:%dpx;display:grid;place-items:center end;font-size:25px">Level %d</div>'
                % (top + 88 + r * 73, z, lvl) for r, lvl in enumerate(LEVELS))
    for i, (name, (colour, *ids)) in enumerate(BEST.items()):
        x += ('<div class="plate" style="position:absolute;left:%dpx;top:%dpx;width:%dpx;height:308px"></div>' % (left + i * step, top, step - 9))
        x += ('<div class=abs style="left:%dpx;top:%dpx;width:%dpx;text-align:center"><img src=%s.png style="width:48px;height:48px;margin-top:7px">'
              '<div class=name style="font-size:18px;line-height:1.1;color:%s;text-shadow:1px 2px 0 #000">%s</div>%s</div>'
              % (left + i * step, top, step - 9, name, colour, name,
                 "".join('<div class=abs style="left:%dpx;top:%dpx">%s</div>' % ((step - 9 - z) // 2, 88 + r * 73, icon("item_%d" % n, z)) for r, n in enumerate(ids))))
    return x + '<div class="abs small" style="left:62px;top:503px;margin:0;font-size:20px">Shown: the best weapon for one spec of each class. The book lists every slot.</div>'


C["15_bis"] = card("The best items for your level", "For every class and spec, with the boss, quest or vendor.", kind="top", scene="bg_hold.jpg", note=NOTE,
    art=by_class())

render(C)
