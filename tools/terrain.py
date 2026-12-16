"""The ground of the game's world, read from the client's own terrain files, for
build_sources.py: how high it is at a spot (so a node under it is in a cave) and where one
can go on a zone's map. Needs numpy, and once per game build the extractor:

    git clone https://github.com/ladislav-zezula/CascLib && cmake -S CascLib -B CascLib/build \
        -DCASC_BUILD_SHARED_LIB=ON && make -C CascLib/build
    g++ -O2 -o casc_extract tools/casc_extract.cpp -ICascLib/src -LCascLib/build -lcasc \
        -Wl,-rpath,$PWD/CascLib/build
    python3 -E tools/terrain.py "<World of Warcraft folder>" ./casc_extract <cache>/terrain/<build>
 Nothing of the terrain is kept in the repo: only what is derived from
it per zone (a grid of where one can go) and per node (in a cave or not) goes into
recipe_sources.lua."""
import os
import struct
import subprocess

import numpy as np

TILE = 1600 / 3.0      # yards a terrain tile is across
STEP = TILE / 128      # yards between two heights
STEEP = 1.19           # the rise over the run past which nobody walks: 50 degrees
DEEP = 3.0             # yards of water over the ground past which one swims
CAVE = 4.0             # yards under the ground past which a node is in a cave
WDT = {0: 775971, 1: 782779}  # Map.WdtFileDataID of Eastern Kingdoms and Kalimdor


def chunks(data, start=0):
    at = start
    while at + 8 <= len(data):
        size = struct.unpack_from("<I", data, at + 4)[0]
        yield data[at:at + 4], at + 8, size
        at += 8 + size


