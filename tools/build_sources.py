#!/usr/bin/env python3
"""Builds tools/recipe_sources.lua: where each recipe item comes from, and the skill
at which a trainer teaches each recipe.

Umbral Market says what a recipe item costs on the auction house but not where else to
get it. The AllTheThings addon (MIT licence) keeps a database of WoW: Forever that does:
which vendor sells it, for what currency and at what reputation, or what drops it. This
reads that database with tools/att_extract.lua and writes the answer per recipe item.
The names of zones, factions and currencies come from the game's own tables on
wago.tools. NPC names are not in the client; the addon asks the game for them. The level
a reagent is mostly found at comes from cmangos' classic-db (GPL-3.0), the world of
classic WoW: which creatures drop it and which nodes hold it; only that level is kept.

Run it when AllTheThings has new data; update_prices.py copies the result to the addon.
It needs a Lua 5.1 interpreter: tests/run_tests.sh builds one.
"""
import argparse
import csv
import difflib
import gzip
import io
import json
import os
import re
import shutil
import subprocess
import sys
import time
import urllib.request
from pathlib import Path

import update_prices

ATT_REPO = "ATTWoWAddon/AllTheThings"
ATT_HOME = f"https://github.com/{ATT_REPO}"
ATT_DATABASE = "db/Camelot"  # Blizzard's internal name for WoW: Forever
WAGO = "https://wago.tools"
USER_AGENT = "Tradewinds-sources/1.0 (WoW: Forever trading addon companion)"

HORDE, ALLIANCE = 1, 2  # AllTheThings' "r" field
SIDE = {HORDE: "H", ALLIANCE: "A"}
# Reputation above Neutral 0 -> the game's standing number (FACTION_STANDING_LABEL4..8).
STANDING = {0: 4, 3000: 5, 9000: 6, 21000: 7, 42000: 8}
HOW_ORDER = ("vendor", "quest", "object", "item", "mail", "drop", "world")
MAX_NPCS = 3
MAX_SOURCES = 8
# In AllTheThings a dungeon is numbered by the retail Dungeon Journal, and a dungeon new in
# Forever, which that journal lacks, by its map.
FIRST_FOREVER_MAP = 1000


def download(url):
    request = urllib.request.Request(url, headers={"User-Agent": USER_AGENT, "Accept-Encoding": "gzip"})
    with urllib.request.urlopen(request, timeout=180) as response:
        body = response.read()
        if response.headers.get("Content-Encoding") == "gzip":
            body = gzip.decompress(body)
    return body


def cached(path, url):
    if not path.exists():
        path.parent.mkdir(parents=True, exist_ok=True)
        temp = path.with_name(path.name + ".tmp")
        temp.write_bytes(download(url))
        os.replace(temp, path)
    return path


def fetch_database(cache_dir):
    """The AllTheThings database at its newest commit; returns (folder, commit)."""
    commit = json.loads(download(f"https://api.github.com/repos/{ATT_REPO}/commits/master"))["sha"]
    folder = cache_dir / "att" / commit
    raw = f"https://raw.githubusercontent.com/{ATT_REPO}/{commit}/{ATT_DATABASE}"
    index = cached(folder / "Database.xml", f"{raw}/Database.xml").read_text(encoding="utf-8-sig")
    for line in index.splitlines():
        if '<Script file="' in line:
            name = line.split('<Script file="')[1].split('"')[0]
            cached(folder / name, f"{raw}/{name}")
    return folder, commit


def wago_table(cache_dir, name, build):
    """One of the game's tables, as rows of column -> text."""
    path = cached(cache_dir / "wago" / build / f"{name}.csv", f"{WAGO}/db2/{name}/csv?build={build}")
    return list(csv.DictReader(io.StringIO(path.read_text(encoding="utf-8"))))


def fetch_names(cache_dir):
    """Names by id from the game's tables; returns (names, the builds they are from)."""
    builds = json.loads(download(f"{WAGO}/api/builds"))
    forever, retail = builds["wowf"][0]["version"], builds["wow"][0]["version"]

    def table(name, build):
        return wago_table(cache_dir, name, build)

    names = {
        # Type 3 and up: a zone or a city, not a continent.
        "zone": {int(r["ID"]): r["Name_lang"] for r in table("UiMap", forever) if int(r["Type"]) >= 3},
        "map": {int(r["ID"]): r["MapName_lang"] for r in table("Map", forever)},
        "faction": {int(r["ID"]): r["Name_lang"] for r in table("Faction", forever)},
        "currency": {int(r["ID"]): r["Name_lang"] for r in table("CurrencyTypes", forever)},
        # Retail splits Dire Maul and Stratholme into wings: "Stratholme - Main Gate".
        "journal": {int(r["ID"]): r["Name_lang"].split(" - ")[0] for r in table("JournalInstance", retail)},
    }
    return names, {"forever": forever, "retail": retail}


def stations_of(requirements, focus_objects, spells):
    """The station each recipe needs, by spell: an Anvil, a Forge, or one of WoW: Forever's
    own such as the Fermenter. requirements: rows of SpellCastingRequirements; focus_objects:
    rows of SpellFocusObject; spells: the recipes' spells. Recipes needing none are left out."""
    names = {int(row["ID"]): row["Name_lang"] for row in focus_objects}
    stations = {}
    for row in requirements:
        spell, focus = int(row["SpellID"]), int(row["RequiresSpellFocus"] or 0)
        if spell in spells and focus in names:
            stations[spell] = names[focus]
    return stations


def tools_of(totems, categories, items, spells):
    """The tools each recipe needs kept in the bags, by spell: a list with, for each tool, the
    items that serve as it, the one named for it first. totems: rows of SpellTotems, a tool
    category (RequiredTotemCategoryID) or an item (Totem) asked for; categories: rows of
    TotemCategory; items: rows of ItemSparse, whose TotemCategoryID is the tool an item is.
    An item serves a category of its own type whose mask its own covers, as the game has it:
    a Gnomish Army Knife (127) is an Arclight Spanner (1) and a Blacksmith Hammer (4), a Runed
    Arcanite Rod (31) a Runed Copper Rod (1). Recipes needing none are left out."""
    kind = {int(row["ID"]): (int(row["TotemCategoryType"]), int(row["TotemCategoryMask"])) for row in categories}
    serving = {}
    for row in items:
        category = int(row["TotemCategoryID"] or 0)
        if category in kind:
            serving.setdefault(category, []).append(int(row["ID"]))

    def serves(category):
        wanted_type, wanted = kind[category]
        exact = sorted(serving.get(category, []))
        wider = sorted(item for other, (other_type, mask) in kind.items() if other != category
                       and other_type == wanted_type and mask & wanted == wanted for item in serving.get(other, []))
        return exact + wider

    tools = {}
    for row in totems:
        spell = int(row["SpellID"])
        if spell not in spells:
            continue
        needs = [serves(int(row[f"RequiredTotemCategoryID_{n}"])) for n in (0, 1)
                 if int(row[f"RequiredTotemCategoryID_{n}"] or 0) in kind]
        needs += [[int(row[f"Totem_{n}"])] for n in (0, 1) if int(row[f"Totem_{n}"] or 0)]
        needs = [items_serving for items_serving in needs if items_serving]
        if needs:
            tools[spell] = needs
    return tools


def starters_of(abilities, spells):
    """The recipes the game teaches with the profession, by spell: skill -> the skill they
    come at. abilities: rows of SkillLineAbility, where AcquireMethod 1 is learned on reaching
    the skill (MinSkillLineRank, 1 for all of them): Linen Bandage, Smelt Copper, Rough
    Sharpening Stone. spells: the trainer recipes' spells."""
    return {int(row["Spell"]): int(row["MinSkillLineRank"]) for row in abilities
            if row["AcquireMethod"] == "1" and int(row["Spell"]) in spells}


