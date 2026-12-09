-- Dungeons: the bosses and rare spawns of the instance you are in, as rows of the panel - there the moment
-- you zone in, each a secure /targetexact button like a quest row, with a marker.
--
-- WHERE THE NAMES COME FROM. Forever does not load the Adventure Guide, so the client has no boss list to
-- ask. A built-in list covers the dungeons and raids (keyed by the instance's map id, with its name as the
-- fallback), and what your group actually meets corrects and extends it: a rare (UnitClassification rare /
-- rareelite) or a skull-level boss seen on your target, under the mouse or on a party member's target is
-- remembered for that instance - WHERE THE CLIENT NAMES IT, which inside an instance it does not through
-- UnitName (see tooltipName below): in there the list is what counts until the tooltip proves a second
-- way. A 5-man boss with an ordinary level looks like elite trash to an addon, so new dungeons get their
-- bosses through '/akt hint' or the next list.
--
-- DEAD. A listed mob seen dead - targeted, moused over, or on a group member's target, which is all the
-- client lets an addon see - is marked killed for this visit: its row goes dim and sorts last, so the panel
-- doubles as "what is left". A /reload keeps the marks; walking in afresh clears them - but not the way back
-- after a death: a release takes you out to the graveyard, and walking back into the instance you died in, within
-- half an hour, is the same visit.
--
-- WHERE YOU ARE is asked three ways, because a beta client need not agree with itself: IsInInstance(), the
-- instance's own type from GetInstanceInfo(), and the world map under your feet (a DUNGEON's map by a name
-- on the list). What the client said is logged whenever the answer changes (dungeon_where), and
-- '/akt dungeon list' prints it when the answer is "nowhere".
--
-- THE CAVE IN FRONT of an instance is not the instance: out in the world, where the subzone carries the
-- instance's name, its own rare spawns are rows - after the quest rows, as extras.
--
-- A MOB WORTH A ROW OF ITS OWN (`mobs` in the list: kind "special") is neither boss nor rare: trash the run
-- turns on, like the torch bearers of the Lyceum. It sits on top of the dungeon's rows, may name the marker
-- that is its own (nobody else gets that one in there), and is never crossed off - there are many of them.
--
-- AN INSTANCE WITH TWO WAYS THROUGH (`wings` in the list: Blackrock Spire's Lower and Upper, Stratholme's
-- Live and Undead) shows the side
-- you took and nothing of the other: its bosses and its rares. Which side is read from where you walk - the
-- client names the room you are in, in there too - and from a boss of one side going down; the latest of the
-- two decides. At the entrance, and in a room both sides share, nothing changes: every row until you chose.
-- A fresh visit starts undecided again.
--
-- Rules as everywhere in this addon: only reads on units, every answer through the secret check, nothing
-- protected touched here (Panel.lua places the rows, out of combat).
local _, ns = ...

local Dungeons = {}
ns.Dungeons = Dungeons

