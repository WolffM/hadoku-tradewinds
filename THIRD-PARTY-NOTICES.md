# Third-party notices

Tradewinds's own code is under the MIT License in [LICENSE](LICENSE). It also
carries or reads the work of others, on their terms.

## Umbral Market: auction prices and recipes

Every auction price, and the list of recipes with their reagents, comes from
[Umbral Market](https://umbralmarket.com/forever)'s free API at the time the
updater runs. Nothing of it is stored in this repository except
`tools/items_seed.json`, a list of item names and qualities that lets the addon
name reagents that are not listed in any auction house.

Their terms (<https://umbralmarket.com/forever/developers#terms>) ask for a
visible "Data by Umbral Market" credit wherever the prices show, whole-house
requests about once per hourly scan, a User-Agent that names the tool, and that
the data is not sold or republished as a price feed. With the prices the updater
wrote, the addon shows the credit at the bottom of its window and its auction
house pages. With the prices a release shipped, it is in the addon list's notes
and under Options > AddOns, and on the CurseForge page. `tools/update_prices.py`
keeps the rest.

Sold-per-day and sale-rate values in that API are
[TradeSkillMaster](https://tradeskillmaster.com)'s regional figures.

## AllTheThings: where recipe items come from

`tools/recipe_sources.lua` (vendors, currencies, reputations, drops, quests and
the skill at which trainers teach a recipe) is extracted by
`tools/build_sources.py` from the WoW: Forever database of the
[AllTheThings](https://github.com/ATTWoWAddon/AllTheThings) addon. The file
names the commit it was built from. AllTheThings is under this licence:

```
MIT License

Copyright (c) 2026 AllTheThings WoW Addon

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

## wago.tools: names of zones, factions and currencies

The names in `tools/recipe_sources.lua` come from the game client's own tables
(`UiMap`, `Map`, `Faction`, `CurrencyTypes`, `JournalInstance`) as published by
[wago.tools](https://wago.tools).

## cmangos classic-db: the level a reagent is found at, where to gather, and what a box holds

The `found` table of `tools/recipe_sources.lua`, one level band per reagent,
its `gathering` table and its `gambles` table (what each of a few quest rewards'
boxes holds and how often, and those quests' titles) are derived by `tools/build_sources.py` from [cmangos classic-db](https://github.com/cmangos/classic-db),
the classic world database of the CMaNGOS project: its creatures' levels,
spawns and loot, its gathering nodes, its pools and its fishing. Only sums are
kept: the band, a node kind's expected loot and respawn, the nodes up at once in
cells of each zone's map with the level and number of the foes round them, a zone's catch, its skinning by skill and its foes' levels. None of the
database's rows is in this repository or a release. The file names the commit
it was built from. classic-db is under the GNU General Public License, version 3
(<https://www.gnu.org/licenses/gpl-3.0.html>).

## World of Warcraft

World of Warcraft and its interface code are Blizzard Entertainment's. The addon
uses the game's own frame templates; none of Blizzard's code or art is in this
repository. The Gathering tab's grid of where one can go in each zone, and which nodes
are in caves, are worked out by `tools/terrain.py` from the terrain of a local
install of the game; none of the terrain itself is kept.
