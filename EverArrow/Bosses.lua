-- EverArrow: the bosses of each dungeon / raid, in their order (generated - do not edit). Names and encounter ids: the
-- game's own DungeonEncounter table (build 1.60.1.70245); the creature each one is (its spot, its loot): ForeverDB.
-- [instance] = { { name, creature id (0: not known), encounter id, encounter id, ... }, ... }
local I = EverArrow
I.DBOSSES = {
  [33] = { { "Rethilgore", 3914, 2748 }, { "Razorclaw the Butcher", 3886, 2749 }, { "Baron Silverlaine", 3887, 2750 }, { "Commander Springvale", 4278, 2751 }, { "Odo the Blindwatcher", 4279, 2752 }, { "Fenrus the Devourer", 4274, 2753 }, { "Wolf Master Nandos", 3927, 2754 }, { "Archmage Arugal", 4275, 2755 } },
  [34] = { { "Targorr the Dread", 1696, 2756 }, { "Kam Deepfury", 1666, 2757 }, { "Hamhock", 1717, 2758 }, { "Dextren Ward", 1663, 2759 }, { "Bazil Thredd", 1716, 2760 } },
  [36] = { { "Rhahk'Zor", 644, 2741 }, { "Sneed", 643, 2742 }, { "Miner Johnson", 3586, 3676 }, { "Gilnid", 1763, 2743 }, { "Captain Greenskin", 647, 2744 }, { "Mr. Smite", 646, 2745 }, { "Cookie", 645, 2746 }, { "Edwin VanCleef", 639, 2747 } },
  [43] = { { "Lady Anacondra", 3671, 585 }, { "Lord Cobrahn", 3669, 586 }, { "Kresh", 3653, 587 }, { "Lord Pythas", 3670, 588 }, { "Skum", 3674, 589 }, { "Lord Serpentis", 3673, 590 }, { "Verdan the Everliving", 5775, 591 }, { "Mutanus the Devourer", 3654, 592 } },
  [47] = { { "Roogug", 6168, 2773 }, { "Aggem Thorncurse", 4424, 2774 }, { "Death Speaker Jargba", 4428, 2775 }, { "Overlord Ramtusk", 4420, 2776 }, { "Agathelos the Raging", 4422, 2777 }, { "Charlga Razorflank", 4421, 2778 } },
  [48] = { { "Ghamoo-ra", 4887, 2916, 2761, 2697 }, { "Lady Sarevess", 4831, 2915, 2762, 2699 }, { "Lorgus Jett", 12902, 2913, 2764, 2710 }, { "Old Serra'kis", 4830, 2912, 2765 }, { "Twilight Lord Kelris", 4832, 2911, 2766, 2825 }, { "Baron Aquanis", 12876, 2694 }, { "Aku'mai", 4829, 2910, 2767, 2891 }, { "Gelihast", 6243, 2704, 2914, 2763 } },
  [70] = { { "Revelosh", 6910, 547 }, { "The Lost Dwarves", 6906, 548 }, { "Ironaya", 7228, 549 }, { "Obsidian Sentinel", 7023, 1887 }, { "Ancient Stone Keeper", 7206, 551 }, { "Galgann Firehammer", 7291, 552 }, { "Grimlok", 4854, 553 }, { "Archaedas", 2748, 554 } },
  [90] = { { "Grubbis", 7361, 2768, 2925 }, { "Viscous Fallout", 7079, 2769, 2928 }, { "Electrocutioner 6000", 6235, 2770, 2927 }, { "Crowd Pummeler 9-60", 6229, 2771, 2899 }, { "Mekgineer Thermaplugg", 7800, 2772, 2940 }, { "Mechanical Menagerie", 0, 2935 } },
  [109] = { { "Avatar of Hakkar", 8443, 492, 3583, 2956 }, { "Atal'alarion", 8580, 2952, 3582, 2814 }, { "Jammal'an the Prophet", 5710, 488, 3589 }, { "Dreamscythe", 5721, 486, 3588 }, { "Festering Rotslime", 218819, 2953 }, { "Weaver", 5720, 487, 3587 }, { "Atal'ai Defenders", 0, 2954 }, { "Shade of Eranikus", 5709, 3584, 2959, 493 }, { "Hazzas", 5722, 3585, 491 }, { "Morphaz", 5719, 3586, 490 } },
  [129] = { { "Tuten'kash", 7355, 2780 }, { "Plaguemaw the Rotting", 7356, 2781 }, { "Mordresh Fire Eye", 7357, 2782 }, { "Ragglesnout", 7354, 2783 }, { "Glutton", 8567, 2784 }, { "Amnennar the Coldbringer", 7358, 2785 } },
  [189] = { { "Interrogator Vishas", 3983, 444 }, { "Bloodmage Thalnos", 4543, 2779 }, { "Houndmaster Loksey", 3974, 446 }, { "Arcanist Doan", 6487, 447 }, { "Herod", 3975, 448 }, { "High Inquisitor Fairbanks", 4542, 449 }, { "High Inquisitor Whitemane", 3977, 450 } },
  [209] = { { "Hydromancer Velratha", 7795, 593 }, { "Gahz'rilla", 7273, 594 }, { "Antu'sul", 8127, 595 }, { "Theka the Martyr", 7272, 596 }, { "Witch Doctor Zum'rah", 7271, 597 }, { "Nekrum Gutchewer", 7796, 598 }, { "Shadowpriest Sezz'ziz", 7275, 599 }, { "Chief Ukorz Sandscalp", 7267, 600 } },
  [229] = { { "Highlord Omokk", 9196, 267 }, { "Shadow Hunter Vosh'gajin", 9236, 268 }, { "War Master Voone", 9237, 269 }, { "Mother Smolderweb", 10596, 270 }, { "Urok Doomhowl", 10584, 271 }, { "Quartermaster Zigris", 9736, 272 }, { "Halycon", 10220, 274 }, { "Gizrul the Slavener", 10268, 273 }, { "Overlord Wyrmthalak", 9568, 275 }, { "Pyroguard Emberseer", 9816, 3062 }, { "Warchief Rend Blackhand", 10429, 3063 }, { "The Beast", 10430, 3068 }, { "General Drakkisath", 10363, 3069 }, { "Lord Valthalak", 16042, 3070 } },
  [230] = { { "High Interrogator Gerstahn", 9018, 227 }, { "Lord Roccor", 9025, 228 }, { "Houndmaster Grebmar", 9319, 229 }, { "Ring of Law", 10096, 230 }, { "Pyromancer Loregrain", 9024, 231 }, { "Lord Incendius", 9017, 232 }, { "Warder Stilgiss", 9041, 233 }, { "Fineous Darkvire", 9056, 234 }, { "Bael'Gar", 9016, 235 }, { "General Angerforge", 9033, 236 }, { "Golem Lord Argelmach", 8983, 237 }, { "Hurley Blackbreath", 9537, 238 }, { "Phalanx", 9502, 239 }, { "Ribbly Screwspigot", 9543, 240 }, { "Plugger Spazzring", 9499, 241 }, { "The Vault", 0, 2791 }, { "Ambassador Flamelash", 9156, 242 }, { "The Seven", 9039, 243 }, { "Magmus", 9938, 244 }, { "Princess Moira Bronzebeard", 8929, 2789 }, { "Emperor Dagran Thaurissan", 9019, 2790 } },
  [249] = { { "Onyxia", 10184, 1084 } },
  [289] = { { "Kirtonos", 10506, 2805 }, { "Jandice Barov", 10503, 2804 }, { "Rattlegore", 11622, 2811 }, { "Marduk Blackpool", 10433, 2809 }, { "Vectus", 10432, 2813 }, { "Kormok", 16118, 3055 }, { "Ras Frostwhisperer", 0, 2810 }, { "Instructor Malicia", 10505, 2803 }, { "Doctor Theolen Krastinov", 11261, 2802 }, { "Lorekeeper Polkelt", 10901, 2808 }, { "The Ravenian", 10507, 2812 }, { "Lord Alexei Barov", 10504, 2807 }, { "Lady Illucia Barov", 10502, 2806 }, { "Darkmaster Gandling", 1853, 2801 } },
  [309] = { { "High Priestess Jeklik", 14517, 785 }, { "High Priest Venoxis", 14507, 784 }, { "High Priestess Mar'li", 14510, 786 }, { "Bloodlord Mandokir", 11382, 787 }, { "Edge of Madness", 0, 788 }, { "High Priest Thekal", 14509, 789 }, { "Gahz'ranka", 15114, 790 }, { "High Priestess Arlokk", 14515, 791 }, { "Jin'do the Hexxer", 11380, 792 }, { "Hakkar", 14834, 793 } },
  [329] = { { "Hearthsinger Forresten", 10558, 473 }, { "Timmy the Cruel", 10808, 474 }, { "Malor the Zealous", 11032, 476 }, { "Cannon Master Willey", 10997, 475 }, { "Archivist Galford", 10811, 477 }, { "Balnazzar", 10812, 478 }, { "The Unforgiven", 10516, 472 }, { "Baroness Anastari", 10436, 479 }, { "Nerub'enkan", 10437, 480 }, { "Maleki the Pallid", 10438, 481 }, { "Magistrate Barthilas", 10435, 482 }, { "Ramstein the Gorger", 10439, 483 }, { "Baron Rivendare", 10440, 484 }, { "Black Guard Swordsmith", 11121, 2795 }, { "Crimson Hammersmith", 11120, 2796 }, { "Ezra Grimm", 11058, 2797 }, { "Postmaster Malown", 11143, 2798 }, { "Skul", 10393, 2799 }, { "Stonespine", 10809, 2800 } },
  [349] = { { "Noxxion", 13282, 422 }, { "Razorlash", 12258, 423 }, { "Tinkerer Gizlock", 13601, 427 }, { "Lord Vyletongue", 12236, 424 }, { "Celebras the Cursed", 12225, 425 }, { "Landslide", 12203, 426 }, { "Rotgrip", 13596, 428 }, { "Princess Theradras", 12201, 429 } },
  [389] = { { "Oggleflint", 11517, 2732 }, { "Taragaman the Hungerer", 11520, 2733 }, { "Jergosh the Invoker", 11518, 2734 }, { "Bazzalan", 11519, 2735 } },
  [409] = { { "Lucifron", 12118, 663 }, { "Magmadar", 11982, 664 }, { "Gehennas", 12259, 665 }, { "Garr", 12057, 666 }, { "Shazzrah", 12264, 667 }, { "Baron Geddon", 12056, 668 }, { "Sulfuron Harbinger", 12098, 669 }, { "Golemagg the Incinerator", 11988, 670 }, { "Majordomo Executus", 12018, 671 }, { "Ragnaros", 11502, 672 } },
  [429] = { { "Zevrim Thornhoof", 11490, 343 }, { "Hydrospawn", 13280, 344 }, { "Lethtendris", 14327, 345 }, { "Pusillin", 14354, 2792 }, { "Alzzin the Wildshaper", 11492, 346 }, { "Tendris Warpwood", 11489, 350 }, { "Illyanna Ravenoak", 11488, 347 }, { "Magister Kalendris", 11487, 348 }, { "Immol'thar", 11496, 349 }, { "Prince Tortheldrin", 11486, 361 }, { "Guard Mol'dar", 14326, 362 }, { "Stomper Kreeg", 14322, 363 }, { "Guard Fengus", 14321, 364 }, { "Guard Slip'kik", 14323, 365 }, { "Captain Kromcrush", 14325, 366 }, { "Cho'Rush the Observer", 14324, 367 }, { "King Gordok", 11501, 368 }, { "Lord Hel'nurath", 14506, 2793 }, { "Tsu'zee", 11467, 2794 } },
  [469] = { { "Razorgore the Untamed", 12435, 610 }, { "Vaelastrasz the Corrupt", 13020, 611 }, { "Broodlord Lashlayer", 12017, 612 }, { "Firemaw", 11983, 613 }, { "Ebonroc", 14601, 614 }, { "Flamegor", 11981, 615 }, { "Chromaggus", 14020, 616 }, { "Nefarian", 11583, 617 } },
  [509] = { { "Kurinnaxx", 15348, 718 }, { "General Rajaxx", 15341, 719 }, { "Moam", 15340, 720 }, { "Buru the Gorger", 15370, 721 }, { "Ayamiss the Hunter", 15369, 722 }, { "Ossirian the Unscarred", 15339, 723 } },
  [531] = { { "The Prophet Skeram", 15263, 709 }, { "Silithid Royalty", 15511, 710 }, { "Battleguard Sartura", 15516, 711 }, { "Fankriss the Unyielding", 15510, 712 }, { "Viscidus", 15299, 713 }, { "Princess Huhuran", 15509, 714 }, { "Twin Emperors", 15276, 715 }, { "Ouro", 15957, 716 }, { "C'thun", 0, 717 } },
  [533] = { { "Anub'Rekhan", 15956, 1107 }, { "Grand Widow Faerlina", 15953, 1110 }, { "Maexxna", 15952, 1116 }, { "Noth the Plaguebringer", 15954, 1117 }, { "Heigan the Unclean", 15936, 1112 }, { "Loatheb", 16011, 1115 }, { "Instructor Razuvious", 16061, 1113 }, { "Gothik the Harvester", 16060, 1109 }, { "The Four Horsemen", 16064, 1121 }, { "Patchwerk", 16028, 1118 }, { "Grobbulus", 15931, 1111 }, { "Gluth", 15932, 1108 }, { "Thaddius", 15928, 1120 }, { "Sapphiron", 15989, 1119 }, { "Kel'Thuzad", 15990, 1114 } },
  [2720] = {  },
  [2784] = { { "Grimroot", 226923, 3023 }, { "Destructor's Wraith", 0, 3028 }, { "Zilbagob", 226922, 3029 }, { "Pyranis", 227140, 3030 }, { "Diathorus the Seeker", 6072, 3024 }, { "Hellscream's Phantom", 227028, 3031 }, { "Azgaloth", 232632, 3080 } },
  [2789] = { { "Lord Kazzak", 12397, 3026 } },
  [2791] = { { "Azuregos", 6109, 3027 } },
  [2804] = { { "Prince Thunderaan", 14435, 3079 } },
  [2832] = { { "Emeriss", 14889, 3111 }, { "Lethon", 14888, 3112 }, { "Taerar", 14890, 3113 }, { "Ysondre", 14887, 3114 } },
  [2856] = { { "Balnazzar", 10812, 3185 }, { "Beatrix", 242563, 3187 }, { "Beastmaster", 0, 3196 }, { "Solistrasza", 238954, 3186 }, { "Mason", 0, 3197 }, { "Reborn Council", 0, 3188 }, { "Lillian Voss", 0, 3190 }, { "Caldoran", 0, 3189 } },
  [2875] = { { "Harbinger of Sin", 237964, 3141 }, { "Creeping Malison", 238024, 3146 }, { "Three Little Wolves", 0, 3144 }, { "Dark Rider", 218931, 3145 }, { "Kharon", 237374, 3143 }, { "Unk'omon", 238678, 3152 }, { "Hans and Greta", 0, 3168 }, { "The Ugly Goblin", 0, 3169 }, { "Kaigy Maryla", 238233, 3170 }, { "Sairuh Maryla", 238213, 3171 }, { "Barian Maryla", 238234, 3172 } },
  [2921] = { { "Spirit of Mograine", 16775, 3296 } },
  [2959] = { { "Arcane Anomaly", 245999, 3298 }, { "Fel Ancient", 246003, 3299 }, { "Mana Devourer", 246008, 3300 }, { "Mana Elemental", 14689, 3301 }, { "Unstable Sentinel", 246017, 3302 }, { "Shade of the Archmage", 246020, 3303 }, { "Lyn the Ignored", 247032, 3310 }, { "Atrexis the Grave Knight", 247126, 3311 }, { "Mana Wraith", 246931, 3312 } },
  [2970] = { { "Zul'Alai", 258905, 3474 }, { "Var'Taka", 258924, 3475 }, { "Captain Dreadrise", 260042, 3476 }, { "Deathless Guardians", 260213, 3478 }, { "Primeval Elemental", 263886, 3511 }, { "Min'loth the Serpent", 260243, 3479 } },
  -- (in the order the guides go)
  [2974] = { { "Impaan the Imprisoner", 247206, 3316 }, { "Withermaw", 247195, 3315 }, { "Bonesnout the Unbroken", 247198, 3322 }, { "Unbound Spirit", 247231, 3336 }, { "Elder Shaman Bloodmane", 247209, 3327 }, { "Blackmaw Behemoth", 247207, 3323 }, { "Varrox Bleakhoof", 247234, 3334 } },
  [2981] = { { "Bandalar, Summit Guardian", 249790, 3337 }, { "Old Gloomlurker", 250070, 3338 }, { "Time-Lost Battalion", 250081, 3339 }, { "Sylvestris and Stormwraith", 257638, 3340 }, { "Priestess of the Eclipse", 249787, 3341 }, { "The Restoration of Ala'ro", 0, 3342 }, { "Tracker Stillwind", 250074, 3343 }, { "Ancient of Decay", 250076, 3344 }, { "Gharalis the Abyssal", 250075, 3345 }, { "Kathris the Haunted", 250077, 3346 }, { "Council of Thorns", 250080, 3347 }, { "Nythus the Dreambound", 250078, 3348 }, { "The Wild King", 250079, 3349 } },
  [2994] = { { "Overseer Wrex", 255391, 3403 }, { "Tidemistress Ca'zass", 255997, 3410 }, { "Katerina the Cleaner", 257016, 3418 }, { "The Questioner", 256236, 3415 }, { "Blazeroar", 255702, 3409 } },
  [2998] = { { "Saltspine", 260322, 3480 }, { "Shadetooth", 260325, 3481 }, { "Highland Horror", 260808, 3644 }, { "Relic Guardian", 260326, 3482 } },
  -- (in the order of the way through; the Butcher's id from ForeverDB)
  [2999] = { { "Witherfang", 250483, 3353 }, { "The Butcher", 250660, 3355 }, { "Viktor the Vile", 256035, 3411 }, { "The Abandoned", 250631, 3357 }, { "Bjork", 256097, 3412 }, { "Rath'mael", 250657, 3354 }, { "Lordaeron Captain", 255699, 3408 } },
  [3001] = { { "Titanosaur", 253201, 3498 }, { "Ravasaur Hunters", 261811, 3499 }, { "Thunderhoof", 261812, 3500 }, { "Venomridge", 261813, 3501 }, { "Direhorn Matriarch", 262127, 3507 }, { "Cinder", 261974, 3503 }, { "King Op", 261993, 3504 }, { "Snowtalon", 262297, 3597 }, { "Bolt", 262081, 3505 }, { "Vitrix", 272561, 3600 }, { "Nanaya", 261809, 3502 } },
  [3002] = { { "Deathulus", 251615, 3369 }, { "Crushfist Bloodbreaker", 251618, 3371 } },
  [3039] = { { "Slavecrusher Grox", 258966, 3450 }, { "Twilight Commander Zarmok", 258972, 3452 }, { "Handler Ashka", 259281, 3453 }, { "Nar'gurk", 258964, 3449 }, { "Overseer Mugg", 258968, 3451 } },
  [3049] = { { "Archimonde's Fall", 0, 3462 } },
  [3052] = { { "Chillhowl", 0, 3491 }, { "Well of Sorrow", 0, 3483 }, { "Amethrax", 0, 3484 }, { "Khalith the Dreadspinner", 0, 3489 }, { "Elder Tangleclaw", 0, 3486 }, { "Torment of the Sayaad", 259906, 3485 }, { "Del'lynar Songwood", 0, 3487 }, { "Sonya Darkhallow", 0, 3490 }, { "Umbrinoth", 0, 3488 } },
  [3065] = { { "Faldrim Anvilmar", 261306, 3493 }, { "Infurnus", 0, 3495 }, { "Plunder", 261311, 3494 }, { "Durgen Dirgehammer", 261319, 3496 } },
}
-- Bosses nobody's spawn data has yet: about where they are, by hand. { x, y, the area's name } or { hint, part = its place in the row of bosses }: no spot known.
-- Ruins of Lordaeron: the places the published guides describe, found again among the things the game puts there (the hall full of spider
-- eggs, the burned house with the hearth, the statue with candles, the fenced graves); all of them only about right.
I.DBOSSAT = {
  -- the other new dungeons: only where independent guides name the same part of the place (its middle, far: to its edge); the rest: no spot
  [2970] = {
    ["Var'Taka"] = { -13583, 2717, "Deep Archives", far = 180 }, ["Captain Dreadrise"] = { -13050, 2717, "Altar of the Serpent", far = 160 },
    ["Deathless Guardians"] = { -13317, 3150, "Eternal Amphitheater", far = 160 }, ["Min'loth the Serpent"] = { -13317, 3350, "Abyssal Dais", far = 180 },
  },
  [2974] = {
    ["Impaan the Imprisoner"] = { 3350, 3550, "Defiled Peak", far = 160 }, ["Withermaw"] = { 3717, 3383, "Festering Grotto", far = 250 },
    ["Bonesnout the Unbroken"] = { 3383, 3350, "Bonesnout's Thicket", far = 210 },
  },
  [3052] = {
    ["Chillhowl"] = { hint = "In the Shimmering Cavern", part = "Shimmering Cavern" }, ["Well of Sorrow"] = { hint = "In the Fungi Forest", part = "Fungi Forest" },
    ["Amethrax"] = { hint = "In the Lucent Grotto", part = "Lucent Grotto" }, ["Khalith the Dreadspinner"] = { hint = "In the Silken Hollow", part = "Silken Hollow" },
  },
  [2999] = {
    ["Witherfang"] = { 1690, 110, "King's Alley" }, ["The Butcher"] = { 1545, 185, "King's Alley" },
    ["Viktor the Vile"] = { 1497, 376, "Lordamere Overlook" }, ["The Abandoned"] = { 1614, 372, "Market Street" },
    ["Bjork"] = { 1720, 430, "Market Street" }, ["Rath'mael"] = { 1588, 315, "Lordaeron Graveyard" },
    ["Lordaeron Captain"] = { hint = "Rare: west side of the ruins", part = "Rare" },
  },
  -- Excavation Site: Wetlands: the guides agree on the areas (Saltspine goes round the marsh's lake, Shadetooth up and down the Thicket's path, the
  -- Guardian stands in the arena of his site); the middle of each area, far: how far off he may be. The Highland Horror: no spot two of them agree on.
  [2998] = {
    ["Saltspine"] = { -3815, -2115, "Lost Marsh", far = 100 }, ["Shadetooth"] = { -3870, -1850, "Stalker's Thicket", far = 110 },
    ["Highland Horror"] = { hint = "Alliance quest: by the Lost Dig Site", part = "Quest" },
    ["Relic Guardian"] = { -4015, -1870, "Site of the Guardian", far = 60 },
  },
  -- City of Dalaran: the floor each is on and where, as the published guides agree (wowf.io, WoW-Pro, Warcraft Tavern, 2026-12-28); no exact spots known.
  -- (floor: Rooms.lua. The Mana Devourer: at the Violet Hold's entrance or inside it, the guides differ - no floor. Mana Elemental, Mana Wraith: nothing)
  [2959] = {
    ["Atrexis the Grave Knight"] = { hint = "The big ritual circle", part = "Underbelly", floor = 2 },
    ["Lyn the Ignored"] = { hint = "Secret: a summoning circle", part = "Underbelly", floor = 2 },
    ["Arcane Anomaly"] = { hint = "The landing outside the sewers", part = "Dalaran", floor = 3 },
    ["Mana Devourer"] = { hint = "The Violet Hold", part = "Violet Hold" },
    ["Fel Ancient"] = { hint = "The square in the middle", part = "Dalaran", floor = 3 },
    ["Unstable Sentinel"] = { hint = "The shopping streets in the west", part = "Dalaran", floor = 3 },
    ["Shade of the Archmage"] = { hint = "Top of the Citadel: Modera's portal", part = "Purple Parlor", floor = 4 },
  },
}
