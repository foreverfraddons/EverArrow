# StairsWorld.lua: how the stairs were found (2026-12-27)
Everything comes out of WoW Forever's own files (wago.tools, build 1.60.1.71619) and ForeverDB's walking map. Nothing is guessed (ForeverDB's rule).
1. `s1.py`: every model placed on the two continents (WDT, obj0). Needs `listfile.csv` (wowdev/wow-listfile) for the names. `s1c.py`, `get.py`: helpers.
2. `s2.py`: the buildings' groups, materials, doodads.
3. `s3.py` (`flights.py`): real steps in a building's model - level treads, each a riser (0.08 - 0.75 yd) above the last and moving on, 5 or more.
4. `s4.py`: placed in the world, 2.4 yd high or more; and what the game itself names stairs (model, or picture on the slope).
5. `s4b.py`, `v.lua`, `s5.py`: each walked on the walking map from its foot to its top. The ones it doesn't climb are left out (list: s5's output).
6. `out.py`: writes the file. `cov.lua`: every flight, up and down, through the addon's own StairWays.lua.
7. `line.lua` (called by out.py): the walking map has a floor within 2 yd under more than 60 % of a flight's own line.
In the file: 1,179 flights of 971 staircases, of 1,539 found. Left out: 213 the walking map doesn't climb, 113 without a floor under their line, 34 that are
less than 2.4 yd high in the end, too steep (a model on its side), there twice, or two flights in one. They may be stairs: it isn't proven. Ramps aren't stairs.