-- instance map id -> what lives there. Names are the client's English names, exact: /targetexact needs them.
local INSTANCES = {
    [389] = { name = "Ragefire Chasm",
        bosses = { "Oggleflint", "Taragaman the Hungerer", "Jergosh the Invoker", "Bazzalan" }, rares = {} },
    [43] = { name = "Wailing Caverns",
        bosses = { "Lady Anacondra", "Lord Cobrahn", "Kresh", "Lord Pythas", "Skum", "Lord Serpentis", "Verdan the Everliving", "Mutanus the Devourer" },
        rares = { "Deviate Faerie Dragon" } },
    [36] = { name = "The Deadmines",
        bosses = { "Rhahk'Zor", "Sneed's Shredder", "Sneed", "Gilnid", "Mr. Smite", "Captain Greenskin", "Edwin VanCleef", "Cookie" },
        rares = { "Miner Johnson" } },
    [33] = { name = "Shadowfang Keep",
        bosses = { "Rethilgore", "Razorclaw the Butcher", "Baron Silverlaine", "Commander Springvale", "Odo the Blindwatcher", "Fenrus the Devourer", "Wolf Master Nandos", "Archmage Arugal" },
        rares = { "Deathsworn Captain" } },
    [48] = { name = "Blackfathom Deeps",
        bosses = { "Ghamoo-ra", "Lady Sarevess", "Gelihast", "Lorgus Jett", "Baron Aquanis", "Twilight Lord Kelris", "Old Serra'kis", "Aku'mai" }, rares = {} },
    [34] = { name = "The Stockade",
        bosses = { "Targorr the Dread", "Kam Deepfury", "Hamhock", "Bazil Thredd", "Dextren Ward" }, rares = { "Bruegal Ironknuckle" } },
    [90] = { name = "Gnomeregan",
        bosses = { "Grubbis", "Viscous Fallout", "Electrocutioner 6000", "Crowd Pummeler 9-60", "Mekgineer Thermaplugg" }, rares = { "Dark Iron Ambassador" } },
    [47] = { name = "Razorfen Kraul",
        bosses = { "Roogug", "Aggem Thorncurse", "Death Speaker Jargba", "Overlord Ramtusk", "Agathelos the Raging", "Charlga Razorflank" },
        rares = { "Blind Hunter", "Earthcaller Halmgar" } },
    [189] = { name = "Scarlet Monastery",
        bosses = { "Interrogator Vishas", "Bloodmage Thalnos", "Houndmaster Loksey", "Arcanist Doan", "Herod", "High Inquisitor Fairbanks", "Scarlet Commander Mograine", "High Inquisitor Whitemane" },
        rares = { "Ironspine", "Azshir the Sleepless", "Fallen Champion" } },
    [129] = { name = "Razorfen Downs",
        bosses = { "Tuten'kash", "Mordresh Fire Eye", "Glutton", "Plaguemaw the Rotting", "Amnennar the Coldbringer" }, rares = { "Ragglesnout" } },
    [70] = { name = "Uldaman",
        bosses = { "Revelosh", "Baelog", 'Eric "The Swift"', "Olaf", "Ironaya", "Obsidian Sentinel", "Ancient Stone Keeper", "Galgann Firehammer", "Grimlok", "Archaedas" },
        rares = {} },
    [209] = { name = "Zul'Farrak",
        bosses = { "Antu'sul", "Theka the Martyr", "Witch Doctor Zum'rah", "Nekrum Gutchewer", "Shadowpriest Sezz'ziz", "Sergeant Bly", "Hydromancer Velratha", "Gahz'rilla", "Chief Ukorz Sandscalp", "Ruuzlu" },
        rares = { "Dustwraith", "Zerillis", "Sandarr Dunereaver" } },
    [349] = { name = "Maraudon",
        bosses = { "Noxxion", "Razorlash", "Lord Vyletongue", "Celebras the Cursed", "Landslide", "Tinkerer Gizlock", "Rotgrip", "Princess Theradras" },
        rares = { "Meshlok the Harvester" } },
    [109] = { name = "The Temple of Atal'Hakkar",
        bosses = { "Atal'alarion", "Dreamscythe", "Weaver", "Jammal'an the Prophet", "Ogom the Wretched", "Morphaz", "Hazzas", "Avatar of Hakkar", "Shade of Eranikus",
            "Zolo", "Gasher", "Loro", "Hukku", "Zul'Lor", "Mijan" }, rares = {} },
    [230] = { name = "Blackrock Depths",
        bosses = { "Lord Roccor", "High Interrogator Gerstahn", "Houndmaster Grebmar", "Bael'Gar", "Lord Incendius", "Fineous Darkvire", "Warder Stilgiss", "Verek",
            "Pyromancer Loregrain", "General Angerforge", "Golem Lord Argelmach", "Hurley Blackbreath", "Phalanx", "Ribbly Screwspigot", "Plugger Spazzring",
            "Ambassador Flamelash", "Magmus", "Emperor Dagran Thaurissan", "Princess Moira Bronzebeard" },
        rares = { "Panzor the Invincible" },
        -- the Lyceum: two of them carry the torches for the braziers, and the room is full of their kind.
        -- The game spells the name in three words (creature 9956 in the client's own cache, 2026-12-02).
        mobs = { { name = "Shadowforge Flame Keeper", marker = 2, label = "torch", note = "carries a torch for the Lyceum's braziers" } } },
    [229] = { name = "Blackrock Spire",
        bosses = { "Highlord Omokk", "Shadow Hunter Vosh'gajin", "War Master Voone", "Mother Smolderweb", "Urok Doomhowl", "Quartermaster Zigris", "Halycon",
            "Gizrul the Slavener", "Overlord Wyrmthalak", "Pyroguard Emberseer", "Solakar Flamewreath", "Goraluk Anvilcrack", "Warchief Rend Blackhand", "Gyth",
            "The Beast", "General Drakkisath" },
        rares = { "Bannok Grimaxe", "Crystal Fang", "Ghok Bashguud", "Spirestone Butcher", "Spirestone Battle Lord", "Spirestone Lord Magus", "Burning Felguard", "Jed Runewatcher" },
        -- Lower or Upper (the user, 2026-12-03: "when you pick a direction in blackrock spire - lower or upper
        -- it should filter to just those bosses (normal and rare)"). The rooms are the client's own names
        -- (its building-area table, build 71091; it spells Tazz'Alor both ways), and it does name them in
        -- there: "Blackrock Stadium" and "The Rookery" in a saved log of an Upper run. Left out on purpose,
        -- because both sides walk them or nobody could say which side they are on: Hordemar City (it starts
        -- at the entrance), Hall of Blackhand (the entrance hall, and Jed's hall upstairs), The Molten Span.
        wings = {
            { key = "lower", name = "Lower",
                rooms = { "Mok'Doom", "Tazz'Alor", "Tazz'Alaor", "Skitterweb Tunnels", "The Storehouse", "Chamber of Battle", "Halycon's Lair" },
                names = { "Highlord Omokk", "Shadow Hunter Vosh'gajin", "War Master Voone", "Mother Smolderweb", "Urok Doomhowl", "Quartermaster Zigris", "Halycon",
                    "Gizrul the Slavener", "Overlord Wyrmthalak",
                    "Bannok Grimaxe", "Crystal Fang", "Ghok Bashguud", "Spirestone Butcher", "Spirestone Battle Lord", "Spirestone Lord Magus", "Burning Felguard" } },
            { key = "upper", name = "Upper",
                rooms = { "Dragonspire Hall", "Hall of Binding", "The Rookery", "Blackrock Stadium", "The Furnace", "Spire Throne" },
                names = { "Pyroguard Emberseer", "Solakar Flamewreath", "Goraluk Anvilcrack", "Warchief Rend Blackhand", "Gyth", "The Beast", "General Drakkisath",
                    "Jed Runewatcher" } },
        } },
    [429] = { name = "Dire Maul",
        bosses = { "Pusillin", "Zevrim Thornhoof", "Hydrospawn", "Lethtendris", "Alzzin the Wildshaper", "Tendris Warpwood", "Illyanna Ravenoak", "Magister Kalendris",
            "Immol'thar", "Prince Tortheldrin", "Guard Mol'dar", "Stomper Kreeg", "Guard Fengus", "Guard Slip'kik", "Captain Kromcrush", "Cho'Rush the Observer", "King Gordok" },
        rares = { "Tsu'zee", "Skarr the Unbreakable", "Lord Hel'nurath", "Isalien" } },
    [289] = { name = "Scholomance",
        bosses = { "Kirtonos the Herald", "Jandice Barov", "Rattlegore", "Marduk Blackpool", "Vectus", "Ras Frostwhisper", "Instructor Malicia", "Doctor Theolen Krastinov",
            "Lorekeeper Polkelt", "The Ravenian", "Lord Alexei Barov", "Lady Illucia Barov", "Darkmaster Gandling" },
        rares = { "Kormok" } },
    [329] = { name = "Stratholme",
        bosses = { "The Unforgiven", "Timmy the Cruel", "Malor the Zealous", "Cannon Master Willey", "Archivist Galford", "Balnazzar", "Baroness Anastari", "Nerub'enkan",
            "Maleki the Pallid", "Magistrate Barthilas", "Ramstein the Gorger", "Baron Rivendare" },
        rares = { "Skul", "Stonespine", "Hearthsinger Forresten", "Postmaster Malown", "Black Guard Swordsmith" },
        -- Live or Undead (the user, 2026-12-05: "a similar change to stratholme as we did for lbrs/ubrs where
        -- it filters to the side your'e currently on"). One instance behind two doors: the main gate opens
        -- on King's Square, the service entrance on Elders' Square, so the first room the game names is a
        -- side already. The rooms are the client's own names (its building-area table, build 71309) - that
        -- it says them in here as it does in the Spire is not yet seen. Left out on purpose: Festival Lane,
        -- which joins the two sides, and "Stratholme" itself. The postmaster is Live's: three of the six
        -- postboxes stand there, and a group that goes for him from the other side walks into its rooms.
        wings = {
            { key = "live", name = "Live",
                rooms = { "King's Square", "Market Row", "Crusaders' Square", "The Scarlet Bastion", "The Hall of Lights", "The Hoard", "The Crimson Throne" },
                names = { "The Unforgiven", "Timmy the Cruel", "Malor the Zealous", "Cannon Master Willey", "Archivist Galford", "Balnazzar",
                    "Skul", "Hearthsinger Forresten", "Postmaster Malown" } },
            { key = "undead", name = "Undead",
                rooms = { "Elders' Square", "Alonsus Chapel", "The Gauntlet", "Slaughter Square", "The Slaughter House" },
                names = { "Baroness Anastari", "Nerub'enkan", "Maleki the Pallid", "Magistrate Barthilas", "Ramstein the Gorger", "Baron Rivendare",
                    "Stonespine", "Black Guard Swordsmith" } },
        } },
    -- raids
    [249] = { name = "Onyxia's Lair", bosses = { "Onyxia" }, rares = {} },
    [409] = { name = "Molten Core",
        bosses = { "Lucifron", "Magmadar", "Gehennas", "Garr", "Baron Geddon", "Shazzrah", "Sulfuron Harbinger", "Golemagg the Incinerator", "Majordomo Executus", "Ragnaros" }, rares = {} },
    [469] = { name = "Blackwing Lair",
        bosses = { "Razorgore the Untamed", "Vaelastrasz the Corrupt", "Broodlord Lashlayer", "Firemaw", "Ebonroc", "Flamegor", "Chromaggus", "Nefarian" }, rares = {} },
    [309] = { name = "Zul'Gurub",
        bosses = { "High Priestess Jeklik", "High Priest Venoxis", "High Priestess Mar'li", "Bloodlord Mandokir", "Gri'lek", "Hazza'rah", "Renataki", "Wushoolay",
            "Gahz'ranka", "High Priest Thekal", "High Priestess Arlokk", "Jin'do the Hexxer", "Hakkar" }, rares = {} },
    [509] = { name = "Ruins of Ahn'Qiraj",
        bosses = { "Kurinnaxx", "General Rajaxx", "Moam", "Buru the Gorger", "Ayamiss the Hunter", "Ossirian the Unscarred" }, rares = {} },
    [531] = { name = "Temple of Ahn'Qiraj",
        bosses = { "The Prophet Skeram", "Vem", "Lord Kri", "Princess Yauj", "Battleguard Sartura", "Fankriss the Unyielding", "Viscidus", "Princess Huhuran",
            "Emperor Vek'lor", "Emperor Vek'nilash", "Ouro", "C'Thun" }, rares = {} },
    [533] = { name = "Naxxramas",
        bosses = { "Anub'Rekhan", "Grand Widow Faerlina", "Maexxna", "Noth the Plaguebringer", "Heigan the Unclean", "Loatheb", "Instructor Razuvious", "Gothik the Harvester",
            "Thane Korth'azz", "Lady Blaumeux", "Highlord Mograine", "Sir Zeliek", "Patchwerk", "Grobbulus", "Gluth", "Thaddius", "Sapphiron", "Kel'Thuzad" }, rares = {} },
    -- FOREVER'S OWN. Keyed by name until its map id is known (`/akt dungeon list` inside prints it): the
    -- name is the fallback whenever the id means nothing to this list.
    ["Excavation Site: Wetlands"] = { name = "Excavation Site: Wetlands",
        bosses = { "Saltspine", "Shadetooth", "Highland Horror", "Relic Guardian" }, rares = {} },
    -- Ruins of Lordaeron (levels 15-20, above the Undercity): map 2999 on this client (a report of 2026-10-06),
    -- the bosses in the order they are met
    [2999] = { name = "Ruins of Lordaeron",
        bosses = { "The Baron", "Witherfang", "The Abandoned", "Bjork", "Rath'mael", "Viktor the Vile" }, rares = { "Lordaeron Captain" } },
    -- Hall of Thanes (levels 13-18, under Ironforge, the way in from the High Seat): keyed by name until its
    -- map id is seen - the Alliance side has not been walked by this addon yet
    ["Hall of Thanes"] = { name = "Hall of Thanes",
        bosses = { "Faldrim Anvilmar", "Magmatus", "Plunder", "Durgen Dirgehammer" }, rares = {} },
    -- City of Dalaran (levels 28-33, through the Underbelly): the first five in the order they are met, the
    -- other five in no known order yet; Lyn the Ignored is its rare
    ["City of Dalaran"] = { name = "City of Dalaran",
        bosses = { "Atrexis the Grave Knight", "Arcane Anomaly", "Fel Ancient", "Unstable Sentinel", "Shade of the Archmage",
            "Mana Wraith", "Mana Devourer", "Mana Elemental", "Arcanic Enigma" }, rares = { "Lyn the Ignored" } },
    -- THE FIVE THAT OPENED AT LAUNCH (2026-11-04), keyed by name until their map ids are seen. The bosses
    -- from the post-launch guides of 2026-11-13 (warcraft.wiki.gg, Warcraft Tavern, Conquest Capped, All
    -- Things How), the spelling most of them agree on - unproven in the game: a row whose name is off by a
    -- word targets nothing, and '/akt hint' or what your group meets puts it right.
    -- The Drowned City (35-42, Stranglethorn Vale); Umbra, Gill and Braxton are rares that are not always there
    ["The Drowned City"] = { name = "The Drowned City",
        bosses = { "Zul'Alai", "Var'Taka", "Primeval Elemental", "Captain Dreadrise", "Deathless Marrow", "Min'loth the Serpent" },
        rares = { "Umbra", "Gill", '"Pyromancer" Braxton' } }, -- Braxton by one guide only (Warcraft Tavern), quotes and all
    -- Krol'dok Stronghold (40-45, Riverglades; map 3039 on this client); one guide has "Handler Ashka" and
    -- "Overseer Mugg". Kroog is its rare (warcraft.wiki.gg, foreverchanges.pro) - not yet met by this addon.
    ["Krol'dok Stronghold"] = { name = "Krol'dok Stronghold",
        bosses = { "Slavecrusher Grox", "Twilight Commander Zarmok", "War Handler Ashka", "Nar'gurk", "Bossman Toof", "Overlord Mugg" },
        rares = { "Kroog" } },
    -- Alcaz Prison (48-53, Dustwallow Marsh; announced as Alcaz Island Prison): the order is disputed, The
    -- Questioner second by players' reports
    ["Alcaz Prison"] = { name = "Alcaz Prison", aliases = { "Alcaz Island Prison" },
        bosses = { "Overseer Wrex", "The Questioner", "Tidemistress Ca'zass", "Katerina the Cleaner", "Blazeroar" }, rares = {} },
    -- Blackmaw Hold (55-60, Azshara; map 2974 on this client). Five rares, not one: the Wanderer and the
    -- Matriarch are rare elites in the client's own creature cache (2026-12-02), all five were met in there
    -- by the user's shaman, and the guides (Warcraft Tavern, method.gg, foreverchanges.pro) spell them so.
    ["Blackmaw Hold"] = { name = "Blackmaw Hold",
        bosses = { "Withermaw", "Impaan the Imprisoner", "Elder Shaman Bloodmane", "Bonesnout the Unbroken", "Varrox Bleakhoof", "Blackmaw Behemoth", "Unbound Spirit" },
        rares = { "Moontouched Wanderer", "Tunnelweb Matriarch", "Gortek the Apprentice", "Sabella No-Eyes", "Mopes" } },
    -- The Shaper's Terrace (58-60, Un'Goro Crater). The game says "The Shaper's Terrace", map 3001 (the
    -- user's run of 2026-12-06: listed under the guides' "Shaper's Terrace" it showed no row at all). The
    -- order is the Dungeon Journal addon's, and that run agrees as far as it went (Venomridge, then
    -- Thunderhoof - both names as the game's own encounters give them). King Op is that journal's rare.
    -- Izha'Rel and Tor'Rel are one fight of two: their spelling and the fight's name are not yet seen here.
    [3001] = { name = "The Shaper's Terrace", aliases = { "Shaper's Terrace" },
        bosses = { "Titanosaur", "Venomridge", "Thunderhoof", "Direhorn Matriarch", "Cinder", "Bolt", "Snowtalon", "Vitrix",
            "Izha'Rel", "Tor'Rel", "Nanaya" },
        rares = { "King Op" } },
}
Dungeons.INSTANCES = INSTANCES

-- The caves in FRONT of an instance, keyed by the subzone's name. (In the first 0.2.0 these rares sat in
-- the instance's list, where nobody could ever meet them: Trigore the Lasher and Boahn live before the
-- Wailing Caverns portal, not behind it.)
local OUTSIDE = {
    ["Wailing Caverns"] = { name = "Wailing Caverns, outside", bosses = {}, rares = { "Trigore the Lasher", "Boahn" } },
    ["The Deadmines"] = { name = "The Deadmines, outside", bosses = {}, rares = { "Marisa du'Paige", "Brainwashed Noble" } },
    ["Uldaman"] = { name = "Uldaman, outside", bosses = {}, rares = { "Digmaster Shovelphlange" } },
}
Dungeons.OUTSIDE = OUTSIDE

local BY_NAME = {} -- the instance's name is the fallback key, should this client number its maps differently
local BY_LOOSE_NAME = {} -- and the same names as loose() leaves them

-- A name with what guides and the game disagree about taken off: capitals, spaces at either end, a leading
-- "The". (The game's "The Shaper's Terrace" is every guide's "Shaper's Terrace", and on the way in the
-- client's zone text was "Shaper's Terrace " with a space behind.)
local function loose(name)
    local text = name:lower():gsub("^%s+", ""):gsub("%s+$", "")
    return (text:gsub("^the%s+", ""))
end

-- the list's entry for an instance's name: as written, else loosely
local function byName(name)
    if type(name) ~= "string" or name == "" then
        return nil
    end
    return BY_NAME[name] or BY_LOOSE_NAME[loose(name)]
end

for _, data in pairs(INSTANCES) do
    if data.wings then
        -- room -> side, mob -> side, side -> its name: asked on every step, so looked up, not searched
        data.wingOfRoom, data.wingOfName, data.wingName = {}, {}, {}
        for _, wing in ipairs(data.wings) do
            data.wingName[wing.key] = wing.name
            for _, room in ipairs(wing.rooms) do
                data.wingOfRoom[room] = wing.key
            end
            for _, name in ipairs(wing.names) do
                data.wingOfName[name] = wing.key
            end
        end
    end
    BY_NAME[data.name] = data
    BY_LOOSE_NAME[loose(data.name)] = data
    for _, alias in ipairs(data.aliases or {}) do
        BY_NAME[alias] = data -- a name it went by before launch, should the client still call it that
        BY_LOOSE_NAME[loose(alias)] = data
    end
end

-- a client call that may not exist, may error, and may answer with a secret: all its results as a list, or
-- nil. (The game's Lua is 5.1: no table.unpack, no table.pack - hence the varargs.)
local function collect(ok, ...)
    if not ok then
        return nil
    end
    local out = {}
    for i = 1, select("#", ...) do
        local value = (select(i, ...))
        if ns.IsSecret(value) then
            return nil
        end
        out[i] = value
    end
    return out
end

local function many(fn, ...)
    if type(fn) ~= "function" then
        return nil
    end
    return collect(pcall(fn, ...))
end

local function readable(fn, ...)
    local results = many(fn, ...)
    return results and results[1] or nil
end

local function store(key)
    ns.db.dungeons = ns.db.dungeons or {}
    local entry = ns.db.dungeons[key]
    if type(entry) ~= "table" or type(entry.learned) ~= "table" or type(entry.killed) ~= "table" then
        entry = { learned = {}, killed = {} }
        ns.db.dungeons[key] = entry
    end
    return entry
end

-- The side you took, of an instance with two ways through: kept with the visit's kill marks (over a /reload,
-- and on the way back after a death), cleared when a visit starts. True when that changed the answer.
local function takeWing(current, wing, how, what)
    if not (ns.db and current and current.data and current.data.wingName and current.data.wingName[wing]) then
        return false
    end
    local entry = store(current.key)
    if entry.wing == wing then
        return false
    end
    ns:Log("dungeon_wing", { key = current.key, wing = wing, was = entry.wing, how = how, what = what })
    entry.wing = wing
    return true
end

-- the room you stand in, if it belongs to one side only
local function wingOfRoom(current, facts)
    local rooms = current and current.kind ~= "outside" and current.data and current.data.wingOfRoom
    if not rooms then
        return nil
    end
    for _, field in ipairs({ "subzone", "minimap" }) do
        local text = facts[field]
        local wing = type(text) == "string" and rooms[text] or nil
        if wing then
            return wing, text
        end
    end
    return nil
end

-- a boss of one side went down: that is the side you are on
local function wingOfKill(current, name)
    local wing = current.data and current.data.wingOfName and current.data.wingOfName[name]
    if wing then
        takeWing(current, wing, "kill", name)
    end
end

------------------------------------------------------------------------
-- Where you are
------------------------------------------------------------------------
local DUNGEON_MAP = (type(Enum) == "table" and type(Enum.UIMapType) == "table" and Enum.UIMapType.Dungeon) or 4

local function plain(value)
    if ns.IsSecret(value) then
        return nil
    end
    return value
end

-- Everything the client will say about where you are - readable values only, nothing but strings, numbers
-- and booleans (it goes into the log as it is).
function Dungeons:Where()
    local inInstance = many(IsInInstance)
    local info = many(GetInstanceInfo)
    local facts = {
        inInstance = inInstance and inInstance[1] or false,
        kind = inInstance and inInstance[2] or nil,
        name = info and info[1] or nil,
        infoKind = info and info[2] or nil,
        mapID = info and info[8] or nil,
        zone = readable(GetRealZoneText),
        subzone = readable(GetSubZoneText),
        minimap = readable(GetMinimapZoneText),
    }
    if type(C_Map) == "table" then
        local uiMap = readable(C_Map.GetBestMapForUnit, "player")
        if type(uiMap) == "number" then
            facts.uiMap = uiMap
            local mapInfo = readable(C_Map.GetMapInfo, uiMap)
            if type(mapInfo) == "table" then
                facts.mapName, facts.mapType = plain(mapInfo.name), plain(mapInfo.mapType)
            end
        end
    end
    return facts
end

-- { key, name, kind = "party" | "raid" | "outside", data, how } for a dungeon, a raid or the cave in front
-- of one; nil anywhere else (or when the client will not say). `how` names what decided.
function Dungeons:Current(facts)
    facts = facts or self:Where()
    local kind, how
    if facts.inInstance == true and (facts.kind == "party" or facts.kind == "raid") then
        kind, how = facts.kind, "IsInInstance"
    elseif facts.infoKind == "party" or facts.infoKind == "raid" then
        kind, how = facts.infoKind, "GetInstanceInfo" -- IsInInstance said no (or nothing); the instance's own type says yes
    end
    if kind then
        local name, mapID = facts.name, facts.mapID
        local data = (type(mapID) == "number" and INSTANCES[mapID]) or byName(name)
        local key = (type(mapID) == "number" and mapID ~= 0 and tostring(mapID)) or (type(name) == "string" and name ~= "" and name) or nil
        if key then
            return { key = key, name = (data and data.name) or name or ("instance " .. key), kind = kind, data = data, how = how }
        end
    end
    -- neither would say so: a DUNGEON's map under your feet, by a name on the list, is one all the same
    -- (a listed name only - an unlisted map of that type could be anything)
    if facts.mapType == DUNGEON_MAP and byName(facts.mapName) then
        local data = byName(facts.mapName)
        return { key = data.name, name = data.name, kind = "party", data = data, how = "the map" }
    end
    -- out in the world, in the cave in front of one
    for _, field in ipairs({ "subzone", "minimap" }) do
        local text = facts[field]
        local data = type(text) == "string" and OUTSIDE[text] or nil
        if data then
            return { key = "out:" .. text, name = data.name, kind = "outside", data = data, how = "the " .. field }
        end
    end
    return nil
end

local function listed(current, name)
    if not (current and current.data) then
        return nil
    end
    for _, mob in ipairs(current.data.mobs or {}) do
        if mob.name == name then
            return "special"
        end
    end
    for _, boss in ipairs(current.data.bosses or {}) do
        if boss == name then
            return "boss"
        end
    end
    for _, rare in ipairs(current.data.rares or {}) do
        if rare == name then
            return "rare"
        end
    end
    return nil
end

------------------------------------------------------------------------
-- The rows: { { name, kind = "special" | "boss" | "rare", done, source = "list" | "learned",
-- marker, label, note (a special's own) } ... }, current
------------------------------------------------------------------------
function Dungeons:Rows()
    if ns:GetOption("dungeon") == false or not ns.db then
        return nil
    end
    local current = self:Current()
    if not current then
        return nil
    end
    local entry = store(current.key)
    local list, seen = {}, {}
    local function add(name, kind, source)
        if seen[name] then
            return
        end
        seen[name] = true
        list[#list + 1] = { name = name, kind = kind, done = entry.killed[name] and true or false, source = source }
    end
    -- the side you took: what belongs to the other one has no row (what belongs to neither, or was learned
    -- in here, always has)
    local wingOf = current.data and current.data.wingOfName
    local wing = wingOf and current.data.wingName[entry.wing] and entry.wing or nil
    local otherSide = 0
    if wing then
        current.wing, current.wingName = wing, current.data.wingName[wing]
        for name, side in pairs(wingOf) do
            if side ~= wing then
                seen[name] = true
                otherSide = otherSide + 1
            end
        end
    end
    current.otherSide = otherSide
    if current.data then
        for _, mob in ipairs(current.data.mobs or {}) do
            if not seen[mob.name] then
                seen[mob.name] = true
                list[#list + 1] = { name = mob.name, kind = "special", done = false, source = "list",
                    marker = mob.marker, label = mob.label, note = mob.note }
            end
        end
        for _, name in ipairs(current.data.bosses or {}) do
            add(name, "boss", "list")
        end
        for _, name in ipairs(current.data.rares or {}) do
            add(name, "rare", "list")
        end
    end
    -- what was met here: bosses first, then rares, alphabetical (a stable order keeps the macros unchanged)
    local names = {}
    for name in pairs(entry.learned) do
        names[#names + 1] = name
    end
    table.sort(names)
    for _, kind in ipairs({ "boss", "rare" }) do
        for _, name in ipairs(names) do
            if entry.learned[name] == kind then
                add(name, kind, "learned")
            end
        end
    end
    return list, current
end

------------------------------------------------------------------------
-- Learning, and the dead
------------------------------------------------------------------------
-- What the unit is, from what the client will say: "boss" (a raid boss, or skull level), "rare", or nil.
local function kindOf(unit)
    local classification = readable(UnitClassification, unit)
    if classification == "worldboss" then
        return "boss"
    elseif classification == "rareelite" or classification == "rare" then
        return "rare"
    end
    local level = readable(UnitLevel, unit)
    if level == -1 then
        return "boss"
    end
    return nil
end

-- What the looks came to, this session, for the report: learning that never happens (not one rare learned
-- in twenty dungeons, a saved file of 2026-12-03) must be told apart from rares that were never there.
--   units = named, one way or the other; unreadable = never named, which is noUnit (the client would not
--   even say whether there is one) + noName (it would not say who);
--   byTooltip / tooltipAsked / tooltipSecret / tooltipEmpty / tooltipGaveUp: the second way to a name, below;
--   namelessRare / namelessBoss / namelessDead: what the client DID say about a unit it would not name.
local observed = { units = 0, unreadable = 0, noUnit = 0, noName = 0, noKind = 0, rares = 0, bosses = 0, afterFight = 0,
    byTooltip = 0, tooltipAsked = 0, tooltipSecret = 0, tooltipEmpty = 0, tooltipGaveUp = false,
    namelessRare = 0, namelessBoss = 0, namelessDead = 0 }

-- WHO IS IT, WHEN UnitName WILL NOT SAY. Inside a dungeon or raid the client keeps the name of every mob to
-- itself, fight or no fight (its own rule: a unit's identity is secret unless the unit is a player's or in
-- your group; out in the world it names them. Measured 2026-12-03: an Upper Spire run, 4,962 looks, not one
-- name, fifteen of them right after a fight - while quest givers out in the world were named all evening).
-- So in there UnitName alone learns nothing, ever. The unit's own tooltip carries the name as its first
-- line, and whether the client hands THAT to an addon in there is not written anywhere: it is asked, out
-- of a fight only (the look after the fight is the one that matters), for a rare or a skull only (nothing
-- else could be learned), not more than twice a second - and after TOOLTIP_TRIES asks without one name the
-- question is settled for the session. The counters above tell the report which way it went.
local UNIT_NAME_LINE = (type(Enum) == "table" and type(Enum.TooltipDataLineType) == "table" and Enum.TooltipDataLineType.UnitName) or 2
local TOOLTIP_EVERY = 0.5
local TOOLTIP_TRIES = 25
local lastTooltipAsk = nil

local function tooltipName(unit, dead)
    if observed.tooltipGaveUp or type(C_TooltipInfo) ~= "table" or InCombatLockdown() then
        return nil
    end
    local now = GetTime()
    if lastTooltipAsk and now - lastTooltipAsk < TOOLTIP_EVERY then
        return nil
    end
    lastTooltipAsk = now
    observed.tooltipAsked = observed.tooltipAsked + 1
    local name
    local data = readable(C_TooltipInfo.GetUnit, unit)
    local line = type(data) == "table" and type(data.lines) == "table" and data.lines[1] or nil
    if type(line) ~= "table" then
        observed.tooltipEmpty = observed.tooltipEmpty + 1
    elseif ns.IsSecret(line.type) or ns.IsSecret(line.leftText) then
        observed.tooltipSecret = observed.tooltipSecret + 1
    elseif (line.type == nil or line.type == UNIT_NAME_LINE) and type(line.leftText) == "string" and line.leftText ~= "" then
        name = line.leftText
        -- (a corpse may be titled as one: "Corpse of %s")
        if dead and type(CORPSE_TOOLTIP) == "string" and not ns.IsSecret(CORPSE_TOOLTIP) then
            local pattern = "^" .. string.gsub(string.gsub(CORPSE_TOOLTIP, "[%^%$%(%)%.%[%]%*%+%-%?]", "%%%0"), "%%s", "(.+)") .. "$"
            name = string.match(name, pattern) or name
        end
    else
        observed.tooltipEmpty = observed.tooltipEmpty + 1
    end
    if name then
        observed.byTooltip = observed.byTooltip + 1
    elseif observed.byTooltip == 0 and observed.tooltipAsked >= TOOLTIP_TRIES then
        observed.tooltipGaveUp = true
        ns:Log("dungeon_tooltip_names", { asked = observed.tooltipAsked, secret = observed.tooltipSecret, empty = observed.tooltipEmpty, verdict = "no names from tooltips in here" })
    end
    return name
end

function Dungeons:Observe(unit)
    if not ns.db or ns:GetOption("dungeon") == false then
        return
    end
    local current = self.current
    if not current then
        return
    end
    local exists = many(UnitExists, unit)
    if exists == nil then
        observed.unreadable, observed.noUnit = observed.unreadable + 1, observed.noUnit + 1
        return
    end
    if exists[1] ~= true or readable(UnitIsPlayer, unit) == true then
        return
    end
    local name = readable(UnitName, unit)
    if type(name) ~= "string" or name == "" then
        -- the client will not say who: what it does say decides whether the tooltip is worth asking
        observed.noName = observed.noName + 1
        local kind = kindOf(unit)
        local dead = readable(UnitIsDeadOrGhost, unit) == true
        if kind == "rare" then
            observed.namelessRare = observed.namelessRare + 1
        elseif kind == "boss" then
            observed.namelessBoss = observed.namelessBoss + 1
        end
        if dead then
            observed.namelessDead = observed.namelessDead + 1
        end
        name = kind and tooltipName(unit, dead) or nil
        if not name then
            observed.unreadable = observed.unreadable + 1
            return
        end
    end
    observed.units = observed.units + 1
    local entry = store(current.key)
    local known = listed(current, name) or entry.learned[name]
    if known == "special" then
        return -- one of many: nothing to learn, and a dead one crosses nothing off
    end
    local changed = false
    if not known then
        local kind = kindOf(unit)
        if kind == "boss" and current.kind == "outside" then
            kind = nil -- out in the world a skull level is just somebody bigger than you
        end
        if kind then
            entry.learned[name] = kind
            known = kind
            changed = true
            observed[kind == "rare" and "rares" or "bosses"] = observed[kind == "rare" and "rares" or "bosses"] + 1
            ns:Log("dungeon_learned", { key = current.key, name = name, kind = kind })
        elseif many(UnitClassification, unit) == nil then
            observed.noKind = observed.noKind + 1
        end
    end
    if known and not entry.killed[name] and readable(UnitIsDeadOrGhost, unit) == true then
        entry.killed[name] = true
        changed = true
        ns:Log("dungeon_dead", { key = current.key, name = name })
        wingOfKill(current, name)
    end
    if changed and ns.Panel then
        ns.Panel:Sync()
    end
end

-- The client says so itself when a boss goes down: ENCOUNTER_END (success 1) and BOSS_KILL carry the
-- encounter's name, whoever was targeting what. A listed or learned name that matches is crossed off.
function Dungeons:EncounterEnded(encounterName, success)
    if not ns.db or ns:GetOption("dungeon") == false then
        return
    end
    local current = self.current
    if not current or type(encounterName) ~= "string" or encounterName == "" then
        return
    end
    if success ~= nil and success ~= 1 and success ~= true then
        return -- a wipe: nobody is dead but us
    end
    local entry = store(current.key)
    local known = listed(current, encounterName) or entry.learned[encounterName]
    if known and not entry.killed[encounterName] then
        entry.killed[encounterName] = true
        ns:Log("dungeon_dead", { key = current.key, name = encounterName, how = "encounter" })
        wingOfKill(current, encounterName)
        if ns.Panel then
            ns.Panel:Sync()
        end
    elseif not known then
        ns:Log("dungeon_encounter_unlisted", { key = current.key, name = encounterName })
    end
end

-- Walking into an instance starts a visit: the kill marks of the last one are cleared. A /reload or a
-- fresh login inside keeps them. So does COMING BACK AFTER A DEATH (the user, 2026-10-20: "targeter didn't
-- realize we came back into the same instance after dying"): a release takes you out to the graveyard and the
-- run back walks in again, which had wiped the marks of the very instance you died in. Leaving a dungeon or a
-- raid dead or as a ghost is remembered (per character, over a /reload); walking back into that same instance
-- within DEATH_RETURN seconds goes on with the visit. Entering any other instance first ends it. Walking out
-- alive and back in is still a fresh visit: whether the leader reset the instance meanwhile is nothing the
-- client tells an addon.
local DEATH_RETURN = 30 * 60

local function clock()
    return type(time) == "function" and time() or GetTime()
end

local function enteredWorld(event, isInitialLogin, isReloadingUi)
    local facts = Dungeons:Where()
    local current = Dungeons:Current(facts)
    local key = current and current.key or nil
    local moved = key ~= Dungeons.visitKey
    if moved then
        local left, leftKind = Dungeons.visitKey, Dungeons.visitKind
        if left and (leftKind == "party" or leftKind == "raid") and ns.cdb and readable(UnitIsDeadOrGhost, "player") == true then
            ns.cdb.deathReturn = { key = left, at = clock() } -- out by a release: the way back is the same visit
            ns:Log("dungeon_left_dead", { key = left })
        end
        Dungeons.visitKey, Dungeons.visitKind = key, current and current.kind or nil
        if key and not isInitialLogin and not isReloadingUi and ns.db then
            local back = ns.cdb and ns.cdb.deathReturn
            local returning = false
            if current.kind == "party" or current.kind == "raid" then
                returning = type(back) == "table" and back.key == key and type(back.at) == "number" and clock() - back.at <= DEATH_RETURN
                if ns.cdb then
                    ns.cdb.deathReturn = nil -- whichever instance this is, the question is settled
                end
            end
            if returning then
                ns:Log("dungeon_returned", { key = key, name = current.name, after = clock() - back.at })
            else
                store(key).killed = {}
                store(key).wing = nil -- undecided again: every row until you chose
                ns:Log("dungeon_entered", { key = key, name = current.name, kind = current.kind, listed = current.data ~= nil, how = current.how })
            end
        end
    end
    -- what the client said at the moment it mattered: the report's own look is taken at logout, with the
    -- world already coming down (it said "Eastern Kingdoms" in Orgrimmar, 2026-09-28)
    if moved or event == "PLAYER_ENTERING_WORLD" then
        ns:Log("dungeon_where", facts)
    end
    Dungeons.current = current
    -- the room you walked into may be one side's own
    local roomWing, room = wingOfRoom(current, facts)
    local turned = roomWing ~= nil and takeWing(current, roomWing, "room", room)
    -- a subzone changes every few steps: the panel is only asked when that changed the answer
    if ns.Panel and (moved or turned or event ~= "ZONE_CHANGED") then
        ns.Panel:Sync()
    end
end

ns:On("PLAYER_ENTERING_WORLD", enteredWorld)
ns:On("ZONE_CHANGED_NEW_AREA", function()
    enteredWorld("ZONE_CHANGED_NEW_AREA", false, false)
end)
-- the cave in front of an instance is a subzone: walking in and out of it fires these
for _, event in ipairs({ "ZONE_CHANGED", "ZONE_CHANGED_INDOORS" }) do
    ns:On(event, function()
        enteredWorld("ZONE_CHANGED", false, false)
    end)
end

ns:On("UPDATE_MOUSEOVER_UNIT", function()
    Dungeons:Observe("mouseover")
end)
ns:On("PLAYER_TARGET_CHANGED", function()
    Dungeons:Observe("target")
end)
for _, event in ipairs({ "UNIT_HEALTH", "UNIT_FLAGS" }) do
    ns:On(event, function(_, unit)
        if unit == "target" then
            Dungeons:Observe("target")
        end
    end)
end
ns:On("UNIT_TARGET", function(_, unit)
    if type(unit) == "string" and (string.find(unit, "^party%d$") or string.find(unit, "^raid%d+$")) then
        Dungeons:Observe(unit .. "target")
    end
end)
-- IN A FIGHT the client keeps a unit's name to itself, and a rare is seldom looked at before the pull: once
-- the fight is over, whoever is still your target or a group member's - the corpse, as a rule - is looked
-- at again, now with a name.
ns:Listen("COMBAT_END", function()
    if not Dungeons.current then
        return
    end
    observed.afterFight = observed.afterFight + 1
    Dungeons:Observe("target")
    Dungeons:Observe("mouseover")
    for index = 1, 4 do
        Dungeons:Observe("party" .. index .. "target")
    end
    if readable(IsInRaid) == true then
        for index = 1, 40 do
            Dungeons:Observe("raid" .. index .. "target")
        end
    end
end)
ns:On("ENCOUNTER_END", function(_, _, encounterName, _, _, success)
    Dungeons:EncounterEnded(encounterName, success)
end)
ns:On("BOSS_KILL", function(_, _, encounterName)
    Dungeons:EncounterEnded(encounterName, 1)
end)

function Dungeons:Describe()
    local current = self:Current()
    local entry = current and ns.db and ns.db.dungeons and ns.db.dungeons[current.key] or nil
    local learned, killed = {}, {}
    for name, kind in pairs(entry and entry.learned or {}) do
        learned[#learned + 1] = name .. " (" .. kind .. ")"
    end
    for name in pairs(entry and entry.killed or {}) do
        killed[#killed + 1] = name
    end
    table.sort(learned)
    table.sort(killed)
    local info = many(GetInstanceInfo)
    return {
        option = ns:GetOption("dungeon") ~= false,
        current = current and { key = current.key, name = current.name, kind = current.kind, listed = current.data ~= nil, how = current.how } or "not in an instance",
        -- the side taken, of an instance with two ways through ("undecided": every row shows)
        wing = current and current.data and current.data.wings and (entry and entry.wing or "undecided") or nil,
        where = self:Where(), -- (taken at logout, this is the world coming down: the log's dungeon_where entries are the ones to trust)
        instanceInfo = info and { name = info[1], type = info[2], difficultyID = info[3], mapID = info[8] } or "unreadable",
        learned = learned,
        killed = killed,
        known = 0,
        observed = (function()
            local copy = {}
            for key, value in pairs(observed) do
                copy[key] = value
            end
            return copy
        end)(),
        -- what else this client might offer one day
        encounterJournal = type(C_EncounterJournal) == "table" and "C_EncounterJournal present" or "none",
        vignettes = type(C_VignetteInfo) == "table" and "C_VignetteInfo present" or "none",
    }
end

ns:RegisterCommand("dungeon", "'/akt dungeon off': no rows for the instance's bosses and rares, '/akt dungeon on' (default); '/akt dungeon list': what is known about where you are", function(rest)
    local mode = string.lower(rest or "")
    if mode == "on" or mode == "off" then
        ns:SetOption("dungeon", mode == "on")
        ns:Print("dungeon rows", mode == "on" and "on." or "off.")
        if ns.Panel then
            ns.Panel:Sync()
        end
        return
    end
    local rows, current = Dungeons:Rows()
    if not current then
        current = Dungeons:Current()
    end
    if not current then
        -- what the client says, to be read out in a bug report
        local facts = Dungeons:Where()
        ns:Print("not in a dungeon or raid. The client says: in an instance = " .. tostring(facts.inInstance) .. " (" .. tostring(facts.kind)
            .. "); instance '" .. tostring(facts.name) .. "' (" .. tostring(facts.infoKind) .. ", map " .. tostring(facts.mapID)
            .. "); zone '" .. tostring(facts.zone) .. "' / '" .. tostring(facts.subzone)
            .. "'; world map " .. tostring(facts.uiMap) .. " '" .. tostring(facts.mapName) .. "' (type " .. tostring(facts.mapType) .. ").")
        return
    end
    ns:Print(current.name .. (current.data and "" or " (not in the built-in list: what you meet is remembered)")
        .. " - known by " .. tostring(current.how) .. ":")
    if current.data and current.data.wings then
        ns:Print(current.wingName and (current.wingName .. " only - the other side's " .. tostring(current.otherSide) .. " are left out.")
            or "no side taken yet: every row shows until you walk into one side's rooms or one of its bosses dies.")
    end
    for _, row in ipairs(rows or {}) do
        print("   " .. row.name .. " - " .. row.kind .. (row.source == "learned" and ", learned" or "") .. (row.done and ", dead" or ""))
    end
end)