def cooldowns_of(cooldowns, spells):
    """The cooldown of each recipe that has one, in seconds, by spell: Transmute: Iron to
    Gold can be made once an hour, Arcanite once in about two days. cooldowns: rows of
    SpellCooldowns; spells: the recipes' spells."""
    found = {}
    for row in cooldowns:
        spell = int(row["SpellID"])
        milliseconds = max(int(row["RecoveryTime"] or 0), int(row["CategoryRecoveryTime"] or 0))
        if spell in spells and milliseconds > 0:
            found[spell] = max(found.get(spell, 0), milliseconds // 1000)
    return found


def extract(lua, database, item_ids, work_dir):
    """Runs att_extract.lua; returns one dict per place an item is found, the skill at which
    each recipe is learned, by spell, the quests items start, and the turn-ins that can be
    made again ({"turnins": [...], "after": {quest: the quests it comes after}})."""
    ids_file = work_dir / "recipe_items.txt"
    ids_file.parent.mkdir(parents=True, exist_ok=True)
    ids_file.write_text("\n".join(str(item) for item in sorted(item_ids)), encoding="utf-8")
    script = Path(__file__).with_name("att_extract.lua")
    result = subprocess.run([lua, str(script), str(database), str(ids_file)],
                            check=True, capture_output=True, text=True)
    found, learned, quests, again = [], {}, [], {"turnins": [], "after": {}}
    for line in result.stdout.splitlines():
        entry = json.loads(line)
        if "quest" in entry:
            quests.append(entry)
        elif "turnin" in entry:
            again["turnins"].append(entry)
        elif "after" in entry:
            again["after"][entry["after"]] = entry["sourceQuests"]
        elif "spell" in entry:
            # Listed in several places, a recipe has one level; take the lowest if they differ.
            learned[entry["spell"]] = min(entry["learnedAt"], learned.get(entry["spell"], entry["learnedAt"]))
        else:
            found.append(entry)
    return found, learned, quests, again


WRIT = "Craftsman's Writ: "
# A writ's tier is the level its quest needs: Journeyman writs none, Expert 20, Artisan 35.
WRIT_TIERS = {None: "Journeyman", 20: "Expert", 35: "Artisan"}


def writs_of(quests, item_names, zone_names):
    """What each Craftsman's Writ asks for: {writ item: {"item", "count", "quest", "npc",
    "place", "tier"}}. A writ starts a quest that takes one crafted item (200 for ammunition)
    to a customer. quests: as extract gives them; item_names: item id -> name, to tell a
    writ by its name; zone_names: map id -> zone."""
    writs = {}
    for quest in quests:
        cost = [entry for entry in quest.get("cost") or [] if entry[0] == "i"]
        for starter in quest["starters"]:
            if not item_names.get(starter, "").startswith(WRIT) or len(cost) != 1:
                continue
            writ = {"item": cost[0][1], "count": cost[0][2], "quest": quest["quest"],
                    "npc": (quest.get("crs") or [None])[0], "place": zone_names.get(quest.get("map")),
                    "tier": WRIT_TIERS.get(quest.get("lvl"))}
            writs[starter] = {key: value for key, value in writ.items() if value is not None}
    return writs


def place_of(chain, names):
    """The zone or dungeon nearest to the item in its chain."""
    for node in reversed(chain):
        if node["kind"] == "Instance":
            # Its own name, not the zone its entrance is in.
            table = names["journal"] if node["id"] < FIRST_FOREVER_MAP else names["map"]
            if node["id"] in table:
                return table[node["id"]]
            continue
        # A heading such as Timbermaw Hold lists the zones it spans.
        for map_id in [node.get("map")] + (node.get("maps") or [] if node["kind"] == "CustomHeader" else []):
            if map_id in names["zone"]:
                return names["zone"][map_id]
        if node["kind"] == "Map":
            name = names["zone"].get(node["id"]) or names["map"].get(node["id"])
            if name:
                return name
    return None


def classify(found, names):
    """One place an item is found -> a source for the addon, or None when it tells nothing."""
    chain = found["chain"]
    leaf, parents = chain[-1], chain[:-1]
    # u: never in the game, or removed from it.
    if any(node.get("u") for node in chain) or found["category"] == "Craftables":
        return None
    headers = {node.get("constant") or node.get("name") for node in parents if node["kind"] == "CustomHeader"}

    def nearest(kind):
        return next((node for node in reversed(parents) if node["kind"] == kind), None)

    npc, quest, encounter, thing = nearest("NPC"), nearest("Quest"), nearest("Encounter"), nearest("Object")
    container = nearest("Item")
    common = next((node for node in parents if node.get("constant") == "COMMON_VENDOR_ITEMS"), None)
    priced = leaf.get("cost") or leaf.get("minReputation") or (npc and (npc.get("cost") or npc.get("minReputation")))

    source = {}
    seller = None
    if quest:
        source["how"] = "quest"
        source["quest"] = quest["id"]
        source["npcs"] = (quest.get("qgs") or [])[:1]
    elif common:
        source["how"] = "vendor"
        source["common"] = True
        source["npcs"] = (common.get("crs") or [])[:MAX_NPCS]
    elif npc and ("VENDORS" in headers or priced):
        source["how"] = "vendor"
        source["npcs"] = [npc["id"]]
        seller = npc
    elif thing:
        source["how"] = "object"
        source["name"] = thing.get("name")
        seller = thing
    elif "MINIMAP_TRACKING_MAILBOX" in headers:
        source["how"] = "mail"
    elif encounter or npc:
        source["how"] = "drop"
        boss = npc["id"] if npc else encounter.get("npcID")
        source["npcs"] = [boss] if boss else (encounter.get("crs") or [])[:MAX_NPCS]
    elif "ZONE_DROPS" in headers or leaf.get("crs"):
        source["how"] = "drop"
        source["npcs"] = (leaf.get("crs") or [])[:MAX_NPCS]
    elif "TREASURES" in headers:
        source["how"] = "object"
    elif found["category"] == "WorldDrops":
        source["how"] = "world"
    elif container:
        source["how"] = "item"
        source["item"] = container["id"]
    else:
        return None

    side = next((node["r"] for node in reversed(chain) if node.get("r") in SIDE), None)
    if side:
        source["side"] = SIDE[side]
    place = place_of(chain, names)
    if place:
        source["place"] = place
    event = next((node.get("name") for node in reversed(parents)
                  if node["kind"] == "CustomHeader" and node.get("e") and node.get("constant", "").endswith("_HEADER")), None)
    if event:
        source["event"] = event

    if source["how"] in ("vendor", "object"):
        cost = []
        for kind, what, count in leaf.get("cost") or (seller or {}).get("cost") or []:
            if kind == "c" and what in names["currency"]:
                cost.append(["c", what, names["currency"][what], count])
            elif kind == "i":
                cost.append(["i", what, count])
        if cost:
            source["cost"] = cost
    reputation = leaf.get("minReputation") or (seller or quest or {}).get("minReputation")
    if reputation:
        faction, standing = reputation
        source["rep"] = [faction, names["faction"][faction], STANDING[standing]]
    if leaf.get("isLimited"):
        source["limited"] = True
    return {key: value for key, value in source.items() if value not in (None, [])}


def sources_by_item(found_list, names):
    items = {}
    for found in found_list:
        source = classify(found, names)
        if source and source not in items.setdefault(found["item"], []):
            items[found["item"]].append(source)
    for item, sources in items.items():
        sources.sort(key=lambda s: (HOW_ORDER.index(s["how"]), s.get("side", ""), s.get("place", "")))
        del sources[MAX_SOURCES:]
    return {item: sources for item, sources in items.items() if sources}


def lua_key(key):
    """A table key: a plain name as it is, anything else (a number, "Mithril Deposit") in brackets."""
    if isinstance(key, str) and re.fullmatch(r"[A-Za-z_]\w*", key):
        return key
    return f"[{lua_value(key)}]"


def lua_value(value):
    if isinstance(value, bool):
        return "true" if value else "false"
    if isinstance(value, (int, float)):
        return str(value)
    if isinstance(value, str):
        return update_prices.lua_string(value)
    if isinstance(value, dict):
        return "{" + ",".join(f"{lua_key(key)}={lua_value(item)}" for key, item in value.items()) + "}"
    return "{" + ",".join(lua_value(item) for item in value) + "}"


CONVERSIONS = Path(__file__).with_name("conversions.json")
CRATE_FILLS = Path(__file__).with_name("crate_fills.json")
CRATE_TIERS = ("Apprentice", "Journeyman", "Expert", "Artisan")
# Crates of what is gathered pay half the Merchant's Favor of those of what is crafted.
GATHERED = ("Herbs", "Ore", "Textiles", "Curiosities")
DUMMY_EFFECT = "3"


def crates_of(fills, item_names, links, item_effects, spell_effects):
    """What fills each Waylaid Crate: {crate item: {"tier", "gathered", "fills": [[item, count],
    ...]}}. fills: crate name -> [[item name, count], ...], as crate_fills.json has them;
    item_names: item id -> name; links, item_effects, spell_effects: rows of the game's
    ItemXItemEffect, ItemEffect and SpellEffect. A crate's use is its Stock Crate spell, which
    lists one count for each way to fill it but not the item: the counts must match the list's,
    in order, or the list is out of date and this raises ValueError."""
    ids = {}
    for item, name in item_names.items():
        ids.setdefault(name, []).append(item)

    def item_named(name):
        found = ids.get(name, [])
        if len(found) != 1:
            raise ValueError(f"{len(found)} items are named {name!r}")
        return found[0]

    spell_of_effect = {int(row["ID"]): int(row["SpellID"]) for row in item_effects}
    spell_of_item = {int(row["ItemID"]): spell_of_effect.get(int(row["ItemEffectID"])) for row in links}
    counts = {}
    for row in spell_effects:
        if row["Effect"] == DUMMY_EFFECT:
            counts.setdefault(int(row["SpellID"]), []).append((int(row["EffectIndex"]), round(float(row["EffectBasePointsF"]))))
    crates = {}
    for name, options in fills.items():
        if name.startswith("_"):
            continue
        crate = item_named(name)
        listed = [count for _, count in sorted(counts.get(spell_of_item.get(crate), []))]
        if listed != [count for _, count in options]:
            raise ValueError(f"{name}: the game's Stock Crate counts are {listed}, crate_fills.json says "
                             f"{[count for _, count in options]}")
        kind = name.split()[-1]
        crates[crate] = {"tier": next(tier for tier in CRATE_TIERS if tier in name.split()),
                         "gathered": kind in GATHERED,
                         "fills": [[item_named(item), count] for item, count in options]}
    return crates


SALVAGE_EFFECT = "295"  # SpellEffect.Effect: turns an item into another, by ItemSalvage
# SkillLine -> the profession's key in the recipes.
PROFESSION_OF_SKILL = {171: "alchemy", 164: "blacksmithing", 185: "cooking", 333: "enchanting", 202: "engineering",
                       129: "first-aid", 356: "fishing", 182: "herbalism", 165: "leatherworking", 186: "mining",
                       393: "skinning", 197: "tailoring"}


def conversions_of(made, item_names, sparse, links, item_effects, spell_effects, salvage_loot):
    """Recipes that are an item's use on another, as rows of the recipes' own: [name, profession,
    product, made, [[item, count]], spell, skill, the item used]. made: item used -> {"makes",
    "uses", "count", "treasure"}, as conversions.json has them; item_names: item id -> name;
    sparse, links, item_effects, spell_effects, salvage_loot: rows of the game's ItemSparse,
    ItemXItemEffect, ItemEffect, SpellEffect and ItemSalvageLoot. The item's use is a spell
    with a salvage effect, whose ItemSalvageLoot rows are what it can be used on: one recipe
    for each, named for it too when there are several. The profession and skill are what the
    item asks of who uses it. What it gives the game names by a treasure only the server
    reads: when that is not the one the list was written for, this raises ValueError."""
    spell_of_effect = {int(row["ID"]): int(row["SpellID"]) for row in item_effects}
    spells_of_item = {}
    for row in links:
        spells_of_item.setdefault(int(row["ItemID"]), set()).add(spell_of_effect.get(int(row["ItemEffectID"])))
    salvage_of_spell = {int(row["SpellID"]): int(row["EffectMiscValue_0"]) for row in spell_effects
                        if row["Effect"] == SALVAGE_EFFECT}
    asks = {int(row["ID"]): (int(row["RequiredSkill"] or 0), int(row["RequiredSkillRank"] or 0)) for row in sparse}
    rows = []
    for used, fields in sorted((int(item), fields) for item, fields in made.items() if not item.startswith("_")):
        name = fields.get("name", used)
        spells = sorted(spell for spell in spells_of_item.get(used, ()) if spell in salvage_of_spell)
        if len(spells) != 1:
            raise ValueError(f"{name}: {len(spells)} of its uses turn an item into another")
        on = sorted((int(row["SalvagedItemID"]), int(row["ResultingTreasureID"])) for row in salvage_loot
                    if int(row["ItemSalvageID"]) == salvage_of_spell[spells[0]])
        treasures = sorted({treasure for _, treasure in on})
        if treasures != [fields["treasure"]]:
            raise ValueError(f"{name}: the game's treasures are {treasures}, conversions.json says "
                             f"{fields['treasure']}")
        skill, rank = asks.get(used, (0, 0))
        if skill not in PROFESSION_OF_SKILL:
            raise ValueError(f"{name}: asks no profession's skill")
        for item, _ in on:
            label = item_names[fields["makes"]] + (f" ({item_names[item]})" if len(on) > 1 else "")
            rows.append([label, PROFESSION_OF_SKILL[skill], fields["makes"], fields["count"],
                         [[item, fields["uses"]]], spells[0], rank, used])
    return rows


NO_DISENCHANT = 0x8000  # Flags_0 of ItemSparse
WEAPON, ARMOR = 2, 4
# The disenchant brackets the addon's table of results is written for (Disenchant.lua):
# (class, quality, lowest item level, highest), as the game's ItemDisenchantLoot has them.
BRACKETS = {(kind, 2, low, high) for kind in (WEAPON, ARMOR) for low, high in
            ((5, 15), (16, 20), (21, 25), (26, 30), (31, 35), (36, 40), (41, 45), (46, 50), (51, 55),
             (56, 60), (61, 99))}
BRACKETS |= {(kind, 3, low, high) for kind, _, low, high in BRACKETS}
BRACKETS |= {(kind, 4, low, high) for kind in (WEAPON, ARMOR) for low, high in
             ((40, 45), (46, 50), (51, 55), (56, 60), (61, 99))}


def no_disenchant_of(items, sparse, loot):
    """Gear of a disenchantable quality that the game's flags say cannot be disenchanted.
    The game's tables lack most old items, so this is what is known not to be, never a
    list of what is. Fails when the game's brackets are not the ones the addon knows."""
    brackets = {(int(r["Class"]), int(r["Quality"]), int(r["MinLevel"]), int(r["MaxLevel"])) for r in loot}
    if brackets != BRACKETS:
        raise ValueError(f"ItemDisenchantLoot changed: new {sorted(brackets - BRACKETS)}, "
                         f"gone {sorted(BRACKETS - brackets)}; update Disenchant.lua and BRACKETS")
    item_class = {int(r["ID"]): int(r["ClassID"]) for r in items}
    return sorted(int(row["ID"]) for row in sparse
                  if item_class.get(int(row["ID"])) in (WEAPON, ARMOR) and int(row["OverallQualityID"]) in (2, 3, 4)
                  and int(row["Flags_0"]) & NO_DISENCHANT)


CONSUMABLE = 0
# Spell effects and auras, as the game's SpellEffect numbers them.
APPLY_AURA, ENCHANT_ITEM, ENCHANT_ITEM_TEMPORARY, TRIGGER_SPELL = 6, 53, 54, 64
PERIODIC_TRIGGER, PERIODIC_TRIGGER_WITH_VALUE = 23, 227
MOD_STAT, MOD_DAMAGE_DONE, MOD_RESISTANCE, MOD_SKILL, MOD_REGEN, MOD_POWER_REGEN = 29, 13, 22, 30, 84, 85
MOD_INCREASE_ENERGY, MOD_ARMOR = 35, 674  # 674: Forever's armor aura ("Increases armor by $s1")
DEFENSE_SKILL, ALL_MAGIC, PHYSICAL, MANA = 95, 126, 1, 0
# What an aura adds, by the stat names of the game's ITEM_MOD_*_SHORT strings, which the
# Twink tab's weights use too; a misc value picks the stat or the school.
STAT_OF_MISC = {0: "STRENGTH", 1: "AGILITY", 2: "STAMINA", 3: "INTELLECT", 4: "SPIRIT"}
SCHOOL_OF_MASK = {2: "HOLY", 4: "FIRE", 8: "NATURE", 16: "FROST", 32: "SHADOW", 64: "ARCANE"}
STAT_OF_AURA = {34: "HEALTH", 52: "CRIT_MELEE_RATING", 54: "HIT_RATING", 55: "HIT_SPELL_RATING", 161: "HEALTH_REGEN",
                57: "CRIT_SPELL_RATING", 99: "ATTACK_POWER", 124: "RANGED_ATTACK_POWER", 135: "SPELL_HEALING_DONE",
                290: "CRIT_RATING"}
# SpellItemEnchantment: its effect kinds, and the stats of kind 5 by the game's item mod numbers.
ENCHANT_DAMAGE, ENCHANT_EQUIP_SPELL, ENCHANT_RESISTANCE, ENCHANT_STAT = 2, 3, 4, 5
STAT_OF_ITEM_MOD = {3: "AGILITY", 4: "STRENGTH", 5: "INTELLECT", 6: "SPIRIT", 7: "STAMINA",
                    12: "DEFENSE_SKILL_RATING", 13: "DODGE_RATING", 14: "PARRY_RATING", 31: "HIT_RATING",
                    32: "CRIT_RATING", 38: "ATTACK_POWER", 45: "SPELL_POWER",
                    41: "SPELL_HEALING_DONE", 42: "SPELL_DAMAGE_DONE", 84: "HOLY_DAMAGE_DONE",
                    85: "FIRE_DAMAGE_DONE", 86: "NATURE_DAMAGE_DONE", 87: "FROST_DAMAGE_DONE",
                    88: "SHADOW_DAMAGE_DONE", 89: "ARCANE_DAMAGE_DONE"}
# 41 and 42 as retail numbers them; 84 to 89 Forever's schools, told by the gear that has
# them in its ItemSparse (Shining Gloves holy, Inferno Robe fire, Stormcloth Boots nature,
# Azure Silk Vest frost, Shadow Hood shadow, Nether Force Wand arcane).
# Weapon subclasses, as SpellEquippedItems masks them: bows, guns, thrown, crossbows.
RANGED_MASK = (1 << 2) | (1 << 3) | (1 << 16) | (1 << 18)
# Eating and drinking: health or mana regained while seated, for at most this long; not a stat.
SEATED_SECONDS = 60


def spell_reader(spell_effects, spell_misc, durations, enchants, equipped):
    """What a spell gives, from the game's SpellEffect, SpellMisc, SpellDuration,
    SpellItemEnchantment and SpellEquippedItems: cast(found, spell, value, depth) adds it to
    found = {"stats": {...}}, as consumables_of describes."""
    effects_of = {}
    for row in spell_effects:
        effects_of.setdefault(int(row["SpellID"]), []).append(row)
    for rows in effects_of.values():
        rows.sort(key=lambda row: int(row["EffectIndex"]))
    length = {int(row["ID"]): int(row["Duration"]) for row in durations}
    seconds_of = {int(row["SpellID"]): length.get(int(row["DurationIndex"]), 0) // 1000 for row in spell_misc}
    enchant_of = {int(row["ID"]): row for row in enchants}
    mask_of = {int(row["SpellID"]): int(row["EquippedItemSubclass"]) for row in equipped
               if int(row["EquippedItemClass"]) == WEAPON}

    def add(found, key, amount):
        if amount > 0:
            found[key] = found.get(key, 0) + amount

    def aura(stats, kind, misc, amount):
        if kind == MOD_STAT:
            for stat in STAT_OF_MISC.values() if misc == -1 else [STAT_OF_MISC.get(misc)]:
                if stat:
                    add(stats, stat, amount)
        elif kind == MOD_DAMAGE_DONE and misc & ALL_MAGIC == ALL_MAGIC:
            add(stats, "SPELL_DAMAGE_DONE", amount)
        elif kind == MOD_DAMAGE_DONE and misc in SCHOOL_OF_MASK:
            add(stats, SCHOOL_OF_MASK[misc] + "_DAMAGE_DONE", amount)
        elif kind in (MOD_RESISTANCE, MOD_ARMOR) and misc == PHYSICAL:
            add(stats, "ARMOR", amount)
        elif kind == MOD_SKILL and misc == DEFENSE_SKILL:
            add(stats, "DEFENSE_SKILL_RATING", amount)
        elif kind == MOD_POWER_REGEN and misc == MANA:
            add(stats, "POWER_REGEN0", amount)
        elif kind == MOD_INCREASE_ENERGY and misc == MANA:
            add(stats, "MANA", amount)
        elif kind in STAT_OF_AURA:
            add(stats, STAT_OF_AURA[kind], amount)

    def enchant(found, spell, row):
        found["enchant"] = True
        for index in range(3):
            kind, points = int(row[f"Effect_{index}"]), int(row[f"EffectPointsMin_{index}"])
            arg = int(row[f"EffectArg_{index}"])
            if kind == ENCHANT_DAMAGE:
                mask = mask_of.get(spell, 0)
                add(found["stats"], "RANGED_DAMAGE" if mask and not mask & ~RANGED_MASK else "DAMAGE", points)
            elif kind == ENCHANT_EQUIP_SPELL:
                given = {"stats": {}}
                cast(given, arg, None, 1)
                for stat, amount in given["stats"].items():
                    add(found["stats"], stat, amount)
            elif kind == ENCHANT_RESISTANCE and arg == 0:
                add(found["stats"], "ARMOR", points)
            elif kind == ENCHANT_STAT and arg in STAT_OF_ITEM_MOD:
                add(found["stats"], STAT_OF_ITEM_MOD[arg], points)
        duration = int(row["Duration"])
        if duration:
            found["lasts"] = max(found.get("lasts", 0), duration)

    def cast(found, spell, value, depth):
        """Adds what a spell gives to found; value: the amount a trigger passed it."""
        lasts = seconds_of.get(spell, 0)
        for row in effects_of.get(spell, []):
            effect, kind = int(row["Effect"]), int(row["EffectAura"])
            points = round(float(row["EffectBasePointsF"]))
            misc, trigger = int(row["EffectMiscValue_0"]), int(row["EffectTriggerSpell"])
            if effect == APPLY_AURA and kind in (PERIODIC_TRIGGER, PERIODIC_TRIGGER_WITH_VALUE) and trigger:
                if depth < 3:
                    cast(found, trigger, points if kind == PERIODIC_TRIGGER_WITH_VALUE else None, depth + 1)
            elif effect == TRIGGER_SPELL and trigger:
                if depth < 3:
                    cast(found, trigger, None, depth + 1)
            elif effect == APPLY_AURA and kind in (MOD_REGEN, MOD_POWER_REGEN) and 0 < lasts <= SEATED_SECONDS:
                found["eat"] = True
            elif effect == APPLY_AURA:
                before = dict(found["stats"])
                aura(found["stats"], kind, misc, value if value is not None else points)
                if found["stats"] != before and lasts:
                    found["lasts"] = max(found.get("lasts", 0), lasts)
            elif effect in (ENCHANT_ITEM, ENCHANT_ITEM_TEMPORARY) and misc in enchant_of:
                enchant(found, spell, enchant_of[misc])

    return cast


def consumables_of(item_classes, links, item_effects, spell_effects, spell_misc, durations, enchants, equipped):
    """The stats each consumable adds, from the game's tables: {item: {"stats": {stat: amount},
    "lasts": seconds, "eat": True, "enchant": True}}, for those that add one. stats are named
    as the game's ITEM_MOD_*_SHORT strings are (ARMOR the armor, DAMAGE weapon damage a swing,
    RANGED_DAMAGE a ranged weapon's); lasts is how long they last, missing for an enchant that
    stays; eat marks what is eaten or drunk, seated, and enchant what enchants gear. What
    only restores health or mana adds none. item_classes: item -> (class,
    subclass), as Umbral Market has them; the rest rows of the game's ItemXItemEffect,
    ItemEffect, SpellEffect, SpellMisc, SpellDuration, SpellItemEnchantment and
    SpellEquippedItems. A well fed buff is the spell food triggers after eating, with its
    amount from the food when the trigger carries one ("gain $s2 Strength"); eating and
    drinking themselves are left out, as is whatever lowers a stat."""
    cast = spell_reader(spell_effects, spell_misc, durations, enchants, equipped)
    spell_of_effect = {int(row["ID"]): int(row["SpellID"]) for row in item_effects}
    given = {}
    for row in links:
        item = int(row["ItemID"])
        spell = spell_of_effect.get(int(row["ItemEffectID"]))
        if item_classes.get(item, (None,))[0] == CONSUMABLE and spell:
            cast(given.setdefault(item, {"stats": {}}), spell, None, 0)
    return {item: found for item, found in sorted(given.items()) if found["stats"]}


ENCHANTING = 333
# Where an enchant goes, by the inventory types SpellEquippedItems masks for armor (bit n:
# inventory type n), or the shield subclass; a weapon's mask with none of the one-handed
# subclasses (axe, mace, sword, fist weapon, dagger) is a two-hander's.
SLOT_OF_INV_TYPE = ((2, "Neck"), (5, "Chest"), (20, "Chest"), (8, "Feet"), (9, "Wrist"), (10, "Hands"),
                    (16, "Back"), (14, "Shield"), (23, "Off-hand"), (1, "Head"), (3, "Shoulder"), (6, "Waist"),
                    (7, "Legs"))
SHIELD_SUBCLASS = 6
ONE_HANDED = (1 << 0) | (1 << 4) | (1 << 7) | (1 << 13) | (1 << 15)


# The professions whose spells put a lasting enchantment on gear: Enchanting's enchants and
# Engineering's tinkers.
ENGINEERING = 202
ENCHANTING_LINES = {ENCHANTING: None, ENGINEERING: "Engineering"}


RANGED = (1 << 2) | (1 << 3) | (1 << 18)  # bows, guns, crossbows


def gear_slots(row):
    """The slots a SpellEquippedItems row lets a spell go on, in SLOT_OF_INV_TYPE's order:
    ["Wrist"], ["Chest", "Legs", "Feet", "Hands"] for an armor kit, or ["Other"]."""
    slots = []
    if row and int(row["EquippedItemClass"]) == WEAPON:
        subclasses = int(row["EquippedItemSubclass"])
        if subclasses & ONE_HANDED:
            slots = ["Weapon"]
        elif subclasses and not subclasses & ~RANGED:
            slots = ["Ranged"]
        else:
            slots = ["2H Weapon"]
    elif row and int(row["EquippedItemClass"]) == ARMOR:
        types = int(row["EquippedItemInvTypes"])
        for bit, name in SLOT_OF_INV_TYPE:
            if types & (1 << bit) and name not in slots:
                slots.append(name)
        if not slots and int(row["EquippedItemSubclass"]) & (1 << SHIELD_SUBCLASS):
            slots = ["Shield"]
    return slots or ["Other"]


def with_slots(entry, row):
    """Puts the slot (the first) and, when it goes on more than one, slots on an entry."""
    slots = gear_slots(row)
    entry["slot"] = slots[0]
    if len(slots) > 1:
        entry["slots"] = slots
    return entry


def enchantment_text(enchant, spell_names):
    """What SpellItemEnchantment calls an enchantment: "+$k1 Fire Resistance" with the points
    of its first effect; "$@spelldesc1225951" (a tinker's) as the name of the spell it names."""
    text = enchant.get("Name_lang") or ""
    named = re.fullmatch(r"\$@spelldesc(\d+)", text)
    if named:
        return re.sub(r"^Tinker: ", "", spell_names.get(int(named.group(1)), ""))
    return re.sub(r"\$k([123])", lambda m: str(abs(int(enchant.get(f"EffectPointsMin_{int(m.group(1)) - 1}") or 0))),
                  text)


def enchants_of(abilities, spell_reagents, spell_effects, spell_misc, durations, enchants, equipped, spell_names):
    """Every lasting enchantment a profession puts on gear, by spell: Enchanting's enchants and
    Engineering's tinkers. {spell: {"text": what the game's SpellItemEnchantment calls it ("+3
    Stamina", "Crusader"), "stats": {...}, "slot": "Wrist" (and "slots", every one, when it goes
    on more than one), "reagents": [[item, count], ...],
    "level": the enchantment's least level, when it has one, "by": "Engineering" for a
    tinker}}, from the game's SkillLineAbility, SpellReagents, SpellItemEnchantment and
    SpellEquippedItems; the stats read as consumables_of reads an enchant's, none for a proc
    (Crusader) or a resistance. The slot is "Other" when the spell names no gear it goes on.
    spell_names: spell -> name, the game's SpellName."""
    cast = spell_reader(spell_effects, spell_misc, durations, enchants, equipped)
    by_spell = {int(r["SpellID"]): int(r["EffectMiscValue_0"]) for r in spell_effects
                if int(r["Effect"]) == ENCHANT_ITEM}
    enchant_rows = {int(r["ID"]): r for r in enchants}
    equipped_of = {int(r["SpellID"]): r for r in equipped}
    reagents_of = {int(r["SpellID"]): r for r in spell_reagents}
    found = {}
    for ability in abilities:
        spell, line = int(ability["Spell"]), int(ability["SkillLine"])
        if line not in ENCHANTING_LINES or spell not in by_spell:
            continue
        given = {"stats": {}}
        cast(given, spell, None, 0)
        reagent_row = reagents_of.get(spell, {})
        reagents = [[int(reagent_row[f"Reagent_{i}"]), int(reagent_row[f"ReagentCount_{i}"])] for i in range(8)
                    if int(reagent_row.get(f"Reagent_{i}") or 0) > 0]
        enchant = enchant_rows.get(by_spell[spell], {})
        entry = with_slots({"text": enchantment_text(enchant, spell_names), "stats": given["stats"]},
                           equipped_of.get(spell))
        entry["reagents"] = reagents
        if int(enchant.get("MinLevel") or 0):
            entry["level"] = int(enchant["MinLevel"])
        if ENCHANTING_LINES[line]:
            entry["by"] = ENCHANTING_LINES[line]
        found[spell] = entry
    return dict(sorted(found.items()))


# What the items that teach an enchant or a tinker are called before the spell's name.
TEACHER_PREFIX = {ENCHANTING: "Formula: ", ENGINEERING: "Schematic: "}


def enchant_learning(abilities, enchants, spell_names, learned, item_names):
    """How each enchant is learned and levels its profession, for the Advance page, by spell:
    {"name": the spell's, "yellow", "grey": the skill it turns yellow and grey at
    (SkillLineAbility's TrivialSkillLineRankLow and High), "starter": the skill it comes with the
    profession at (AcquireMethod 1), else "learnAt": AllTheThings' level (learned, by spell),
    "taughtBy": the items teaching it, told by name ("Formula: Enchant Weapon - Crusader", among
    item_names: the auction house's)}. Umbral Market's recipes hold only what makes an item."""
    teachers = {}
    for item, name in item_names.items():
        teachers.setdefault(name, []).append(item)
    found = {}
    for ability in abilities:
        spell, line = int(ability["Spell"]), int(ability["SkillLine"])
        if spell not in enchants or line not in TEACHER_PREFIX:
            continue
        name = spell_names.get(spell)
        entry = {"name": name, "yellow": int(ability["TrivialSkillLineRankLow"]),
                 "grey": int(ability["TrivialSkillLineRankHigh"])}
        if ability["AcquireMethod"] == "1":
            entry["starter"] = int(ability["MinSkillLineRank"])
        elif spell in learned:
            entry["learnAt"] = learned[spell]
        taught_by = sorted(teachers.get(TEACHER_PREFIX[line] + (name or ""), []))
        if taught_by:
            entry["taughtBy"] = taught_by
        found[spell] = entry
    return found


def enhancements_of(item_classes, links, item_effects, spell_effects, spell_misc, durations, enchants, equipped,
                    spell_names):
    """The items that put a lasting enchantment on gear, by item: armor kits, scopes, shield
    spikes, spurs. {item: {"text", "stats", "slot", "level"?}} as enchants_of has them. Only
    a consumable the auction house knows (item_classes, as Umbral Market has them), since
    the rest are bound (arcanums, idols, signets) or the game's tests."""
    cast = spell_reader(spell_effects, spell_misc, durations, enchants, equipped)
    by_spell = {int(r["SpellID"]): int(r["EffectMiscValue_0"]) for r in spell_effects
                if int(r["Effect"]) == ENCHANT_ITEM}
    spell_of_effect = {int(row["ID"]): int(row["SpellID"]) for row in item_effects}
    enchant_rows = {int(r["ID"]): r for r in enchants}
    equipped_of = {int(r["SpellID"]): r for r in equipped}
    found = {}
    for row in links:
        item = int(row["ItemID"])
        spell = spell_of_effect.get(int(row["ItemEffectID"]))
        if item_classes.get(item, (None,))[0] != CONSUMABLE or spell not in by_spell:
            continue
        given = {"stats": {}}
        cast(given, spell, None, 0)
        enchant = enchant_rows.get(by_spell[spell], {})
        entry = with_slots({"text": enchantment_text(enchant, spell_names), "stats": given["stats"]},
                           equipped_of.get(spell))
        if int(enchant.get("MinLevel") or 0):
            entry["level"] = int(enchant["MinLevel"])
        found[item] = entry
    return dict(sorted(found.items()))


CLASSIC_DB_REPO = "cmangos/classic-db"
CLASSIC_DB_HOME = f"https://github.com/{CLASSIC_DB_REPO}"
CHEST = 3          # gameobject type of herb and ore nodes, as of chests
NORMAL = 0         # creature rank: not elite, nor rare, nor a boss
NEAR_NODE = 150    # yards: the creatures this close to a node give its level
FOUND_BANDS = (1, 20, 30, 40, 50, 60)


def fetch_classic_db(cache_dir):
    """cmangos' classic-db world database at its newest commit, as SQL text; returns (text, commit)."""
    commit = json.loads(download(f"https://api.github.com/repos/{CLASSIC_DB_REPO}/commits/master"))["sha"]
    listing = json.loads(download(f"https://api.github.com/repos/{CLASSIC_DB_REPO}/contents/Full_DB?ref={commit}"))
    name = next(entry["name"] for entry in listing if entry["name"].endswith(".sql.gz"))
    path = cached(cache_dir / "classicdb" / commit / name,
                  f"https://raw.githubusercontent.com/{CLASSIC_DB_REPO}/{commit}/Full_DB/{name}")
    return gzip.decompress(path.read_bytes()).decode("utf-8", "replace"), commit


SQL_VALUE = re.compile(r"'((?:[^'\\]|\\.)*)'|([^,]+)")
SQL_ESCAPE = re.compile(r"\\(.)")
SQL_TUPLE = re.compile(r"\(((?:'(?:[^'\\]|\\.)*'|[^()'])*)\)")


def sql_rows(dump, table):
    """The rows of one table of a MySQL dump, as column -> text. Read as text only: the dump
    is a download, never run."""
    body = re.search(r"CREATE TABLE `%s` \((.*?)\n\)" % table, dump, re.S)
    if not body:
        return
    columns = re.findall(r"^\s*`(\w+)`", body.group(1), re.M)
    for insert in re.finditer(r"INSERT INTO `%s` VALUES (.*?);\n" % table, dump, re.S):
        for row in SQL_TUPLE.finditer(insert.group(1)):
            # A quoted value drops its escapes: "Arthas\\' Tears" is the node the game names Arthas' Tears.
            values = [SQL_ESCAPE.sub(r"\1", quoted) if quoted or bare is None else bare.strip()
                      for quoted, bare in SQL_VALUE.findall(row.group(1))]
            yield dict(zip(columns, values))


def found_band(level):
    """The band a level falls in, by its lowest level: 1 below 20, then 20 to 60 by tens."""
    return max(band for band in FOUND_BANDS if band <= max(level, 1))


def loot_tables(dump, table):
    """A loot table of the dump: entry -> [(item, chance, group, min count or -reference, max count)].
    Rows asking a condition (a quest, an event) are left out: they are not what is found."""
    found = {}
    for row in sql_rows(dump, table):
        if int(row.get("condition_id") or 0):
            continue
        found.setdefault(int(row["entry"]), []).append(
            (int(row["item"]), float(row["ChanceOrQuestChance"]), int(row["groupid"]), int(row["mincountOrRef"]),
             int(row.get("maxcount") or 1)))
    return found


def expected_loot(entries, references, out, wanted=None, counts=False, scale=1.0, depth=0):
    """Adds each item's expected number of drops from one loot (or, with counts, of units) to out.
    A chance of 0 in a group shares what the group's set chances leave; a negative count is
    another table; a negative chance is only while on a quest."""
    groups = {}
    for entry in entries:
        groups.setdefault(entry[2], []).append(entry)
    for group, members in groups.items():
        set_chance = sum(chance for _, chance, _, _, _ in members if chance > 0)
        unset = sum(1 for _, chance, _, _, _ in members if chance == 0)
        for item, chance, _, count, most in members:
            if chance < 0:
                continue
            share = chance if chance > 0 else (max(0.0, 100 - set_chance) / unset if group else 100)
            if count < 0:
                if depth < 3:
                    expected_loot(references.get(-count, []), references, out, wanted, counts,
                                  scale * share / 100, depth + 1)
            elif wanted is None or item in wanted:
                units = (count + max(most, count)) / 2 if counts else 1
                out[item] = out.get(item, 0) + scale * share / 100 * units


def found_levels(dump, wanted):
    """The band of levels each item of `wanted` is mostly found at: {item: 1, 20, ..., 60}.
    From the classic world database: the creatures that drop or are skinned for it, at their
    level, and the herb and ore nodes and chests that hold it, at the level of the plain
    creatures around them; each counted by its spawns and its chance of giving the item.
    The level is the middle one of all that; an item none of them gives is left out."""
    references = loot_tables(dump, "reference_loot_template")
    weights = {}

    def add(table, loot_id, level, times):
        got = {}
        expected_loot(table.get(loot_id, []), references, got, wanted)
        for item, expected in got.items():
            by_level = weights.setdefault(item, {})
            by_level[level] = by_level.get(level, 0) + expected * times

    templates = {int(row["Entry"]): row for row in sql_rows(dump, "creature_template")}
    spawns, plain = {}, {}
    for row in sql_rows(dump, "creature"):
        creature = int(row["id"])
        spawns[creature] = spawns.get(creature, 0) + 1
        template = templates.get(creature)
        if template and int(template["Rank"]) == NORMAL:
            x, y = float(row["position_x"]), float(row["position_y"])
            level = (int(template["MinLevel"]) + int(template["MaxLevel"])) / 2
            plain.setdefault((int(row["map"]), int(x // NEAR_NODE), int(y // NEAR_NODE)), []).append((x, y, level))
    drops, skins = loot_tables(dump, "creature_loot_template"), loot_tables(dump, "skinning_loot_template")
    for creature, times in spawns.items():
        template = templates.get(creature)
        if template:
            level = (int(template["MinLevel"]) + int(template["MaxLevel"])) / 2
            add(drops, int(template["LootId"]), level, times)
            add(skins, int(template["SkinningLootId"]), level, times)

    def level_near(place, x, y):
        levels = sorted(level for dx in (-1, 0, 1) for dy in (-1, 0, 1)
                        for cx, cy, level in plain.get((place, int(x // NEAR_NODE) + dx, int(y // NEAR_NODE) + dy), [])
                        if (cx - x) ** 2 + (cy - y) ** 2 <= NEAR_NODE ** 2)
        return levels[len(levels) // 2] if levels else None

    nodes = loot_tables(dump, "gameobject_loot_template")
    loot_of = {int(row["entry"]): int(row["data1"]) for row in sql_rows(dump, "gameobject_template")
               if int(row["type"]) == CHEST and int(row["data1"])}
    for row in sql_rows(dump, "gameobject"):
        loot_id = loot_of.get(int(row["id"]))
        level = loot_id and level_near(int(row["map"]), float(row["position_x"]), float(row["position_y"]))
        if level:
            add(nodes, loot_id, level, 1)

    found = {}
    for item, by_level in weights.items():
        total, so_far = sum(by_level.values()), 0
        for level in sorted(by_level):
            so_far += by_level[level]
            if so_far >= total / 2:
                found[item] = found_band(level)
                break
    return dict(sorted(found.items()))


GATHER_LOCKS = {2: "herb", 3: "ore"}  # the game's Lock types a gatherer's skill opens
CONTINENTS = (0, 1)  # Eastern Kingdoms and Kalimdor: the world maps zones are drawn on
CELL = 25            # per mille of a zone's map: the cells nodes are summed in, about 80 yards
RESPAWN = 300        # seconds: most nodes are up again this long after they are taken
CROWD = 30           # yards: the foes this close to a node are in a gatherer's way
NEAR_FOE = 100       # yards: the foes this close to a node are the ones a gatherer meets
NEIGHBOUR = 300      # yards: a node with no zone of its own takes that of the nearest within this
WALK = (60, 40)      # cells across and down a zone's map in which where one can go is marked
CRITTER = 8          # creature type: rabbits and the like, at level 1 everywhere
CONTINENT_MAPS = {0: "Eastern Kingdoms", 1: "Kalimdor"}


def skin_skill(level):
    """The skinning skill a creature of a level asks, as classic has it."""
    return 1 if level <= 10 else (level - 10) * 10 if level <= 20 else level * 5


class Zones:
    """Where a world position is: the zones of the game's map table, by the rectangles its
    UiMapAssignment draws them in. Rectangles overlap at the borders; there the one whose
    middle is nearest, relative to its size, is taken."""

    def __init__(self, ui_maps, assignments):
        self.names = {int(r["ID"]): r["Name_lang"] for r in ui_maps if int(r["Type"]) == 3}
        self.rects, self.by_area = {}, {}
        for r in assignments:
            ui_map = int(r["UiMapID"])
            if ui_map in self.names and int(r["MapID"]) in CONTINENTS:
                self.rects[ui_map] = (int(r["MapID"]), float(r["Region_0"]), float(r["Region_1"]),
                                      float(r["Region_3"]), float(r["Region_4"]))
                self.by_area[int(r["AreaID"])] = ui_map
        self.by_name = {}
        for ui_map in self.rects:
            self.by_name.setdefault(re.sub(r"[^a-z]", "", self.names[ui_map].lower()), ui_map)

    def containing(self, place, x, y):
        return [ui_map for ui_map, (m, x0, y0, x1, y1) in self.rects.items()
                if m == place and x0 <= x <= x1 and y0 <= y <= y1]

    def nearest_middle(self, place, x, y):
        def off(ui_map):
            _, x0, y0, x1, y1 = self.rects[ui_map]
            return max(abs(x - (x0 + x1) / 2) / (x1 - x0), abs(y - (y0 + y1) / 2) / (y1 - y0))
        inside = self.containing(place, x, y)
        return min(inside, key=off) if inside else None

    def named(self, texts, place, x, y):
        """The zone a pool's description names, misspelt or not ("Stranglehorn Vale"), among
        those whose rectangle holds the position."""
        inside = {re.sub(r"[^a-z]", "", self.names[z].lower()): z for z in self.containing(place, x, y)}
        for text in texts:
            for part in (text or "").split(" - "):
                key = re.sub(r"[^a-z]", "", part.lower())
                if key in inside:
                    return inside[key]
                close = difflib.get_close_matches(key, list(inside), n=1, cutoff=0.85)
                if close:
                    return inside[close[0]]
        return None

    def map_point(self, ui_map, x, y):
        """A world position on a zone's map, per mille across and down: west is +y, north +x."""
        _, x0, y0, x1, y1 = self.rects[ui_map]
        return round((y1 - y) / (y1 - y0) * 1000), round((x1 - x) / (x1 - x0) * 1000)

    def size(self, ui_map):
        """Yards across and down the zone's map."""
        _, x0, y0, x1, y1 = self.rects[ui_map]
        return round(y1 - y0), round(x1 - x0)


def foes_of(dump):
    """The world's foes, (map, x, y, level) each: the creatures that drop loot, critters and
    those with a service (vendors, guards' masters) left out."""
    foes = {int(r["Entry"]): (int(r["MinLevel"]) + int(r["MaxLevel"])) // 2
            for r in sql_rows(dump, "creature_template")
            if int(r["LootId"]) and int(r["CreatureType"]) != CRITTER and not int(r["NpcFlags"])}
    return [(int(r["map"]), float(r["position_x"]), float(r["position_y"]), foes[int(r["id"])])
            for r in sql_rows(dump, "creature") if foes.get(int(r["id"])) and int(r["map"]) in CONTINENTS]


class FoesNear:
    """The level of the foes round a spot: the 90th percentile of those within NEAR_FOE yards,
    0 with none."""

    def __init__(self, foes):
        self.cells = {}
        for place, x, y, level in foes:
            self.cells.setdefault((place, int(x // NEAR_FOE), int(y // NEAR_FOE)), []).append((x, y, level))

    def level(self, place, x, y):
        found = sorted(level for dx in (-1, 0, 1) for dy in (-1, 0, 1)
                       for fx, fy, level in self.cells.get((place, int(x // NEAR_FOE) + dx, int(y // NEAR_FOE) + dy), [])
                       if (fx - x) ** 2 + (fy - y) ** 2 <= NEAR_FOE ** 2)
        return found[len(found) * 9 // 10] if found else 0

    def crowd(self, place, x, y):
        """How many foes stand within CROWD yards of a spot."""
        return sum(1 for dx in (-1, 0, 1) for dy in (-1, 0, 1)
                   for fx, fy, _ in self.cells.get((place, int(x // NEAR_FOE) + dx, int(y // NEAR_FOE) + dy), [])
                   if (fx - x) ** 2 + (fy - y) ** 2 <= CROWD ** 2)


def zone_levels(foes, near):
    """The levels of each zone's foes: their 10th and 90th percentile."""
    levels = {}
    for place, x, y, level in foes:
        zone = near(place, x, y)
        if zone:
            levels.setdefault(zone, []).append(level)
    out = {}
    for zone, found in levels.items():
        found.sort()
        out[zone] = [found[len(found) // 10], found[len(found) * 9 // 10]]
    return out


def map_overlays(art_of_map, overlays, tiles):
    """Every overlay a zone's map has, explored or not, as the game's WorldMapOverlay tables
    give them: [[offset x, offset y, width, height, file ids row by row]]."""
    files = {}
    for r in tiles:
        if int(r["LayerIndex"]) == 0:
            files.setdefault(int(r["WorldMapOverlayID"]), []).append(
                (int(r["RowIndex"]), int(r["ColIndex"]), int(r["FileDataID"])))
    by_art = {}
    for r in overlays:
        overlay = int(r["ID"])
        if overlay in files:
            by_art.setdefault(int(r["UiMapArtID"]), []).append([
                int(r["OffsetX"]), int(r["OffsetY"]), int(r["TextureWidth"]), int(r["TextureHeight"]),
                [file for _, _, file in sorted(files[overlay])]])
    out = {}
    for ui_map, art in art_of_map.items():
        if art in by_art:
            out[ui_map] = sorted(by_art[art])
    return out


# item_template.bonding of what can go on the auction house: none, on equip, on use.
TRADEABLE = {0, 2, 3}
# AllTheThings' r of a quest only one side may take, and classic-db's RequiredRaces.
ATT_SIDE = {1: "H", 2: "A"}
RACES_SIDE = {77: "A", 178: "H"}
# AllTheThings' u of what was never in the game, or is gone from it.
ATT_GONE = {1, 2}
REPEATABLE = 1  # quest_template.SpecialFlags
CHAIN_MOST = 12
# item_template.class: weapons and armor.
GEAR_CLASSES = {2, 4}


def box_rolls(entries, references, sellable, vendored, scale=1.0, depth=0):
    """What opening a box rolls, from its loot table: [[[item, chance, units], ...], ...],
    each roll giving one of its outcomes at most, the rolls apart from each other. An entry
    of no group is a roll of its own; a group gives one of its members (a chance of 0 shares
    what the set chances leave). A reference is read as the rolls of its table, each at the
    reference's chance, as often as it is read (maxcount): what it gives together is taken
    as apart. Only what `sellable` knows (items that can go on the auction house) is kept,
    and gear, bound or not, with what a vendor pays for it (`vendored`) as a fourth value."""
    groups = {}
    for entry in entries:
        groups.setdefault(entry[2], []).append(entry)
    rolls = []
    for group, members in groups.items():
        set_chance = sum(chance for _, chance, _, _, _ in members if chance > 0)
        unset = sum(1 for _, chance, _, _, _ in members if chance == 0)
        outcomes = []
        for item, chance, _, count, most in members:
            if chance < 0:
                continue
            share = chance if chance > 0 else (max(0.0, 100 - set_chance) / unset if group else 100)
            odds = scale * share / 100
            if count < 0:
                if depth < 3:
                    rolls += box_rolls(references.get(-count, []), references, sellable, vendored, odds, depth + 1) * max(most, 1)
            elif (vendored[item] > 0 if item in vendored else item in sellable) and odds >= 0.0005:
                outcomes.append([item, round(odds, 4), round((count + max(most, count)) / 2, 2)]
                                + ([vendored[item]] if item in vendored else []))
        if group:
            rolls += [outcomes] if outcomes else []
        else:
            rolls += [[outcome] for outcome in outcomes]
    return rolls


def gambles_of(dump, again):
    """The turn-ins that are a gamble: a quest that can be done again, takes items the
    auction house sells and gives a box of this and that. {
      bets = {quest: {name, box, cost = [[item, count]], side (A or H when only one may),
              npc (who takes it), at = [map, x, y] (percent across and down), level,
              after = [quests to do first, the earliest first]}},
      boxes = {box: its rolls (box_rolls), of what the auction house takes, and of gear},
      quests = {quest: title} of the quests named in after }.
    Which turn-ins Forever has, what they take, where and after which quests is
    AllTheThings' (again: extract's fourth); what a box holds and how often is classic-db's
    item_loot_template, and the titles are its quest_template's. A turn-in asking for
    anything bound, or whose box holds nothing that can be sold, is left out; of several
    alike (the same cost, box and side) the first is kept."""
    items = list(sql_rows(dump, "item_template"))
    sellable = {int(r["entry"]) for r in items if int(r["bonding"]) in TRADEABLE}
    # Gear goes to a vendor, not the auction house (the user, 2026-12-18): it seldom sells there.
    vendored = {int(r["entry"]): int(r["SellPrice"]) for r in items if int(r["class"]) in GEAR_CLASSES}
    quests = {int(r["entry"]): r for r in sql_rows(dump, "quest_template")}
    loot = loot_tables(dump, "item_loot_template")
    references = loot_tables(dump, "reference_loot_template")
    after = {int(quest): sources for quest, sources in again["after"].items()}

    def chain(quest):
        before = []
        while after.get(quest) and len(before) < CHAIN_MOST and after[quest][0] not in before:
            quest = after[quest][0]
            before.insert(0, quest)
        return before

    bets, boxes, seen = {}, {}, set()
    for turnin in sorted(again["turnins"], key=lambda t: t["turnin"]):
        quest, classic = turnin["turnin"], quests.get(turnin["turnin"])
        if turnin.get("u") in ATT_GONE or (classic and not int(classic["SpecialFlags"]) & REPEATABLE):
            continue
        # Gold or a currency among what it takes is no item to buy: left out with the turn-in.
        cost = [[part[1], part[2]] for part in turnin["cost"] if part[0] == "i" and len(part) == 3]
        if len(cost) != len(turnin["cost"]):
            continue
        given = list(turnin.get("rewards") or [])
        if classic:
            asked = [[int(classic[f"ReqItemId{n}"]), int(classic[f"ReqItemCount{n}"])] for n in range(1, 5)]
            cost = [pair for pair in asked if pair[0]] or cost
            given += [int(classic[f"RewItemId{n}"]) for n in range(1, 5)]
        box = next((item for item in given if item in loot), None)
        if not box or not cost or any(item not in sellable for item, _ in cost):
            continue
        rolls = boxes.get(box) or box_rolls(loot[box], references, sellable, vendored)
        side = ATT_SIDE.get(turnin.get("r")) or (classic and RACES_SIDE.get(int(classic["RequiredRaces"]))) or None
        alike = (tuple(map(tuple, cost)), box, side)
        if not rolls or alike in seen:
            continue
        seen.add(alike)
        boxes[box] = rolls
        bet = {"name": classic["Title"] if classic else None, "box": box, "cost": cost, "side": side,
               "npc": (turnin.get("qgs") or [None])[0], "at": turnin.get("at"), "level": turnin.get("lvl"),
               "after": chain(quest) or None}
        bets[quest] = {key: value for key, value in bet.items() if value is not None}
    named = {before for bet in bets.values() for before in bet.get("after", [])}
    return {"bets": bets, "boxes": boxes,
            "quests": {quest: quests[quest]["Title"] for quest in sorted(named) if quest in quests}}


# Forever's hotfix of 2026-12-17: "The average number of herbs harvested per node has been
# increased by 100%", but for "scarce resources or special resources that are specific to a
# zone or quest", and the high-level herbs "have a 1-3% chance to also contain 1 bonus Black
# Lotus": 2% here, the middle. Whether a Black Lotus's own flower doubles the notes do not
# say, so it does not; Serpentbloom is a quest's. Demonsage and Marefoil are not in classic's world.
HERB_YIELD = 2
BLACK_LOTUS, BONUS_LOTUS = 13468, 0.02
UNDOUBLED_HERBS = {"Black Lotus", "Serpentbloom"}
LOTUS_HERBS = {"Gromsblood", "Golden Sansam", "Dreamfoil", "Mountain Silversage", "Plaguebloom", "Icecap", "Black Lotus"}


def forever_herbs(nodes):
    """Puts Forever's herb yields over the classic world's, in place: a herb node gives twice
    its own herb (the item it gives most of; what else it holds, a Swiftthistle, is as it
    was), named in `doubled` so what was gathered before the change can be counted as now,
    and a high-level one a Black Lotus now and then."""
    for name, node in nodes.items():
        if node["kind"] != "herb":
            continue
        loot = {item: units for item, units in node["loot"]}
        if name not in UNDOUBLED_HERBS:
            herb = node["loot"][0][0]
            loot[herb] *= HERB_YIELD
            node["doubled"] = herb
        if name in LOTUS_HERBS:
            loot[BLACK_LOTUS] = loot.get(BLACK_LOTUS, 0) + BONUS_LOTUS
        node["loot"] = [[item, round(units, 4)] for item, units in sorted(loot.items(), key=lambda kv: -kv[1])]


def gathering_of(dump, ui_maps, assignments, areas, locks, terrains, art=None, achievements=()):
    """Where herbs, ore, fish and skins are, from the classic world database: {
      nodes = {name: {kind, skill, loot = [[item, units a visit]], respawn (seconds, when not 300),
               doubled (the herb Forever doubled, forever_herbs)}},
      places = {ui map: {size = [w, h], herb|ore = {node name: "x,y,n;..."},
                fish = {skill, loot}, skin = [[skill, spawns, loot]], levels = [low, high],
                caves = {herb|ore: nodes up under the ground, a hundredfold},
                walk = where one can go (terrain.walk_grid), icon = its Explore achievement's
                file id, overlays = [[x, y, w, h, files]]}} }.
    terrains is the game's ground by continent (terrain.Terrain): a node under it is in a
    cave, counted in caves and left out of the cells.
    A node's spawns count by how many of its pool are up at once, in cells of its zone's map
    (x, y the cell's middle per mille, n nodes up there a hundredfold, then the level of the
    foes round its nodes, the highest of them, and how many foes stand within CROWD yards of a
    node there, tenfold; then, for nodes of a pool, the pool and how many of it are up in all,
    a hundredfold: a node taken comes back anywhere in its pool). A vein mined three
    times counts three loots. Fish are a cast's catch, the zone's and, as spots, that of each
    area of it with a catch of its own ([area, x, y, skill, loot]); skins one creature's."""
    zones = Zones(ui_maps, assignments)
    lock_skill = {}
    for r in locks:
        for n in range(8):
            # wago.tools names the column _Index, as Index is a word of SQL's.
            index = int(r.get(f"Index_{n}", r.get(f"_Index_{n}")))
            if int(r[f"Type_{n}"]) == 2 and index in GATHER_LOCKS:
                lock_skill[int(r["ID"])] = (GATHER_LOCKS[index], int(r[f"Skill_{n}"]))
    references = loot_tables(dump, "reference_loot_template")

    def per_loot(table, loot_id, scale=1.0):
        got = {}
        expected_loot(table.get(loot_id, []), references, got, counts=True, scale=scale)
        return [[item, round(units, 4)] for item, units in sorted(got.items(), key=lambda kv: -kv[1]) if units >= 0.001]

    node_loot = loot_tables(dump, "gameobject_loot_template")
    templates, nodes = {}, {}
    for r in sql_rows(dump, "gameobject_template"):
        gate = lock_skill.get(int(r["data0"])) if int(r["type"]) == CHEST else None
        if gate and int(r["data1"]):
            uses = (int(r["data4"] or 0) + int(r["data5"] or 0)) / 2 or 1
            loot = per_loot(node_loot, int(r["data1"]), uses)
            if loot:
                templates[int(r["entry"])] = r["name"]
                nodes.setdefault(r["name"], {"kind": gate[0], "skill": gate[1], "loot": loot})

    pool_limit = {int(r["entry"]): int(r["max_limit"]) for r in sql_rows(dump, "pool_template")}
    pool_text = {int(r["entry"]): r["description"] for r in sql_rows(dump, "pool_template")}
    member = {int(r["guid"]): (int(r["pool_entry"]), r["description"], float(r["chance"] or 0))
              for r in sql_rows(dump, "pool_gameobject")}
    mother = {int(r["pool_id"]): (int(r["mother_pool"]), float(r["chance"] or 0)) for r in sql_rows(dump, "pool_pool")}
    # Each pool's members' chances: a spot of a few kinds of node rolls among them (Icecap
    # mostly, Black Lotus at a few percent); chance 0 shares what the set chances leave.
    chances = {}
    for pool, _, chance in member.values():
        chances.setdefault(pool, []).append(chance)
    # A pool may hold every spawn of a kind of node, by its template, instead.
    by_template = {int(r["id"]): (int(r["pool_entry"]), r["description"], float(r["chance"] or 0))
                   for r in sql_rows(dump, "pool_gameobject_template")}
    template_spawns = {}
    for r in sql_rows(dump, "gameobject"):
        if int(r["id"]) in by_template:
            template_spawns[int(r["id"])] = template_spawns.get(int(r["id"]), 0) + 1
    for template, count in template_spawns.items():
        pool, _, chance = by_template[template]
        chances.setdefault(pool, []).extend([chance] * count)
    for pool, (parent, chance) in mother.items():
        chances.setdefault(parent, []).append(chance)

    def share_up(pool, chance):
        """How much of the time one member of a pool is up: the pool's limit of members up
        at once, each by its chance."""
        members = chances.get(pool, [])
        if not members:
            return 1.0
        limit = pool_limit.get(pool) or len(members)
        set_chance = sum(c for c in members if c > 0)
        unset = sum(1 for c in members if c == 0)
        each = chance / 100 if chance > 0 else (max(0.0, 100 - set_chance) / 100 / unset if unset else 0)
        return min(1.0, limit * each)

    spawns, labelled, respawns, pool_up = [], {}, {}, {}
    for r in sql_rows(dump, "gameobject"):
        name, place = templates.get(int(r["id"])), int(r["map"])
        if not name or place not in CONTINENTS:
            continue
        respawns.setdefault(name, []).append(int(r["spawntimesecsmin"] or RESPAWN))
        x, y, guid = float(r["position_x"]), float(r["position_y"]), int(r["guid"])
        cave = terrains[place].in_cave(x, y, float(r["position_z"]))
        up, texts, top = 1.0, [], 0
        pooled = member.get(guid) or by_template.get(int(r["id"]))
        if pooled:
            pool, text, chance = pooled
            up = share_up(pool, chance)
            parent = mother.get(pool)
            if parent:
                up *= share_up(parent[0], parent[1])
            texts = [text, pool_text.get(pool), pool_text.get(parent and parent[0])]
            # What is taken comes back anywhere in its pool, the outermost one: caves and all.
            top = parent[0] if parent else pool
            pool_up[top] = pool_up.get(top, 0.0) + up
        zone = zones.named(texts, place, x, y)
        spawns.append([name, place, x, y, up, zone, cave, top])
        if zone:
            labelled.setdefault((place, int(x // NEIGHBOUR), int(y // NEIGHBOUR)), []).append((x, y, zone))

    def near(place, x, y):
        best = None
        for dx in (-1, 0, 1):
            for dy in (-1, 0, 1):
                for lx, ly, zone in labelled.get((place, int(x // NEIGHBOUR) + dx, int(y // NEIGHBOUR) + dy), []):
                    d = (lx - x) ** 2 + (ly - y) ** 2
                    if d <= NEIGHBOUR ** 2 and (best is None or d < best[0]):
                        best = (d, zone)
        return best[1] if best else zones.nearest_middle(place, x, y)

    foes = foes_of(dump)
    foes_near = FoesNear(foes)
    places, cells, caves = {}, {}, {}
    for name, place, x, y, up, zone, cave, top in spawns:
        zone = zone or near(place, x, y)
        if not zone:
            continue
        if cave:
            caves[(zone, nodes[name]["kind"])] = caves.get((zone, nodes[name]["kind"]), 0) + up
            continue
        mx, my = zones.map_point(zone, x, y)
        key = (zone, nodes[name]["kind"], name, mx // CELL, my // CELL, top)
        cell = cells.setdefault(key, [0.0, 0.0, 0.0, 0, 0.0])
        cell[0], cell[1], cell[2] = cell[0] + mx * up, cell[1] + my * up, cell[2] + up
        cell[3] = max(cell[3], foes_near.level(place, x, y))
        cell[4] += foes_near.crowd(place, x, y) * up
    for (zone, kind, name, _, _, top), (sx, sy, up, foe, crowd) in sorted(cells.items()):
        if up > 0:
            spots = places.setdefault(zone, {}).setdefault(kind, {})
            pooled = f",{top},{round(pool_up[top] * 100)}" if top else ""
            spots[name] = (spots.get(name, "") + ";" if name in spots else "") + \
                f"{round(sx / up)},{round(sy / up)},{round(up * 100)},{foe},{round(crowd / up * 10)}{pooled}"

    # Fish: the catch of a cast in each zone's own waters, at the skill its waters ask.
    area_parent = {int(r["ID"]): int(r["ParentAreaID"]) for r in areas}
    fishing_skill = {int(r["entry"]): int(r["skill"]) for r in sql_rows(dump, "skill_fishing_base_level")}
    fish_loot = loot_tables(dump, "fishing_loot_template")
    for area in sorted(fish_loot):
        zone = zones.by_area.get(area)
        if zone and not area_parent.get(area):
            loot = per_loot(fish_loot, area)
            if loot:
                places.setdefault(zone, {})["fish"] = {"skill": max(1, fishing_skill.get(area, 1)), "loot": loot}
    # A zone's areas with a catch of their own (a coast, a river): each where its water meets
    # the land, at the spot of that shore nearest its middle.
    shores = {}
    for area in sorted(fish_loot):
        top = area
        while area_parent.get(top):
            top = area_parent[top]
        zone = zones.by_area.get(top)
        fish = places.get(zone, {}).get("fish")
        loot = per_loot(fish_loot, area)
        if top == area or not fish or not loot or loot == fish["loot"]:
            continue
        if zone not in shores:
            shores[zone] = terrains[zones.rects[zone][0]].shores(zones.rects[zone][1:])
        if area not in shores[zone]:
            continue
        xs, ys = shores[zone][area]
        at = ((xs - xs.mean()) ** 2 + (ys - ys.mean()) ** 2).argmin()
        mx, my = zones.map_point(zone, float(xs[at]), float(ys[at]))
        fish.setdefault("spots", []).append(
            [area, mx, my, max(1, fishing_skill.get(area, fish["skill"])), loot])

    # Skins: plain creatures that can be skinned, by the skill they ask, in the zone of the
    # nodes nearest them, else of the map they are drawn on.
    creature_templates = {int(r["Entry"]): r for r in sql_rows(dump, "creature_template")
                          if int(r["Rank"]) == NORMAL and int(r["SkinningLootId"])}
    skin_loot = loot_tables(dump, "skinning_loot_template")
    skins, skin_kinds = {}, {}
    for r in sql_rows(dump, "creature"):
        template = creature_templates.get(int(r["id"]))
        if not template or int(r["map"]) not in CONTINENTS:
            continue
        zone = near(int(r["map"]), float(r["position_x"]), float(r["position_y"]))
        if zone:
            level = (int(template["MinLevel"]) + int(template["MaxLevel"])) // 2
            key = (zone, skin_skill(level), int(template["SkinningLootId"]))
            skins[key] = skins.get(key, 0) + 1
    by_skill = {}
    for (zone, skill, loot_id), count in skins.items():
        group = by_skill.setdefault((zone, skill), [0, {}])
        group[0] += count
        got = {}
        expected_loot(skin_loot.get(loot_id, []), references, got, counts=True, scale=count)
        for item, units in got.items():
            group[1][item] = group[1].get(item, 0) + units
    for (zone, skill), (count, got) in sorted(by_skill.items()):
        loot = [[item, round(units / count, 4)] for item, units in sorted(got.items(), key=lambda kv: -kv[1])
                if units / count >= 0.001]
        if loot:
            places.setdefault(zone, {}).setdefault("skin", []).append([skill, count, loot])

    # How long a node takes to come back, the middle of its spawns': Black Lotus an hour.
    for name, times in respawns.items():
        middle = sorted(times)[len(times) // 2]
        if middle != RESPAWN:
            nodes[name]["respawn"] = middle
    # Each zone's foes' levels, where one can go, its icon and its map's overlays.
    levels = zone_levels(foes, near)
    icons = {}
    for r in achievements:
        title = r["Title_lang"]
        if title.startswith("Explore "):
            icons[re.sub(r"[^a-z]", "", title[len("Explore "):].lower())] = int(r["IconFileID"])
    overlays = map_overlays(*art) if art else {}
    for zone, place in places.items():
        place["size"] = list(zones.size(zone))
        place["walk"] = terrains[zones.rects[zone][0]].walk_grid(zones.rects[zone][1:], *WALK)
        for kind in ("herb", "ore"):
            if caves.get((zone, kind), 0) >= 0.005:
                place.setdefault("caves", {})[kind] = round(caves[(zone, kind)] * 100)
        if zone in levels:
            place["levels"] = levels[zone]
        key = re.sub(r"[^a-z]", "", zones.names[zone].lower())
        continent = re.sub(r"[^a-z]", "", CONTINENT_MAPS[zones.rects[zone][0]].lower())
        icon = icons.get(key) or icons.get(continent)
        if icon:
            place["icon"] = icon
        if zone in overlays:
            place["overlays"] = overlays[zone]
    forever_herbs(nodes)
    return {"nodes": dict(sorted(nodes.items())), "places": dict(sorted(places.items()))}


def render(items, learn_at, commit, builds, now, stations=None, cooldowns=None, writs=None, crates=None,
           no_disenchant=None, starters=None, tools=None, consumables=None, found=None, found_commit=None,
           gathering=None, conversions=None, gambles=None, enchants=None, enhancements=None):
    out = [
        f"-- Where recipe items come from. From the AllTheThings database, {ATT_HOME}",
        "-- (MIT License, Copyright (c) 2026 AllTheThings WoW Addon),",
        f"-- commit {commit}. Names from the game's tables on wago.tools:",
        f"-- WoW: Forever {builds['forever']}, retail {builds['retail']} for the old dungeons.",
        "-- Generated by tools/build_sources.py. Do not edit: it is overwritten.",
        "Tradewinds_Sources = {",
        f"generated = {int(now)},",
        'credit = "Recipe sources from AllTheThings",',
        f"home = {lua_value(ATT_HOME)},",
        "-- how: vendor, quest, object, item, mail, drop or world. side: A or H when only one",
        "-- faction can use it. npcs: who sells, gives or drops it. cost: {\"c\", currency id, name,",
        "-- amount} or {\"i\", item id, amount}. rep: {faction id, name, standing 4 to 8}.",
        "items = {",
    ]
    for item in sorted(items):
        out.append(f"  [{item}]={lua_value(items[item])},")
    out += ["},", "-- Trainer recipes: spell -> profession skill needed to learn it.", "learnAt = {"]
    out += [f"  [{spell}]={learn_at[spell]}," for spell in sorted(learn_at)]
    out += ["},", "-- Recipes the game teaches with the profession: spell -> the skill they come at, from",
            "-- the game's tables.", "starters = {"]
    out += [f"  [{spell}]={skill}," for spell, skill in sorted((starters or {}).items())]
    out += ["},", "-- Recipes made at a station: spell -> the station, from the game's tables.", "stations = {"]
    out += [f"  [{spell}]={lua_value(name)}," for spell, name in sorted((stations or {}).items())]
    out += ["},", "-- Recipes needing tools in the bags: spell -> for each tool, the items that serve as it,",
            "-- from the game's tables.", "tools = {"]
    out += [f"  [{spell}]={lua_value(needs)}," for spell, needs in sorted((tools or {}).items())]
    out += ["},", "-- Recipes with a cooldown: spell -> seconds, from the game's tables.", "cooldowns = {"]
    out += [f"  [{spell}]={seconds}," for spell, seconds in sorted((cooldowns or {}).items())]
    out += ["},", "-- Recipes that are an item's use on another, from the game's tables and tools/conversions.json:",
            "-- as a recipe of the price file's, the item used where the recipe items are.", "conversions = {"]
    out += [f"  {{{lua_value(name)},{lua_value(profession)},{product},{count},{lua_value(reagents)},{spell},{skill},"
            f"nil,nil,{{{used}}}}}," for name, profession, product, count, reagents, spell, skill, used
            in conversions or []]
    out += ["},", "-- Craftsman's Writs: writ item -> the item and count its quest asks for, the quest, the",
            "-- customer (an NPC), where they are, and the tier.", "writs = {"]
    out += [f"  [{writ}]={lua_value(fields)}," for writ, fields in sorted((writs or {}).items())]
    out += ["},", "-- Waylaid Crates: crate item -> its tier, whether it holds what is gathered, and the",
            "-- ways to fill it, any one of them: { item, count }.", "crates = {"]
    out += [f"  [{crate}]={lua_value(fields)}," for crate, fields in sorted((crates or {}).items())]
    out += ["},", "-- What a consumable gives, from the game's tables: stats (as its ITEM_MOD_*_SHORT strings",
            "-- name them; DAMAGE a swing's weapon damage) and how many seconds they last, none for an",
            "-- enchant that stays.", "consumables = {"]
    out += [f"  [{item}]={lua_value(fields)}," for item, fields in sorted((consumables or {}).items())]
    out += ["},", "-- What Enchanting and Engineering (by) put on gear, from the game's tables: spell -> its text,",
            "-- as the game names the enchantment, its stats, as consumables' are named (none for a proc), the",
            "-- slot, the reagents ({ item, count }) and the least level, if any; for Advance its spell's name,",
            "-- the skill it turns yellow and grey at, the one it comes with the profession at (starter) or",
            "-- AllTheThings' learn level (learnAt), and the items that teach it (taughtBy).", "enchants = {"]
    out += [f"  [{spell}]={lua_value(fields)}," for spell, fields in sorted((enchants or {}).items())]
    out += ["},", "-- The items that put a lasting enchantment on gear (armor kits, scopes, shield spikes): item ->",
            "-- its text, stats, slot and least level, as an enchant's.", "enhancements = {"]
    out += [f"  [{item}]={lua_value(fields)}," for item, fields in sorted((enhancements or {}).items())]
    out += ["},", "-- The levels a reagent is mostly found at, by the lowest of its band (1, 20, 30, 40, 50, 60):",
            f"-- derived from cmangos' classic-db ({CLASSIC_DB_HOME}, GPL-3.0), commit {found_commit},",
            "-- by the creatures that drop it and the nodes that hold it.", "found = {"]
    ids = sorted(found or {})
    out += ["  " + ",".join(f"[{item}]={found[item]}" for item in ids[i:i + 10]) + "," for i in range(0, len(ids), 10)]
    out += ["},", "-- Where herbs, ore, fish and skins are, from the same classic-db: nodes by name (the kind, the",
            "-- skill it asks, its loot of a visit: { item, units }); places by zone map (its size in yards;",
            "-- herb and ore: node name -> \"x,y,n;...\", cells per mille across and down its map and the",
            "-- nodes up there at once, a hundredfold, then the level of the foes round them, the foes by a",
            "-- node tenfold, and for nodes of a pool the pool and how many of it are up in all, a hundredfold;",
            "-- fish: the skill and a cast's catch, and spots, each area with a catch of its own: { area, x, y,",
            "-- skill, loot }; skin: { skill, spawns, one skinning's loot } by the skill the creatures ask).",
            "gathering = {", "nodes = {"]
    gathering = gathering or {}
    out += [f"  {lua_key(name)}={lua_value(node)}," for name, node in (gathering.get("nodes") or {}).items()]
    out += ["},", "places = {"]
    out += [f"  {lua_key(zone)}={lua_value(place)}," for zone, place in (gathering.get("places") or {}).items()]
    out += ["},", "},", "-- Turn-ins that are a gamble: a quest done again and again for a box. bets by quest (what it",
            "-- takes: { item, count }; its box; side; who takes it, at = { map, x, y }; after: the quests",
            "-- before it), which Forever has by AllTheThings; boxes by item: its rolls, each a list of",
            "-- { item, chance, units } of which it gives one at most, from the same classic-db, only what",
            "-- the auction house takes, and gear, with what a vendor pays as a fourth; quests: the titles of",
            "-- those named in after.",
            "gambles = {", "bets = {"]
    gambles = gambles or {}
    out += [f"  [{quest}]={lua_value(bet)}," for quest, bet in sorted((gambles.get("bets") or {}).items())]
    out += ["},", "boxes = {"]
    out += [f"  [{box}]={lua_value(rolls)}," for box, rolls in sorted((gambles.get("boxes") or {}).items())]
    out += ["},", "quests = {"]
    out += [f"  [{quest}]={lua_value(title)}," for quest, title in sorted((gambles.get("quests") or {}).items())]
    out += ["},", "},", "-- Gear the game's flags say cannot be disenchanted.", "noDisenchant = {"]
    ids = list(no_disenchant or [])
    out += ["  " + ",".join(f"[{item}]=true" for item in ids[i:i + 10]) + "," for i in range(0, len(ids), 10)]
    out += ["},", "}", ""]
    return "\n".join(out)


def find_lua():
    built = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")) / "tradewinds/lua-5.1.5/src/lua"
    return shutil.which("lua5.1") or (str(built) if built.exists() else None)


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("--lua", default=find_lua(), help="a Lua 5.1 interpreter")
    parser.add_argument("--out", default=str(Path(__file__).with_name("recipe_sources.lua")))
    args = parser.parse_args()
    if not args.lua:
        sys.exit("No Lua 5.1 found: run tests/run_tests.sh once to build one, or pass --lua.")

    now = time.time()
    cache_dir = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")) / "tradewinds"
    recipes = update_prices.fetch_recipes(cache_dir, now, False)["recipes"]
    made = json.loads(CONVERSIONS.read_text(encoding="utf-8"))
    # An item whose use is a recipe comes from somewhere too, as one that teaches a recipe.
    item_ids = {item for recipe in recipes for item in recipe.get("taught_by") or []}
    item_ids |= {int(item) for item in made if not item.startswith("_")}

    database, commit = fetch_database(cache_dir)
    names, builds = fetch_names(cache_dir)
    # Writs and the items teaching enchants are told by name, from the item names the price
    # updater keeps.
    item_meta = update_prices.read_json(cache_dir / "items.json", {})
    item_names = {int(item): meta[0] for item, meta in item_meta.items() if meta}
    spell_names = {int(r["ID"]): r["Name_lang"] for r in wago_table(cache_dir, "SpellName", builds["forever"])}
    enchants = enchants_of(wago_table(cache_dir, "SkillLineAbility", builds["forever"]),
                           wago_table(cache_dir, "SpellReagents", builds["forever"]),
                           wago_table(cache_dir, "SpellEffect", builds["forever"]),
                           wago_table(cache_dir, "SpellMisc", builds["forever"]),
                           wago_table(cache_dir, "SpellDuration", builds["forever"]),
                           wago_table(cache_dir, "SpellItemEnchantment", builds["forever"]),
                           wago_table(cache_dir, "SpellEquippedItems", builds["forever"]), spell_names)
    teachers = {item for item, name in item_names.items() if name.startswith(tuple(TEACHER_PREFIX.values()))}
    item_ids |= teachers
    found, learned, quests, again = extract(args.lua, database, item_ids, cache_dir / "att")
    abilities = wago_table(cache_dir, "SkillLineAbility", builds["forever"])
    for spell, learning in enchant_learning(abilities, enchants, spell_names, learned, item_names).items():
        enchants[spell].update(learning)
    items = sources_by_item(found, names)
    # Umbral Market has the level of every recipe an item teaches; only the trainer's are missing.
    trainer_spells = {recipe["spell"] for recipe in recipes if not recipe.get("taught_by")}
    learn_at = {spell: level for spell, level in learned.items() if spell in trainer_spells}
    spells = {recipe["spell"] for recipe in recipes}
    stations = stations_of(wago_table(cache_dir, "SpellCastingRequirements", builds["forever"]),
                           wago_table(cache_dir, "SpellFocusObject", builds["forever"]), spells)
    cooldowns = cooldowns_of(wago_table(cache_dir, "SpellCooldowns", builds["forever"]), spells)
    tools = tools_of(wago_table(cache_dir, "SpellTotems", builds["forever"]),
                     wago_table(cache_dir, "TotemCategory", builds["forever"]),
                     wago_table(cache_dir, "ItemSparse", builds["forever"]), spells | set(enchants))
    starters = starters_of(wago_table(cache_dir, "SkillLineAbility", builds["forever"]), trainer_spells)
    item_classes = {int(item): (meta[2], meta[3]) for item, meta in item_meta.items() if meta}
    writs = writs_of(quests, item_names, names["zone"])
    crates = crates_of(json.loads(CRATE_FILLS.read_text(encoding="utf-8")), item_names,
                       wago_table(cache_dir, "ItemXItemEffect", builds["forever"]),
                       wago_table(cache_dir, "ItemEffect", builds["forever"]),
                       wago_table(cache_dir, "SpellEffect", builds["forever"]))
    conversions = conversions_of(made, item_names,
                                 wago_table(cache_dir, "ItemSparse", builds["forever"]),
                                 wago_table(cache_dir, "ItemXItemEffect", builds["forever"]),
                                 wago_table(cache_dir, "ItemEffect", builds["forever"]),
                                 wago_table(cache_dir, "SpellEffect", builds["forever"]),
                                 wago_table(cache_dir, "ItemSalvageLoot", builds["forever"]))
    no_disenchant = no_disenchant_of(wago_table(cache_dir, "Item", builds["forever"]),
                                   wago_table(cache_dir, "ItemSparse", builds["forever"]),
                                   wago_table(cache_dir, "ItemDisenchantLoot", builds["forever"]))
    consumables = consumables_of(item_classes, wago_table(cache_dir, "ItemXItemEffect", builds["forever"]),
                                 wago_table(cache_dir, "ItemEffect", builds["forever"]),
                                 wago_table(cache_dir, "SpellEffect", builds["forever"]),
                                 wago_table(cache_dir, "SpellMisc", builds["forever"]),
                                 wago_table(cache_dir, "SpellDuration", builds["forever"]),
                                 wago_table(cache_dir, "SpellItemEnchantment", builds["forever"]),
                                 wago_table(cache_dir, "SpellEquippedItems", builds["forever"]))
    enhancements = enhancements_of(item_classes, wago_table(cache_dir, "ItemXItemEffect", builds["forever"]),
                                   wago_table(cache_dir, "ItemEffect", builds["forever"]),
                                   wago_table(cache_dir, "SpellEffect", builds["forever"]),
                                   wago_table(cache_dir, "SpellMisc", builds["forever"]),
                                   wago_table(cache_dir, "SpellDuration", builds["forever"]),
                                   wago_table(cache_dir, "SpellItemEnchantment", builds["forever"]),
                                   wago_table(cache_dir, "SpellEquippedItems", builds["forever"]), spell_names)
    dump, found_commit = fetch_classic_db(cache_dir)
    reagents = {item for recipe in recipes for item, _count in recipe["reagents"]}
    found = found_levels(dump, reagents)
    terrain_dir = cache_dir / "terrain" / builds["forever"]
    if not (terrain_dir / "map0.npz").exists():
        sys.exit(f"no terrain in {terrain_dir}: build tools/casc_extract.cpp and run "
                 "tools/terrain.py <game folder> <extractor> (see its top)")
    import terrain
    gathering = gathering_of(dump, wago_table(cache_dir, "UiMap", builds["forever"]),
                             wago_table(cache_dir, "UiMapAssignment", builds["forever"]),
                             wago_table(cache_dir, "AreaTable", builds["forever"]),
                             wago_table(cache_dir, "Lock", builds["forever"]),
                             {place: terrain.Terrain(terrain_dir / f"map{place}.npz") for place in CONTINENTS},
                             ({int(r["UiMapID"]): int(r["UiMapArtID"])
                               for r in wago_table(cache_dir, "UiMapXMapArt", builds["forever"])},
                              wago_table(cache_dir, "WorldMapOverlay", builds["forever"]),
                              wago_table(cache_dir, "WorldMapOverlayTile", builds["forever"])),
                             wago_table(cache_dir, "Achievement", builds["forever"]))
    gambles = gambles_of(dump, again)
    update_prices.write_atomic(Path(args.out),
                               render(items, learn_at, commit, builds, now, stations, cooldowns, writs, crates,
                                      no_disenchant, starters, tools, consumables, found, found_commit, gathering,
                                      conversions, gambles, enchants, enhancements))

    kinds = {}
    for sources in items.values():
        kinds[sources[0]["how"]] = kinds.get(sources[0]["how"], 0) + 1
    summary = ", ".join(f"{count} {how}" for how, count in sorted(kinds.items(), key=lambda kv: -kv[1]))
    print(f"{len(items)} of {len(item_ids)} recipe items have a source ({summary}); "
          f"learn level for {len(learn_at)} of {len(trainer_spells)} trainer recipes, "
          f"{len(starters)} of them come with the profession; "
          f"{len(stations)} of {len(recipes)} recipes need a station, {len(tools)} a tool, "
          f"{len(cooldowns)} have a cooldown; "
          f"{len(conversions)} recipes that are an item's use; "
          f"{len(writs)} Craftsman's Writs, {len(crates)} Waylaid Crates, "
          f"{len(no_disenchant)} items that cannot be disenchanted, "
          f"{len(consumables)} consumables' effects, {len(enchants)} enchants, {len(enhancements)} enhancements, where {len(found)} of {len(reagents)} reagents are found, "
          f"{len(gathering['nodes'])} kinds of node in {len(gathering['places'])} zones, "
          f"{len(gambles['bets'])} turn-ins for {len(gambles['boxes'])} boxes "
          f"-> {args.out}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