def parse_tile(data):
    """A terrain tile's heights at its 129 x 129 corners, the water level over each of
    its 128 x 128 squares (NaN where dry), and the area (AreaTable) of each of its 16 x 16
    chunks."""
    heights = np.full((129, 129), np.nan, np.float32)
    water = np.full((128, 128), np.nan, np.float32)
    areas = np.zeros((16, 16), np.uint32)
    for magic, at, size in chunks(data):
        if magic == b"KNCM":
            _, column, row = struct.unpack_from("<III", data, at)
            base = struct.unpack_from("<f", data, at + 0x70)[0]
            areas[row, column] = struct.unpack_from("<I", data, at + 0x34)[0]
            for inner, inner_at, _ in chunks(data[at:at + size], 128):
                if inner == b"TVCM":
                    values = np.frombuffer(data, "<f4", 145, at + inner_at)
                    outer = np.stack([values[r * 17:r * 17 + 9] for r in range(9)])
                    heights[row * 8:row * 8 + 9, column * 8:column * 8 + 9] = outer + base
                    break
        elif magic == b"O2HM":
            for index in range(256):
                offset, layers, _ = struct.unpack_from("<III", data, at + index * 12)
                for layer in range(layers):
                    _, _, low, high, x, y, wide, tall, bitmap, _ = struct.unpack_from(
                        "<HHffBBBBII", data, at + offset + layer * 24)
                    for dy in range(tall):
                        for dx in range(wide):
                            bit = dy * wide + dx
                            if bitmap and not data[at + bitmap + bit // 8] >> (bit % 8) & 1:
                                continue
                            r, c = index // 16 * 8 + y + dy, index % 16 * 8 + x + dx
                            if np.isnan(water[r, c]) or high > water[r, c]:
                                water[r, c] = high
    return heights, water, areas


def build_terrain(game_root, product, extractor, cache):
    """Reads both continents' terrain out of the game into cache/map<N>.npz, once."""
    os.makedirs(cache, exist_ok=True)
    raw = os.path.join(cache, "raw")
    os.makedirs(raw, exist_ok=True)

    def extract(ids):
        subprocess.run([extractor, f"{game_root}*{product}", raw], input=" ".join(map(str, ids)),
                       text=True, check=True)

    extract(WDT.values())
    for place, wdt in WDT.items():
        with open(os.path.join(raw, str(wdt)), "rb") as handle:
            data = handle.read()
        tiles = {}
        for magic, at, size in chunks(data):
            if magic == b"DIAM":
                ids = struct.unpack_from("<%dI" % (size // 4), data, at)
                tiles = {(i % 64, i // 64): ids[i * 8] for i in range(4096) if ids[i * 8]}
        extract(tiles.values())
        out = {}
        for (x, y), file_id in tiles.items():
            with open(os.path.join(raw, str(file_id)), "rb") as handle:
                out[f"h_{x}_{y}"], out[f"w_{x}_{y}"], out[f"a_{x}_{y}"] = parse_tile(handle.read())
        np.savez_compressed(os.path.join(cache, f"map{place}.npz"), **out)
    for name in os.listdir(raw):
        os.remove(os.path.join(raw, name))
    os.rmdir(raw)


class Terrain:
    """One continent's ground. Rows run south (world x falling), columns east (world y falling)."""

    def __init__(self, path):
        self.file = np.load(path)
        self.tiles = {}

    def tile(self, column, row):
        key = (column, row)
        if key not in self.tiles:
            name = f"h_{column}_{row}"
            self.tiles[key] = (self.file[name], self.file[f"w_{column}_{row}"],
                               self.file[f"a_{column}_{row}"]) if name in self.file.files else None
        return self.tiles[key]

    def height(self, x, y):
        """How high the ground is at a world position; None off the map."""
        across, down = 32 - y / TILE, 32 - x / TILE
        tile = self.tile(int(across), int(down))
        if tile is None:
            return None
        c, r = (across - int(across)) * 128, (down - int(down)) * 128
        c0, r0 = min(int(c), 127), min(int(r), 127)
        a, b = c - c0, r - r0
        h = tile[0]
        return float(h[r0, c0] * (1 - a) * (1 - b) + h[r0, c0 + 1] * a * (1 - b)
                     + h[r0 + 1, c0] * (1 - a) * b + h[r0 + 1, c0 + 1] * a * b)

    def in_cave(self, x, y, z):
        ground = self.height(x, y)
        return ground is not None and z < ground - CAVE

    def window(self, x0, y0, x1, y1):
        """The heights and water over a rectangle of the world (x0 < x1, y0 < y1), the
        world position of each height, and the area each is in."""
        r0, r1 = int((32 * TILE - x1) / STEP), int((32 * TILE - x0) / STEP) + 1
        c0, c1 = int((32 * TILE - y1) / STEP), int((32 * TILE - y0) / STEP) + 1
        heights = np.full((r1 - r0 + 1, c1 - c0 + 1), np.nan, np.float32)
        water = np.full(heights.shape, np.nan, np.float32)
        areas = np.zeros(heights.shape, np.uint32)
        for row in range(r0 // 128, r1 // 128 + 1):
            for column in range(c0 // 128, c1 // 128 + 1):
                tile = self.tile(column, row)
                if tile is None:
                    continue
                # The part of this tile's 129 x 129 corners inside the window.
                ra, rb = max(r0, row * 128), min(r1, row * 128 + 128)
                ca, cb = max(c0, column * 128), min(c1, column * 128 + 128)
                heights[ra - r0:rb - r0 + 1, ca - c0:cb - c0 + 1] = tile[0][ra - row * 128:rb - row * 128 + 1,
                                                                             ca - column * 128:cb - column * 128 + 1]
                wet = np.full((129, 129), np.nan, np.float32)
                for dr in (0, 1):      # a square's water stands over its four corners
                    for dc in (0, 1):
                        part = wet[dr:dr + 128, dc:dc + 128]
                        wet[dr:dr + 128, dc:dc + 128] = np.fmax(part, tile[1])
                water[ra - r0:rb - r0 + 1, ca - c0:cb - c0 + 1] = wet[ra - row * 128:rb - row * 128 + 1,
                                                                      ca - column * 128:cb - column * 128 + 1]
                # A chunk is eight squares across; the tile's last corners take the last chunk's.
                of = np.pad(np.kron(tile[2], np.ones((8, 8), np.uint32)), ((0, 1), (0, 1)), mode="edge")
                areas[ra - r0:rb - r0 + 1, ca - c0:cb - c0 + 1] = of[ra - row * 128:rb - row * 128 + 1,
                                                                     ca - column * 128:cb - column * 128 + 1]
        xs = 32 * TILE - (np.arange(r0, r1 + 1)) * STEP
        ys = 32 * TILE - (np.arange(c0, c1 + 1)) * STEP
        return heights, water, xs, ys, areas

    def shores(self, rect):
        """Where each area's water is on a rectangle of the world: area -> the world x and y
        of its wet corners that touch dry ground, else of all its wet corners."""
        heights, water, xs, ys, areas = self.window(*rect)
        wet = water > heights
        dry = ~np.isnan(heights) & ~wet
        beside = np.zeros(wet.shape, bool)
        beside[1:, :] |= dry[:-1, :]
        beside[:-1, :] |= dry[1:, :]
        beside[:, 1:] |= dry[:, :-1]
        beside[:, :-1] |= dry[:, 1:]
        inside = ((xs >= rect[0]) & (xs <= rect[2]))[:, None] & ((ys >= rect[1]) & (ys <= rect[3]))[None, :]
        out = {}
        for area in np.unique(areas[wet & inside]):
            rows, columns = np.nonzero(wet & inside & beside & (areas == area))
            if not len(rows):
                rows, columns = np.nonzero(wet & inside & (areas == area))
            out[int(area)] = (xs[rows], ys[columns])
        return out

    def walk_grid(self, rect, across, down):
        """Where one can go on a zone's map (rect: x0, y0, x1, y1 of the world), as a grid of
        across x down cells: for each, whether the ground it mostly is joins that of the cell
        east of it (1) and south of it (2). Ground joins where neither the slope between two
        heights is past STEEP nor the water over them past DEEP. One hexadecimal digit a cell,
        row by row."""
        x0, y0, x1, y1 = rect
        heights, water, xs, ys, _ = self.window(x0, y0, x1, y1)
        ground = ~np.isnan(heights) & ~(water - heights > DEEP)
        east = ground[:, :-1] & ground[:, 1:] & (np.abs(heights[:, 1:] - heights[:, :-1]) <= STEEP * STEP)
        south = ground[:-1, :] & ground[1:, :] & (np.abs(heights[1:, :] - heights[:-1, :]) <= STEEP * STEP)
        cell_c = np.floor((y1 - ys) / (y1 - y0) * across).astype(np.int64)
        cell_r = np.floor((x1 - xs) / (x1 - x0) * down).astype(np.int64)
        inside = ((cell_r >= 0) & (cell_r < down))[:, None] & ((cell_c >= 0) & (cell_c < across))[None, :]
        cell = np.where(inside, cell_r[:, None] * across + cell_c[None, :], -1)
        ground &= inside
        # Label the ground within each cell: every height takes the least label it can reach
        # without leaving its cell.
        big = heights.size
        label = np.where(ground, np.arange(big).reshape(heights.shape), big)
        east_in = east & (cell[:, :-1] == cell[:, 1:]) & ground[:, :-1] & ground[:, 1:]
        south_in = south & (cell[:-1, :] == cell[1:, :]) & ground[:-1, :] & ground[1:, :]
        while True:
            before = label.copy()
            pair = np.minimum(label[:, :-1], label[:, 1:])
            label[:, :-1] = np.where(east_in, pair, label[:, :-1])
            label[:, 1:] = np.where(east_in, pair, label[:, 1:])
            pair = np.minimum(label[:-1, :], label[1:, :])
            label[:-1, :] = np.where(south_in, pair, label[:-1, :])
            label[1:, :] = np.where(south_in, pair, label[1:, :])
            if np.array_equal(before, label):
                break
        # A cell's ground is its largest piece.
        main = np.full(across * down, -1, np.int64)
        labels, counts = np.unique(label[ground], return_counts=True)
        cells_of = cell.reshape(-1)[labels]
        for at in np.argsort(counts):  # the largest written last
            main[cells_of[at]] = labels[at]
        is_main = ground & (label == main[np.where(cell >= 0, cell, 0)])
        bits = np.zeros(across * down, np.int64)
        joins = east & is_main[:, :-1] & is_main[:, 1:] & (cell[:, 1:] == cell[:, :-1] + 1)
        bits[np.unique(cell[:, :-1][joins])] |= 1
        joins = south & is_main[:-1, :] & is_main[1:, :] & (cell[1:, :] == cell[:-1, :] + across)
        bits[np.unique(cell[:-1, :][joins])] |= 2
        return "".join("%x" % bit for bit in bits)


if __name__ == "__main__":
    import sys
    build_terrain(sys.argv[1], "wowf", sys.argv[2], sys.argv[3])
