"""Tests for tools/build_sources.py and tools/att_extract.lua: a cut-down AllTheThings
database goes through the real extractor under Lua 5.1, and what comes out is checked."""

import importlib.util
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))
spec = importlib.util.spec_from_file_location("build_sources", ROOT / "tools" / "build_sources.py")
build_sources = importlib.util.module_from_spec(spec)
spec.loader.exec_module(build_sources)

NAMES = {
    "zone": {1433: "Redridge Mountains"},
    "map": {},
    "journal": {231: "Gnomeregan"},
    "faction": {2586: "Azeroth Commerce Authority"},
    "currency": {3402: "Merchant's Favor"},
}
WANTED = {250386, 5000, 13494, 728, 14639, 14640, 2406, 7000, 123456}


class Sources(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        lua = build_sources.find_lua()
        assert lua, "no Lua 5.1: tests/run_tests.sh builds one"
        with tempfile.TemporaryDirectory() as work:
            found, cls.learned, cls.quests, cls.again = build_sources.extract(lua, ROOT / "tests" / "fixture" / "att", WANTED, Path(work))
        cls.items = build_sources.sources_by_item(found, NAMES)

    def test_forever_doubles_a_nodes_herb_and_adds_a_lotus(self):
        # Briarthorn: 2 of its own herb -> 4, its Swiftthistle as it was. Dreamfoil: 4, and a
        # Black Lotus 2% of the time. A Black Lotus: its one flower, and the 2%. Ore: untouched.
        nodes = {
            "Briarthorn": {"kind": "herb", "skill": 70, "loot": [[2450, 2.0], [2452, 0.8]]},
            "Dreamfoil": {"kind": "herb", "skill": 270, "loot": [[13463, 2.0]]},
            "Black Lotus": {"kind": "herb", "skill": 300, "loot": [[13468, 1.0]], "respawn": 3600},
            "Serpentbloom": {"kind": "herb", "skill": 0, "loot": [[5339, 1.0]]},
            "Copper Vein": {"kind": "ore", "skill": 1, "loot": [[2770, 6.0]]},
        }
        build_sources.forever_herbs(nodes)
        self.assertEqual(nodes, {
            "Briarthorn": {"kind": "herb", "skill": 70, "loot": [[2450, 4.0], [2452, 0.8]], "doubled": 2450},
            "Dreamfoil": {"kind": "herb", "skill": 270, "loot": [[13463, 4.0], [13468, 0.02]], "doubled": 13463},
            "Black Lotus": {"kind": "herb", "skill": 300, "loot": [[13468, 1.02]], "respawn": 3600},
            "Serpentbloom": {"kind": "herb", "skill": 0, "loot": [[5339, 1.0]]},
            "Copper Vein": {"kind": "ore", "skill": 1, "loot": [[2770, 6.0]]},
        })

    def test_turn_ins_that_can_be_made_again(self):
        # The fixture has three: Morrowgrain to Darnassus (3803), one that also takes gold (900)
        # and one gone from the game (901). 3785, done once, is no turn-in to make again, but it
        # and 3803 each come after a quest.
        turnins = {entry["turnin"]: entry for entry in self.again["turnins"]}
        self.assertEqual(sorted(turnins), [900, 901, 3803])
        self.assertEqual(turnins[3803], {
            "turnin": 3803, "cost": [["i", 11040, 10]], "qgs": [4217], "r": 2, "lvl": 47,
            "at": [1433, 35.2, 8], "rewards": [11887]})
        self.assertEqual(self.again["after"], {3803: [3785], 3785: [3781]})

    def test_gambles_are_turn_ins_for_a_box_of_what_the_auction_house_takes(self):
        # item_template: Morrowgrain (11040), the cache (11887), a Juice and an Elixir none bind,
        # a Trinket bound when picked up (1), armor (class 4) a vendor pays 250 for, a quest's Pebble (4). The cache's loot: Juice 71.6%
        # of the time, 1 to 10 of it (5.5); the Trinket, which goes to a vendor, half the time; the Pebble, which the
        # auction house does not take; and of group 1 an Elixir at 25% or, sharing the 75% left, the reference
        # 500 read twice: there a Juice at 40%, so 0.75 x 0.4 = 0.3 each time.
        # quest_template: 3803 can be made again (SpecialFlags 1) and asks 10 Morrowgrain; 3785
        # and 3781 give the titles of the chain.
        def table(name, columns, rows):
            return ("CREATE TABLE `%s` (\n%s\n) ENGINE;\nINSERT INTO `%s` VALUES %s;\n"
                    % (name, ",\n".join("  `%s` int" % column for column in columns), name,
                       ",".join("(%s)" % ",".join(repr(value) if isinstance(value, str) else str(value) for value in row)
                                for row in rows)))
        quest_columns = (["entry", "SpecialFlags", "RequiredRaces", "Title"]
                         + [f"ReqItemId{n}" for n in range(1, 5)] + [f"ReqItemCount{n}" for n in range(1, 5)]
                         + [f"RewItemId{n}" for n in range(1, 5)])
        loot_columns = ["entry", "item", "ChanceOrQuestChance", "groupid", "mincountOrRef", "maxcount", "condition_id"]
        dump = (
            table("item_template", ["entry", "bonding", "class", "SellPrice"],
                  [(11040, 0, 7, 5), (11887, 1, 15, 0), (1645, 0, 0, 100), (9155, 0, 0, 200), (30, 1, 4, 250), (31, 4, 12, 0)])
            + table("quest_template", quest_columns, [
                (3803, 1, 77, "Morrowgrain to Darnassus", 11040, 0, 0, 0, 10, 0, 0, 0, 11887, 0, 0, 0),
                (3785, 0, 77, "Morrowgrain Research", 11040, 0, 0, 0, 10, 0, 0, 0, 11887, 0, 0, 0),
                (3781, 0, 77, "Morrowgrain Research", 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)])
            + table("item_loot_template", loot_columns, [
                (11887, 1645, 71.6, 0, 1, 10, 0), (11887, 30, 50, 0, 1, 1, 0), (11887, 31, 50, 0, 1, 1, 0),
                (11887, 9155, 25, 1, 1, 1, 0), (11887, 0, 0, 1, -500, 2, 0)])
            + table("reference_loot_template", loot_columns, [(500, 1645, 40, 0, 1, 1, 0)]))
        gambles = build_sources.gambles_of(dump, self.again)
        self.assertEqual(gambles, {
            "bets": {3803: {"name": "Morrowgrain to Darnassus", "box": 11887, "cost": [[11040, 10]], "side": "A",
                            "npc": 4217, "at": [1433, 35.2, 8], "level": 47, "after": [3781, 3785]}},
            "boxes": {11887: [[[1645, 0.716, 5.5]], [[30, 0.5, 1.0, 250]], [[1645, 0.3, 1.0]], [[1645, 0.3, 1.0]], [[9155, 0.25, 1.0]]]},
            "quests": {3781: "Morrowgrain Research", 3785: "Morrowgrain Research"},
        })

    def test_a_quoted_sql_value_drops_its_escapes(self):
        dump = ("CREATE TABLE `gameobject_template` (\n  `entry` int,\n  `name` varchar(100)\n) ENGINE;\n"
                "INSERT INTO `gameobject_template` VALUES (142141,'Arthas\\' Tears'),(1,'a\\\\b');\n")
        self.assertEqual([row["name"] for row in build_sources.sql_rows(dump, "gameobject_template")],
                         ["Arthas' Tears", "a\\b"])

    def test_only_wanted_items_with_a_source_are_kept(self):
        # 999999 is not wanted, 123456 is not in the database, 7000 was removed from the game.
        self.assertEqual(set(self.items), {250386, 5000, 13494, 728, 14639, 14640, 2406})

    def test_vendor_with_currency_and_reputation(self):
        self.assertEqual(self.items[250386], [{
            "how": "vendor", "npcs": [256729], "side": "A", "place": "Redridge Mountains",
            "cost": [["c", 3402, "Merchant's Favor", 180]],
            "rep": [2586, "Azeroth Commerce Authority", 6],
        }])

    def test_vendor_with_limited_stock(self):
        self.assertEqual(self.items[5000], [
            {"how": "vendor", "npcs": [340], "place": "Redridge Mountains", "limited": True}])

    def test_zone_drop_names_at_most_three_creatures(self):
        self.assertEqual(self.items[13494], [
            {"how": "drop", "npcs": [9262, 9264, 9265], "place": "Redridge Mountains"}])

    def test_quest_reward(self):
        self.assertEqual(self.items[728], [
            {"how": "quest", "quest": 38, "npcs": [235], "side": "A", "place": "Redridge Mountains"}])

    def test_dungeon_object_and_boss(self):
        self.assertEqual(self.items[14639], [
            {"how": "object", "name": "Matrix Punchograph", "place": "Gnomeregan", "cost": [["i", 9280, 1]]}])
        self.assertEqual(self.items[14640], [{"how": "drop", "npcs": [7800], "place": "Gnomeregan"}])

    def test_world_drop(self):
        self.assertEqual(self.items[2406], [{"how": "world"}])

    def test_learn_levels_by_spell(self):
        # 1250799 is taught by an item and still listed; 2330 is listed twice; 2331 has no level.
        self.assertEqual(self.learned, {1250799: 275, 2330: 55})

    def test_stations_by_spell(self):
        # Shadow Oil (3449) is made at the Fermenter, Copper Chain Belt (2661) at an Anvil;
        # 9999 is not a recipe's spell, and 2330 needs no station.
        requirements = [{"SpellID": "3449", "RequiresSpellFocus": "1001"}, {"SpellID": "2661", "RequiresSpellFocus": "1"},
                        {"SpellID": "9999", "RequiresSpellFocus": "1"}, {"SpellID": "2330", "RequiresSpellFocus": "0"}]
        focus = [{"ID": "1", "Name_lang": "Anvil"}, {"ID": "1001", "Name_lang": "Fermenter"}]
        self.assertEqual(build_sources.stations_of(requirements, focus, {3449, 2661, 2330}),
                         {3449: "Fermenter", 2661: "Anvil"})

    def test_starters_by_spell(self):
        # Linen Bandage (3275) comes with First Aid; Minor Healing Potion (2330) is learnt
        # (AcquireMethod 0), and 9999, though it comes with a profession, is no trainer recipe.
        rows = [{"Spell": "3275", "AcquireMethod": "1", "MinSkillLineRank": "1"},
                {"Spell": "2330", "AcquireMethod": "0", "MinSkillLineRank": "1"},
                {"Spell": "9999", "AcquireMethod": "1", "MinSkillLineRank": "1"}]
        self.assertEqual(build_sources.starters_of(rows, {3275, 2330}), {3275: 1})
        text = build_sources.render(self.items, {}, "abc123", {"forever": "1.60.1.1", "retail": "12.0.0.1"},
                                    1_800_000_000, starters={3275: 1})
        self.assertIn("starters = {\n  [3275]=1,\n},", text)

    def test_tools_by_spell(self):
        # Flying Tiger Goggles (3934) need an Arclight Spanner (category 14), which a Gnomish
        # Army Knife (127) also is; Copper Chain Belt (2661) a Blacksmith Hammer (162), and
        # Enchant Bracer - Minor Health (7418) a Runed Copper Rod (373), which a Runed Silver Rod
        # (374, mask 3) covers. A Totem item is asked for by itself. Linen Bandage (3275) needs
        # none; 9999 is no recipe's spell.
        totems = [
            {"SpellID": "3934", "RequiredTotemCategoryID_0": "0", "RequiredTotemCategoryID_1": "14", "Totem_0": "0", "Totem_1": "0"},
            {"SpellID": "2661", "RequiredTotemCategoryID_0": "162", "RequiredTotemCategoryID_1": "0", "Totem_0": "0", "Totem_1": "0"},
            {"SpellID": "7418", "RequiredTotemCategoryID_0": "373", "RequiredTotemCategoryID_1": "0", "Totem_0": "0", "Totem_1": "0"},
            {"SpellID": "3275", "RequiredTotemCategoryID_0": "0", "RequiredTotemCategoryID_1": "0", "Totem_0": "0", "Totem_1": "0"},
            {"SpellID": "2550", "RequiredTotemCategoryID_0": "0", "RequiredTotemCategoryID_1": "0", "Totem_0": "4471", "Totem_1": "0"},
            {"SpellID": "9999", "RequiredTotemCategoryID_0": "14", "RequiredTotemCategoryID_1": "0", "Totem_0": "0", "Totem_1": "0"},
        ]
        categories = [{"ID": "14", "TotemCategoryType": "24", "TotemCategoryMask": "1"},
                      {"ID": "162", "TotemCategoryType": "24", "TotemCategoryMask": "4"},
                      {"ID": "161", "TotemCategoryType": "24", "TotemCategoryMask": "127"},
                      {"ID": "373", "TotemCategoryType": "3", "TotemCategoryMask": "1"},
                      {"ID": "374", "TotemCategoryType": "3", "TotemCategoryMask": "3"}]
        items = [{"ID": "6219", "TotemCategoryID": "14"}, {"ID": "260811", "TotemCategoryID": "161"},
                 {"ID": "5956", "TotemCategoryID": "162"}, {"ID": "285280", "TotemCategoryID": "162"},
                 {"ID": "6218", "TotemCategoryID": "373"}, {"ID": "6339", "TotemCategoryID": "374"},
                 {"ID": "2589", "TotemCategoryID": "0"}]
        self.assertEqual(build_sources.tools_of(totems, categories, items, {3934, 2661, 7418, 3275, 2550}),
                         {3934: [[6219, 260811]], 2661: [[5956, 285280, 260811]], 7418: [[6218, 6339]],
                          2550: [[4471]]})
        text = build_sources.render(self.items, {}, "abc123", {"forever": "1.60.1.1", "retail": "12.0.0.1"},
                                    1_800_000_000, tools={3934: [[6219, 260811]]})
        self.assertIn("tools = {\n  [3934]={{6219,260811}},\n},", text)

    def test_cooldowns_by_spell(self):
        # Iron to Gold (11479): an hour. Arcanite (17187): its category's 47 hours. 2330 has
        # none, and 9999 is not a recipe's spell.
        rows = [{"SpellID": "11479", "RecoveryTime": "3600000", "CategoryRecoveryTime": "0"},
                {"SpellID": "17187", "RecoveryTime": "0", "CategoryRecoveryTime": "169200000"},
                {"SpellID": "2330", "RecoveryTime": "0", "CategoryRecoveryTime": "0"},
                {"SpellID": "9999", "RecoveryTime": "3600000", "CategoryRecoveryTime": "0"}]
        self.assertEqual(build_sources.cooldowns_of(rows, {11479, 17187, 2330}), {11479: 3600, 17187: 169200})

    def test_writs(self):
        # Three writs start quests: one Lesser Mana Potion (Journeyman), one Gift of Arthas
        # (Artisan, level 35), 200 Crafted Solid Shot (Expert, level 20). Item 5555 starts a
        # quest too, but it is no writ.
        names = {264013: "Craftsman's Writ: Lesser Mana Potion", 264120: "Craftsman's Writ: Gift of Arthas",
                 264037: "Craftsman's Writ: Crafted Solid Shot", 5555: "A Torn Page"}
        writs = build_sources.writs_of(self.quests, names, NAMES["zone"])
        self.assertEqual(writs, {
            264013: {"item": 3385, "count": 1, "quest": 94213, "npc": 257315, "place": "Redridge Mountains",
                     "tier": "Journeyman"},
            264120: {"item": 9088, "count": 1, "quest": 94320, "npc": 11706, "place": "Redridge Mountains",
                     "tier": "Artisan"},
            264037: {"item": 15997, "count": 200, "quest": 94237, "npc": 262001, "tier": "Expert"},
        })

    def test_crates(self):
        # Crate 500 holds herbs; its Stock Crate spell 7000 lists 20 and 10. Crate 501 holds
        # bars, by spell 7001. Effect 6 is no fill count.
        names = {500: "Waylaid Crate: Apprentice Herbs", 501: "Waylaid Crate: Expert Ingots", 2447: "Peacebloom",
                 785: "Mageroyal", 3860: "Mithril Bar"}
        links = [{"ItemID": "500", "ItemEffectID": "1"}, {"ItemID": "501", "ItemEffectID": "2"}]
        effects = [{"ID": "1", "SpellID": "7000"}, {"ID": "2", "SpellID": "7001"}]
        spell_effects = [
            {"SpellID": "7000", "Effect": "359", "EffectIndex": "0", "EffectBasePointsF": "0"},
            {"SpellID": "7000", "Effect": "3", "EffectIndex": "3", "EffectBasePointsF": "10"},
            {"SpellID": "7000", "Effect": "3", "EffectIndex": "2", "EffectBasePointsF": "20.0"},
            {"SpellID": "7001", "Effect": "3", "EffectIndex": "2", "EffectBasePointsF": "20"},
            {"SpellID": "7001", "Effect": "6", "EffectIndex": "3", "EffectBasePointsF": "5"},
        ]
        fills = {"_about": "notes", "Waylaid Crate: Apprentice Herbs": [["Peacebloom", 20], ["Mageroyal", 10]],
                 "Waylaid Crate: Expert Ingots": [["Mithril Bar", 20]]}
        self.assertEqual(build_sources.crates_of(fills, names, links, effects, spell_effects), {
            500: {"tier": "Apprentice", "gathered": True, "fills": [[2447, 20], [785, 10]]},
            501: {"tier": "Expert", "gathered": False, "fills": [[3860, 20]]},
        })
        # A list the game disagrees with is out of date.
        fills["Waylaid Crate: Expert Ingots"] = [["Mithril Bar", 15]]
        with self.assertRaisesRegex(ValueError, r"Expert Ingots: the game's Stock Crate counts are \[20\]"):
            build_sources.crates_of(fills, names, links, effects, spell_effects)

    def test_conversions(self):
        # Knife 700 (asks Fishing, 356, at 275) casts spell 7100, whose salvage 9 takes a
        # Squid (710) or a Bass (711) and gives treasure 44. Its other use, 7101, is no
        # salvage, and salvage 8 is another spell's. Hammer 701's takes one item.
        names = {700: "Chef's Knife", 710: "Raw Winter Squid", 711: "Raw Summer Bass", 720: "Fish Steaks",
                 701: "Hammer", 712: "Ore", 721: "Dust"}
        sparse = [{"ID": "700", "RequiredSkill": "356", "RequiredSkillRank": "275"},
                  {"ID": "701", "RequiredSkill": "186", "RequiredSkillRank": "1"}]
        links = [{"ItemID": "700", "ItemEffectID": "1"}, {"ItemID": "700", "ItemEffectID": "2"},
                 {"ItemID": "701", "ItemEffectID": "3"}]
        effects = [{"ID": "1", "SpellID": "7100"}, {"ID": "2", "SpellID": "7101"}, {"ID": "3", "SpellID": "7102"}]
        spell_effects = [
            {"SpellID": "7100", "Effect": "359", "EffectMiscValue_0": "5"},
            {"SpellID": "7100", "Effect": "295", "EffectMiscValue_0": "9"},
            {"SpellID": "7101", "Effect": "6", "EffectMiscValue_0": "0"},
            {"SpellID": "7102", "Effect": "295", "EffectMiscValue_0": "10"},
            {"SpellID": "7103", "Effect": "295", "EffectMiscValue_0": "8"},
        ]
        loot = [{"SalvagedItemID": "711", "ItemSalvageID": "9", "ResultingTreasureID": "44"},
                {"SalvagedItemID": "710", "ItemSalvageID": "9", "ResultingTreasureID": "44"},
                {"SalvagedItemID": "712", "ItemSalvageID": "8", "ResultingTreasureID": "45"},
                {"SalvagedItemID": "712", "ItemSalvageID": "10", "ResultingTreasureID": "46"}]
        made = {"_about": "notes", "700": {"name": "Chef's Knife", "makes": 720, "uses": 1, "count": 1, "treasure": 44},
                "701": {"name": "Hammer", "makes": 721, "uses": 5, "count": 2, "treasure": 46}}
        rows = build_sources.conversions_of(made, names, sparse, links, effects, spell_effects, loot)
        self.assertEqual(rows, [
            ["Fish Steaks (Raw Winter Squid)", "fishing", 720, 1, [[710, 1]], 7100, 275, 700],
            ["Fish Steaks (Raw Summer Bass)", "fishing", 720, 1, [[711, 1]], 7100, 275, 700],
            ["Dust", "mining", 721, 2, [[712, 5]], 7102, 1, 701],
        ])
        text = build_sources.render({}, {}, "abc123", {"forever": "1.60.1.1", "retail": "12.0.0.1"}, 1_800_000_000,
                                    conversions=rows)
        self.assertIn('conversions = {\n  {"Fish Steaks (Raw Winter Squid)","fishing",720,1,{{710,1}},7100,275,'
                      'nil,nil,{700}},\n', text)
        # A treasure the list was not written for: what the item gives may have changed.
        made["700"]["treasure"] = 43
        with self.assertRaisesRegex(ValueError, r"Chef's Knife: the game's treasures are \[44\]"):
            build_sources.conversions_of(made, names, sparse, links, effects, spell_effects, loot)
        # An item with no such use.
        with self.assertRaisesRegex(ValueError, "Squid: 0 of its uses"):
            build_sources.conversions_of({"710": {"name": "Squid", "makes": 720, "uses": 1, "count": 1, "treasure": 44}},
                                         names, sparse, links, effects, spell_effects, loot)

    def test_consumables(self):
        # 600 an elixir, 601 food, 602 a healing potion, 603 a sharpening stone, 604 a scope, 605 an
        # armor kit, 606 a mana oil, 607 a drink, 608 a ray that lowers an enemy's spell damage,
        # 609 gear with a use: each item's use is spell 7100 + its last digit.
        classes = {600 + n: (0, 1) for n in range(9)}
        classes[609] = (4, 1)
        links = [{"ItemID": str(600 + n), "ItemEffectID": str(n)} for n in range(10)]
        item_effects = [{"ID": str(n), "SpellID": str(7100 + n)} for n in range(10)]

        def effect(spell, index, kind, aura=0, points=0, misc=0, trigger=0, period=0):
            return {"SpellID": str(spell), "EffectIndex": str(index), "Effect": str(kind), "EffectAura": str(aura),
                    "EffectBasePointsF": str(points), "EffectMiscValue_0": str(misc), "EffectTriggerSpell": str(trigger),
                    "EffectAuraPeriod": str(period)}
        spell_effects = [
            effect(7100, 0, 6, 29, 25, 1), effect(7100, 1, 6, 290, 2),          # Agility 25, crit 2%
            effect(7101, 0, 64, trigger=7120), effect(7101, 1, 6, 227, 8, trigger=7121),
            effect(7120, 0, 6, 84, 30),                                          # eating, seated
            effect(7121, 0, 6, 29, 1, 0),                                        # well fed: Strength, by the food's 8
            effect(7102, 0, 10, points=400),
            effect(7103, 0, 54, misc=50), effect(7104, 0, 53, misc=51), effect(7105, 0, 53, misc=52),
            effect(7106, 0, 54, misc=53), effect(7122, 0, 6, 85, 12, 0),         # the oil's mana regeneration
            effect(7107, 0, 6, 85, 50, 0),                                       # drinking
            effect(7108, 0, 6, 13, -40, 126),
            effect(7109, 0, 6, 29, 10, 2),
        ]
        spell_misc = [{"SpellID": "7100", "DurationIndex": "9"}, {"SpellID": "7120", "DurationIndex": "8"},
                      {"SpellID": "7121", "DurationIndex": "7"}, {"SpellID": "7107", "DurationIndex": "8"},
                      {"SpellID": "7108", "DurationIndex": "9"}]
        durations = [{"ID": "7", "Duration": "900000"}, {"ID": "8", "Duration": "18000"}, {"ID": "9", "Duration": "1800000"}]

        def enchant(row, duration, *parts):
            fields = {"ID": str(row), "Duration": str(duration)}
            for index in range(3):
                kind, points, arg = parts[index] if index < len(parts) else (0, 0, 0)
                fields.update({f"Effect_{index}": str(kind), f"EffectPointsMin_{index}": str(points),
                               f"EffectArg_{index}": str(arg)})
            return fields
        enchants = [enchant(50, 1800, (2, 2, 0)), enchant(51, 0, (2, 3, 0)), enchant(52, 0, (4, 8, 0), (5, 1, 7)),
                    enchant(53, 1800, (3, 0, 7122))]
        # Swords, axes and daggers for the stone; bows, guns and crossbows for the scope.
        equipped = [{"SpellID": "7103", "EquippedItemClass": "2", "EquippedItemSubclass": "33219"},
                    {"SpellID": "7104", "EquippedItemClass": "2", "EquippedItemSubclass": "262156"}]
        self.assertEqual(build_sources.consumables_of(classes, links, item_effects, spell_effects, spell_misc, durations,
                                                      enchants, equipped), {
            600: {"stats": {"AGILITY": 25, "CRIT_RATING": 2}, "lasts": 1800},
            601: {"stats": {"STRENGTH": 8}, "lasts": 900, "eat": True},
            603: {"stats": {"DAMAGE": 2}, "lasts": 1800, "enchant": True},
            604: {"stats": {"RANGED_DAMAGE": 3}, "enchant": True},
            605: {"stats": {"ARMOR": 8, "STAMINA": 1}, "enchant": True},
            606: {"stats": {"POWER_REGEN0": 12}, "lasts": 1800, "enchant": True},
        })
        text = build_sources.render(self.items, {}, "abc123", {"forever": "1.60.1.1", "retail": "12.0.0.1"},
                                    1_800_000_000, consumables={604: {"stats": {"RANGED_DAMAGE": 3}}})
        self.assertIn("consumables = {\n  [604]={stats={RANGED_DAMAGE=3}},\n},", text)

    def test_enchants(self):
        # 7200 bracer Stamina, 7201 a two-hander's damage, 7202 a weapon's healing power (healing
        # and a third of it as damage), 7203 a shield's Spirit by the shield subclass, 7204 a proc
        # (Crusader: no stat, kept all the same), 7205 another profession's, 7206 a cloak's Agility,
        # at level 35, its name's $k1 the points of its first effect, 7207 Engineering's belt
        # tinker, named after the spell its text points at.
        abilities = [{"SkillLine": "333", "Spell": str(7200 + n)} for n in (0, 1, 2, 3, 4, 6)]
        abilities += [{"SkillLine": "164", "Spell": "7205"}, {"SkillLine": "202", "Spell": "7207"}]
        spell_effects = [{"SpellID": str(7200 + n), "EffectIndex": "0", "Effect": "53", "EffectAura": "0",
                          "EffectBasePointsF": "0", "EffectMiscValue_0": str(60 + n), "EffectTriggerSpell": "0"}
                         for n in range(8)]

        def enchant(row, *parts, level=0, name=""):
            fields = {"ID": str(row), "Duration": "0", "MinLevel": str(level), "Name_lang": name}
            for index in range(3):
                kind, points, arg = parts[index] if index < len(parts) else (0, 0, 0)
                fields.update({f"Effect_{index}": str(kind), f"EffectPointsMin_{index}": str(points),
                               f"EffectArg_{index}": str(arg)})
            return fields
        enchants = [enchant(60, (5, 3, 7), name="+3 Stamina"), enchant(61, (2, 9, 0), name="+9 Damage"),
                    enchant(62, (5, 16, 41), (5, 6, 42), name="Healing Power"), enchant(63, (5, 5, 6), name="+5 Spirit"),
                    enchant(64, (1, 0, 20007), name="Crusader"), enchant(65, (5, 3, 7)),
                    enchant(66, (5, 3, 3), level=35, name="+$k1 Agility"), enchant(67, name="$@spelldesc7300")]

        def equip(spell, kind, types, subclass):
            return {"SpellID": str(spell), "EquippedItemClass": str(kind), "EquippedItemInvTypes": str(types),
                    "EquippedItemSubclass": str(subclass)}
        # Two-handed axes, maces, polearms, swords and staves (1378); every melee weapon (189939).
        equipped = [equip(7200, 4, 512, 31), equip(7201, 2, 0, 1378), equip(7202, 2, 0, 189939), equip(7203, 4, 0, 64),
                    equip(7204, 2, 0, 189939), equip(7205, 4, 512, 31), equip(7206, 4, 65536, 31), equip(7207, 4, 64, 0)]
        reagents = [{"SpellID": str(7200 + n), **{f"Reagent_{i}": "0" for i in range(8)},
                     **{f"ReagentCount_{i}": "0" for i in range(8)}} for n in range(8)]
        for row in reagents:
            row["Reagent_0"], row["ReagentCount_0"] = "10940", "2"
        reagents[2]["Reagent_1"], reagents[2]["ReagentCount_1"] = "11176", "1"
        names = {7300: "Tinker: Teleport"}
        self.assertEqual(build_sources.enchants_of(abilities, reagents, spell_effects, [], [], enchants, equipped, names), {
            7200: {"text": "+3 Stamina", "stats": {"STAMINA": 3}, "slot": "Wrist", "reagents": [[10940, 2]]},
            7201: {"text": "+9 Damage", "stats": {"DAMAGE": 9}, "slot": "2H Weapon", "reagents": [[10940, 2]]},
            7202: {"text": "Healing Power", "stats": {"SPELL_HEALING_DONE": 16, "SPELL_DAMAGE_DONE": 6}, "slot": "Weapon",
                   "reagents": [[10940, 2], [11176, 1]]},
            7203: {"text": "+5 Spirit", "stats": {"SPIRIT": 5}, "slot": "Shield", "reagents": [[10940, 2]]},
            7204: {"text": "Crusader", "stats": {}, "slot": "Weapon", "reagents": [[10940, 2]]},
            7206: {"text": "+3 Agility", "stats": {"AGILITY": 3}, "slot": "Back", "reagents": [[10940, 2]], "level": 35},
            7207: {"text": "Teleport", "stats": {}, "slot": "Waist", "reagents": [[10940, 2]], "by": "Engineering"},
        })
        # How each is learned: 7200 comes with the profession; 7201 AllTheThings has at 50 and a
        # formula teaches, among the auction house's items; 7207 a schematic teaches, unknown to
        # AllTheThings; 7205 is another profession's, and 7300 no enchant at all.
        rows = [{"SkillLine": "333", "Spell": "7200", "AcquireMethod": "1", "MinSkillLineRank": "1",
                 "TrivialSkillLineRankLow": "20", "TrivialSkillLineRankHigh": "25"},
                {"SkillLine": "333", "Spell": "7201", "AcquireMethod": "0", "MinSkillLineRank": "1",
                 "TrivialSkillLineRankLow": "70", "TrivialSkillLineRankHigh": "110"},
                {"SkillLine": "202", "Spell": "7207", "AcquireMethod": "0", "MinSkillLineRank": "1",
                 "TrivialSkillLineRankLow": "280", "TrivialSkillLineRankHigh": "300"},
                {"SkillLine": "164", "Spell": "7205", "AcquireMethod": "0", "MinSkillLineRank": "1",
                 "TrivialSkillLineRankLow": "1", "TrivialSkillLineRankHigh": "2"},
                {"SkillLine": "333", "Spell": "7300", "AcquireMethod": "0", "MinSkillLineRank": "1",
                 "TrivialSkillLineRankLow": "1", "TrivialSkillLineRankHigh": "2"}]
        spell_names = {7200: "Enchant Bracer - Stamina", 7201: "Enchant 2H Weapon - Impact", 7207: "Tinker: Teleport"}
        item_names = {16001: "Formula: Enchant 2H Weapon - Impact", 16002: "Enchant 2H Weapon - Impact",
                      16003: "Schematic: Tinker: Teleport"}
        chosen = {7200: {}, 7201: {}, 7205: {}, 7207: {}}
        self.assertEqual(build_sources.enchant_learning(rows, chosen, spell_names, {7201: 50, 7200: 20}, item_names), {
            7200: {"name": "Enchant Bracer - Stamina", "yellow": 20, "grey": 25, "starter": 1},
            7201: {"name": "Enchant 2H Weapon - Impact", "yellow": 70, "grey": 110, "learnAt": 50, "taughtBy": [16001]},
            7207: {"name": "Tinker: Teleport", "yellow": 280, "grey": 300, "taughtBy": [16003]},
        })
        # Items that enchant for good: 900 an armor kit for chest, legs, feet and hands (bits 5,
        # 7, 8, 10, and 20 the robe); 901 a scope for bows, guns and crossbows; 902 none sells
        # (no class known); 903 a trade good. 904 enchants for a while: a stone, not here.
        links = [{"ItemID": str(item), "ItemEffectID": str(item)} for item in (900, 901, 902, 903, 904)]
        item_effects = [{"ID": str(item), "SpellID": str(item + 7000)} for item in (900, 901, 902, 903, 904)]
        item_spells = [{"SpellID": str(item + 7000), "EffectIndex": "0", "Effect": "54" if item == 904 else "53",
                        "EffectAura": "0", "EffectBasePointsF": "0", "EffectMiscValue_0": "60", "EffectTriggerSpell": "0"}
                       for item in (900, 901, 902, 903, 904)]
        kit = 1 << 5 | 1 << 7 | 1 << 8 | 1 << 10 | 1 << 20
        item_equipped = [equip(7900, 4, kit, 0), equip(7901, 2, 0, 1 << 2 | 1 << 3 | 1 << 18)]
        classes = {900: (0, 6), 901: (0, 14), 903: (7, 0), 904: (0, 8)}
        self.assertEqual(build_sources.enhancements_of(classes, links, item_effects, item_spells, [], [], enchants,
                                                       item_equipped, names), {
            900: {"text": "+3 Stamina", "stats": {"STAMINA": 3}, "slot": "Chest", "slots": ["Chest", "Feet", "Hands", "Legs"]},
            901: {"text": "+3 Stamina", "stats": {"STAMINA": 3}, "slot": "Ranged"},
        })
        text = build_sources.render(self.items, {}, "abc123", {"forever": "1.60.1.1", "retail": "12.0.0.1"},
                                    1_800_000_000, enchants={7200: {"stats": {"STAMINA": 3}, "slot": "Wrist",
                                                                    "reagents": [[10940, 2]]}})
        self.assertIn('enchants = {\n  [7200]={stats={STAMINA=3},slot="Wrist",reagents={{10940,2}}},\n},', text)

    def test_found_levels(self):
        def table(name, columns, rows):
            body = ",\n".join(f"  `{column}` int NOT NULL DEFAULT '0'" for column in columns)
            values = ",".join("(" + ",".join(repr(value) if isinstance(value, str) else str(value) for value in row) + ")"
                              for row in rows)
            return f"CREATE TABLE `{name}` (\n{body},\n  PRIMARY KEY (`{columns[0]}`)\n) ENGINE=InnoDB;\n" \
                   f"INSERT INTO `{name}` VALUES {values};\n"
        loot = ["entry", "item", "ChanceOrQuestChance", "groupid", "mincountOrRef", "maxcount", "condition_id", "comments"]
        # Creature 1, level 34-35, ten spawns: cloth 100 at 30% through reference table 9000, the
        # herb 101 at 1%, and 105 only on a quest. Creature 2, level 12, two spawns: cloth at 10%,
        # and of group 1, 104 at 60% and 103 sharing the rest. Creature 3, level 9-11, beside the
        # node at 0,0; creature 4, a level 61-63 boss, far from it, skinned for 102.
        dump = "".join([
            table("creature_template", ["Entry", "Name", "MinLevel", "MaxLevel", "Rank", "LootId", "SkinningLootId"],
                  [[1, "Ogre (big)", 34, 35, 0, 1, 0], [2, "Kobold", 12, 12, 0, 2, 0], [3, "Wolf", 9, 11, 0, 0, 0],
                   [4, "Dragon", 61, 63, 3, 0, 400]]),
            table("creature", ["guid", "id", "map", "position_x", "position_y"],
                  [[n, 1, 0, 5000.5, 5000] for n in range(10)] + [[20, 2, 0, -3000, 0], [21, 2, 0, -3000, 10],
                   [22, 3, 0, 10.5, 10], [23, 4, 1, 0, 0]]),
            table("creature_loot_template", loot,
                  [[1, 0, 30, 0, -9000, 1, 0, "cloth"], [1, 101, 1, 0, 1, 1, 0, "herb"], [1, 105, -100, 0, 1, 1, 0, "quest"],
                   [2, 100, 10, 0, 1, 1, 0, "cloth"], [2, 104, 60, 1, 1, 1, 0, "a, (b)"], [2, 103, 0, 1, 1, 1, 0, "c"]]),
            table("reference_loot_template", loot, [[9000, 100, 100, 0, 1, 1, 0, "cloth"], [9000, 106, 50, 0, 1, 1, 0, ""]]),
            table("skinning_loot_template", loot, [[400, 102, 100, 0, 1, 1, 0, "scale"]]),
            table("gameobject_template", ["entry", "type", "data1"], [[50, 3, 500], [51, 2, 501]]),
            table("gameobject", ["guid", "id", "map", "position_x", "position_y"], [[1, 50, 0, 0, 0], [2, 51, 0, 5000, 5000]]),
            table("gameobject_loot_template", loot, [[500, 101, 100, 0, 1, 1, 0, "herb"], [501, 100, 100, 0, 1, 1, 0, "no chest"]]),
        ])
        # Cloth: 10 spawns x 30% at 34.5 against 2 x 10% at 12: 30. The herb: the node, 1 at the
        # wolf's 10, against 10 x 1% at 34.5: 1. 102 at 62: 60. 103, 40% at 12: 1.
        self.assertEqual(build_sources.found_levels(dump, {100, 101, 102, 103, 105}), {100: 30, 101: 1, 102: 60, 103: 1})
        self.assertEqual([build_sources.found_band(level) for level in (0, 19.5, 20, 49, 59.5, 62)], [1, 1, 20, 40, 50, 60])
        text = build_sources.render(self.items, {}, "abc123", {"forever": "1.60.1.1", "retail": "12.0.0.1"},
                                    1_800_000_000, found={100: 30, 101: 1}, found_commit="def456")
        self.assertIn("commit def456,", text)
        self.assertIn("found = {\n  [100]=30,[101]=1,\n},", text)

    def test_gear_that_cannot_be_disenchanted(self):
        loot = [{"Class": str(kind), "Quality": str(quality), "MinLevel": str(low), "MaxLevel": str(high)}
                for kind, quality, low, high in sorted(build_sources.BRACKETS)]
        items = [{"ID": "1", "ClassID": "4"}, {"ID": "2", "ClassID": "2"}, {"ID": "3", "ClassID": "4"},
                 {"ID": "4", "ClassID": "15"}, {"ID": "5", "ClassID": "4"}]
        sparse = [
            {"ID": "1", "OverallQualityID": "2", "Flags_0": str(0x8000 | 1)},  # flagged gear
            {"ID": "2", "OverallQualityID": "4", "Flags_0": str(0x8000)},      # a flagged epic weapon
            {"ID": "3", "OverallQualityID": "2", "Flags_0": "1"},              # not flagged
            {"ID": "4", "OverallQualityID": "2", "Flags_0": str(0x8000)},      # not gear
            {"ID": "5", "OverallQualityID": "1", "Flags_0": str(0x8000)},      # common
        ]
        self.assertEqual(build_sources.no_disenchant_of(items, sparse, loot), [1, 2])
        # Brackets the addon's table was not written for stop the build.
        loot.append({"Class": "4", "Quality": "2", "MinLevel": "100", "MaxLevel": "110"})
        with self.assertRaisesRegex(ValueError, r"ItemDisenchantLoot changed: new \[\(4, 2, 100, 110\)\]"):
            build_sources.no_disenchant_of(items, sparse, loot)
        text = build_sources.render(self.items, {}, "abc123", {"forever": "1.60.1.1", "retail": "12.0.0.1"},
                                    1_800_000_000, no_disenchant=[1, 2])
        self.assertIn("noDisenchant = {\n  [1]=true,[2]=true,\n},", text)

    def test_file_for_the_addon(self):
        text = build_sources.render(self.items, {2330: 55}, "abc123",
                                    {"forever": "1.60.1.1", "retail": "12.0.0.1"}, 1_800_000_000, {3449: "Fermenter"},
                                    {11479: 3600}, {264013: {"item": 3385, "count": 1, "tier": "Journeyman"}})
        self.assertIn("learnAt = {\n  [2330]=55,\n},", text)
        self.assertIn('stations = {\n  [3449]="Fermenter",\n},', text)
        self.assertIn("cooldowns = {\n  [11479]=3600,\n},", text)
        self.assertIn('writs = {\n  [264013]={item=3385,count=1,tier="Journeyman"},\n},', text)
        self.assertIn('[250386]={{how="vendor",npcs={256729},side="A",place="Redridge Mountains",'
                      'cost={{"c",3402,"Merchant\'s Favor",180}},rep={2586,"Azeroth Commerce Authority",6}}},', text)
        self.assertIn('[5000]={{how="vendor",npcs={340},place="Redridge Mountains",limited=true}},', text)
        self.assertIn("AllTheThings", text)
        self.assertIn("MIT License", text)
        self.assertIn("commit abc123", text)


if __name__ == "__main__":
    unittest.main()
