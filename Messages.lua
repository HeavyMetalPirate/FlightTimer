-- =============================================================================
-- FlightTimer - Messages.lua
-- Arrival chat messages with time-of-day and destination-aware funny quotes.
--
-- Quip selection logic:
--   1. Check for a destination match (substring, case-insensitive).
--   2. Get the time-of-day quip for the current hour band.
--   3. Roll randomly to decide what to show:
--        - Both dest + time quips  (40% chance, when dest match exists)
--        - Dest quip only          (35% chance, when dest match exists)
--        - Time quip only          (25% chance always as fallback)
--   This means repeated flights to the same place feel varied — you won't
--   always see the same line, and sometimes get a double dose of flavour.
-- =============================================================================

FlightTimer.Messages = {}
local M = FlightTimer.Messages

-- ---------------------------------------------------------------------------
-- Time-of-day quips
-- ---------------------------------------------------------------------------

local TIME_QUIPS = {
    { from =  0, to =  4, lines = {
        "The stars keep watch over your landing.",
        "Even the owls are impressed by your nocturnal ambition.",
        "You arrive in the dead of night. Hope you packed a torch.",
        "Most sensible people are asleep right now. Not you.",
        "The gryphon yawns. Professionally.",
        "Somewhere, a rooster is preparing its alarm. Not yet, though.",
        "This hour belongs to rogues, bakers, and apparently you.",
        "The darkness is thick. Good thing you know where you're going. Roughly.",
    }},
    { from =  5, to =  8, lines = {
        "The sun rises to greet you. Early bird catches the quest.",
        "Dawn patrol: accomplished.",
        "The gryphons appreciate a passenger who respects office hours.",
        "Breakfast smells are already drifting from the inn. Priorities.",
        "Dew on the grass, fire in your heart, and a full quest log. Perfect morning.",
        "Up before the vendors. Respect.",
        "The world is quiet at this hour. Enjoy it. It won't last.",
        "First flight of the day. The gryphon seems almost optimistic.",
    }},
    { from =  9, to = 11, lines = {
        "A fine mid-morning arrival. The gryphons approve.",
        "The innkeepers are just unlocking their doors. Impeccable timing.",
        "Morning coffee can wait — adventure cannot.",
        "Peak productivity hours. You waste none of them.",
        "The auction house is warming up. Coincidence?",
        "Mid-morning: the optimal window between 'too early' and 'too late'.",
        "Guards are alert, vendors are stocked, and you are here. Let's go.",
        "The sun is at a very agreeable angle right now.",
    }},
    { from = 12, to = 13, lines = {
        "High noon. Very dramatic. The locals notice.",
        "Lunchtime touchdown. The vendors await your coin.",
        "The sun is at its zenith — much like your efficiency.",
        "Half the day is gone. The other half is yours.",
        "Shadows are at their shortest. So is your patience for travel.",
        "The gryphon master squints against the noon sun. Heroic.",
        "Somewhere, someone is eating a warm meal. Could be you, after this.",
        "High noon. The dramatic music writes itself.",
    }},
    { from = 14, to = 17, lines = {
        "Prime adventuring hours. You waste no time.",
        "The afternoon sun casts a heroic glow on your arrival.",
        "A classic afternoon landing. Nothing suspicious here.",
        "Shadows grow long, but your to-do list grows longer.",
        "Mid-afternoon: the sweet spot between morning enthusiasm and evening exhaustion.",
        "The guards are past their post-lunch slump. Efficient.",
        "Good light for questing. Also for finding things you dropped.",
        "The day stretches ahead of you like a moderately well-designed zone.",
    }},
    { from = 18, to = 20, lines = {
        "Evening descends as you step off the gryphon. Atmospheric.",
        "Golden hour. Quite picturesque, actually.",
        "The taverns are already calling your name.",
        "Day shift guards wave goodbye; night shift eyes you warily.",
        "The light is fading. Good. Fewer witnesses.",
        "Torches are being lit across the settlement. Cozy, if you stop to notice.",
        "The evening crowd is gathering. You are part of the evening crowd now.",
        "Sunset landing. Poetic, almost.",
    }},
    { from = 21, to = 23, lines = {
        "Night falls. Perfect cover for heroic deeds.",
        "The moon lights your onward path.",
        "Late-night arrival. The guards eye you with professional suspicion.",
        "Torches flicker. Mysterious business hours.",
        "The stars are out. So are the things that hunt by starlight. Good luck.",
        "A reasonable hour for unreasonable decisions.",
        "The night shift is never thrilled to see new arrivals. Noted.",
        "Late, but not too late. That's your motto and you're committed to it.",
    }},
}

-- ---------------------------------------------------------------------------
-- Destination quips  (substring match, case-insensitive)
-- Multiple lines per destination — one is chosen at random each time.
-- ---------------------------------------------------------------------------

local DEST_QUIPS = {
    ["orgrimmar"] = {
        "For the Horde! Try not to track mud into the throne room.",
        "The city of red and iron. Try to look like you belong.",
        "Thrall's old desk is still warm. Garrosh has not redecorated. Yet.",
        "The wind carries the smell of steel and ambition. And also pigs.",
        "Welcome to the beating heart of the Horde. Try not to start anything.",
    },
    ["stormwind"] = {
        "The king's city awaits. Try not to cause a scene in the Trade District.",
        "The canals smell better than you'd expect. Marginally.",
        "Stormwind: where everyone is either a hero or a pickpocket. Sometimes both.",
        "The guards nod as you pass. They nod at everyone. It means nothing.",
        "Cathedral bells, cobblestone streets, aggressive auctioneers. Home.",
    },
    ["ironforge"] = {
        "Mind the lava pits. Seriously — not a suggestion.",
        "The Great Forge roars its welcome. Or maybe that's just the forge.",
        "Dwarves do not slow down for arrivals. You will need to dodge.",
        "The ale here is legendary. Your liver is on its own.",
        "Deep in the mountain, where the beer flows and the hammers never stop.",
    },
    ["thunder bluff"] = {
        "The high winds up here are complimentary.",
        "The lifts are working. This is not always the case.",
        "Breathe the air. There is no air quite like Mulgore air.",
        "The elders watch from a respectful distance. They are judging wisely.",
        "A place of peace, tradition, and absolutely terrifying wind near the edges.",
    },
    ["undercity"] = {
        "Smells oddly familiar. Or something.",
        "The Forsaken have their own hospitality. It is an acquired taste.",
        "Green glow, dripping pipes, questionable architecture. Charming.",
        "The Royal Apothecary Society would like a word. Politely decline.",
        "Home of the Forsaken. They didn't choose this city, but they did renovate.",
    },
    ["darnassus"] = {
        "The Kaldorei welcome you. Silently. While judging.",
        "Ancient trees, ancient grudges, ancient grocery prices.",
        "The night elves have been here for ten thousand years. They'll let you know.",
        "Whisper if you can. The trees are listening. They always are.",
        "Beautiful beyond words. The locals are used to it and no longer care.",
    },
    ["exodar"] = {
        "The Draenei nod knowingly at your arrival. Strange architecture, though.",
        "Crystalline spires and gentle humming. Surprisingly soothing.",
        "Everything glows faintly. This is normal. Do not ask why.",
        "The Draenei have seen civilizations rise and fall. They're very calm about yours.",
        "A crashed spaceship turned city. It's holding together better than expected.",
    },
    ["shattrath"] = {
        "City of Light. Neutral ground. The food court is underrated.",
        "Aldor or Scryer? Choose carefully. Or don't. They're both watching.",
        "The naaru hum peacefully overhead. It's actually quite relaxing.",
        "Refugees from a dozen worlds, all crowded into one plaza. Cozy.",
        "Neutral ground means everyone is equally suspicious of you. Progress.",
    },
    ["dalaran"] = {
        "The floating city welcomes another warm body — or cold one, no judgement.",
        "Magic hums through every cobblestone. Also through your teeth, a little.",
        "Mages, arcane experiments, and a surprisingly good cheese shop.",
        "The Violet Citadel looms impressively. It is doing this on purpose.",
        "One of the few cities that could, in theory, fall on you. It won't. Probably.",
        "Ranks of wizards maintain this marvel daily. They look tired.",
    },
    ["booty bay"] = {
        "Watch your pockets. Also your mount. And your dignity.",
        "The Blackwater Raiders run a tight operation. Tight enough to rob you efficiently.",
        "Rum, pirates, and enterprise. Not always in that order.",
        "The docks smell of salt, fish, and broken promises.",
        "Everyone here is on the run from something. No one will ask. No one will tell.",
        "A free port for the free-spirited and the recently wanted.",
    },
    ["gadgetzan"] = {
        "Water is extra. Everything is extra. The Goblins are not sorry.",
        "The heat is free. Everything else will cost you.",
        "A city of commerce in the middle of nowhere. The Goblins planned this.",
        "Gadgetzan: where profit is the only law and the law is loosely enforced.",
        "The auction here has items you won't find anywhere else. Ask no questions.",
    },
    ["everlook"] = {
        "The Goblins here have very reasonable prices. They said so themselves.",
        "Cold, remote, and somehow still profitable. Goblin ingenuity at work.",
        "The wind bites. The prices bite harder.",
        "A trading post at the top of the world, because why not.",
        "Bundle up. The Goblins won't sell you warm clothes at a fair price.",
    },
    ["light's hope"] = {
        "A solemn place. Perhaps stand a bit straighter.",
        "The Argent Dawn holds the line here. They've been holding it a while.",
        "Hope is heavy here. So is the air, and the silence.",
        "Those buried here died so you could arrive safely. Worth a thought.",
        "The chapel bell rings for the living and the dead alike.",
    },
    ["winterspring"] = {
        "Dress warm. That advice was not optional.",
        "The snow is beautiful. The frostbitten toes are less so.",
        "Winterspring: where winter is not just a season, it's a commitment.",
        "The yetis are somewhere out there. They know where you are.",
        "Fresh powder, crisp air, and everything trying to kill you. Classic.",
    },
    ["silithus"] = {
        "Bug country. Welcome to bug country. Try not to become part of the ecology.",
        "The wind here carries sand, regret, and occasionally a scarab.",
        "Silithus: the universe's way of saying 'you didn't have to come here'.",
        "The Old God stirs beneath your feet. It's fine. Walk faster.",
        "A wasteland that somehow still has quests in it. Efficiency.",
    },
    ["moonglade"] = {
        "Nature breathes easier here. You might too.",
        "The druids maintain this peace carefully. Try not to disturb it much.",
        "A place outside time, mostly. Your hearthstone still works though.",
        "Even the moonlight is softer here. Someone arranged it that way.",
        "Sacred ground. The wildlife here is friendly. For now.",
    },
    ["tanaris"] = {
        "Hot, sandy, and full of opportunity. Like a beach, but significantly worse.",
        "The sun here doesn't beat down — it commits.",
        "Sand in everything. Everywhere. Accept it.",
        "Time flows strangely in Tanaris. Also the sand gets everywhere.",
        "Chronological anomalies and dehydration. Tanaris has both.",
    },
    ["feralas"] = {
        "Green as far as the eye can see. The mosquitoes are free of charge.",
        "Ancient trees, ancient ruins, and genuinely impressive humidity.",
        "The giants here are large. This will be relevant soon.",
        "Feralas: where the jungle is alive and the jungle knows it.",
        "The canopy blocks most of the sky. Something moves in the shadows of the leaves.",
    },
    ["un'goro"] = {
        "Watch for craters. And Devilsaurs. Mostly Devilsaurs.",
        "A primordial paradise, provided you're not on the menu.",
        "The plants glow. The ground shakes. A Devilsaur is nearby. All normal.",
        "Un'Goro: where evolution is ongoing and enthusiastic about eating you.",
        "If a Devilsaur looks at you, don't run. You will run anyway. It's fine.",
    },
    ["burning steppes"] = {
        "The smell of sulfur means you've arrived safely. Relatively.",
        "Everything here is either on fire or used to be.",
        "The Blackrock orcs would like you to leave. The dragon is less polite.",
        "Ash falls like snow. It is not festive.",
        "A blasted hellscape with strategic importance. War is strange.",
    },
    ["searing gorge"] = {
        "Hotter than it looks. And it looks very hot.",
        "The Dark Iron dwarves live here by choice. This says something about them.",
        "Lava. Lava everywhere. Mind the lava.",
        "The heat haze makes everything ripple. Including your resolve.",
        "A geological marvel that is also actively trying to cook you.",
    },
    ["plaguelands"] = {
        "Blight in the air, hope in the heart. Wear a scarf.",
        "The land remembers what happened here. So do the dead.",
        "Once farmland. Now a lesson in not inviting undead armies.",
        "The corruption has spread far. Further than people admit.",
        "Heavy skies, heavier silence. Something is always watching.",
    },
    ["wetlands"] = {
        "Everything is wet. This was not a surprise.",
        "The crocodiles here are large and patient. Like the mud, but with teeth.",
        "Damp, grey, and somehow very important strategically.",
        "The Wetlands: where the name is the warning.",
        "Your boots will not recover from this. Accept it early.",
    },
    ["barrens"] = {
        "The Barrens are wide. The chat in the Barrens is wider.",
        "Is the Wailing Caverns to the left or the right? Yes.",
        "Flat, hot, and full of centaur. And chat. Mostly chat.",
        "The roads here are long, straight, and full of opinions.",
        "A thousand kodos can't be wrong. They probably can. Watch out.",
    },
    ["crossroads"] = {
        "The hub of the Barrens. Everything passes through here eventually.",
        "Guard it well. Someone is always trying to raid it.",
        "Crossroads: contested by everyone, beloved by no one, needed by all.",
        "The inn here has seen things. It does not discuss them.",
    },
    ["brackenwall"] = {
        "The ogres here are... conversational. Relatively.",
        "Dustwallow Marsh: where the mud has opinions.",
    },
    ["theramore"] = {
        "Jaina's tower glows in the distance. She's probably reading.",
        "An Alliance island in a hostile sea. The metaphor is intentional.",
        "Order, discipline, and excellent naval positioning.",
        "Theramore stands. For now. History is watching.",
    },
    ["mudsprocket"] = {
        "A goblin outpost in the middle of a swamp. Naturally.",
        "They built this here on purpose. Goblins are confusing.",
    },
    ["freewind post"] = {
        "The Grimtotem tension here is palpable. Step carefully.",
        "High above the Thousand Needles. Don't look down. Actually, look down — it's stunning.",
        "The needles stretch to the horizon. The wind does not care about your schedule.",
    },
    ["thousand needles"] = {
        "The spires rise like ancient fingers pointing at your life choices.",
        "Wind, rock, and Grimtotem. In roughly that order of danger.",
    },
    ["bloodhoof"] = {
        "The ancestral home of the tauren. The grass is genuinely that green.",
        "Mulgore stretches around you like a promise kept.",
        "The wind through the plains sounds like something important being said.",
        "Camp Bloodhoof: where every visitor secretly wants to stay a little longer.",
    },
    ["thunder axe"] = {
        "The Burning Legion's shadow still lingers in Felwood.",
        "Corrupted forests, vigilant watchers, and a very tired cenarion staff.",
    },
    ["talonbranch"] = {
        "The night elves maintain a quiet vigil here. Very quiet.",
    },
    ["felwood"] = {
        "The corruption runs deep in Felwood. Don't drink from the streams.",
        "Even the trees here look like they're having a bad time.",
        "Something ancient and wrong is woven into this forest.",
    },
    ["astranaar"] = {
        "Ashenvale is beautiful. It is also contested. Enjoy both carefully.",
        "Night elf architecture looks effortless. It is not effortless.",
        "The trees here are older than most empires. They know it.",
    },
    ["splintertree"] = {
        "The Horde's foothold in Ashenvale. Contested is putting it mildly.",
        "The lumber operation here has opinions about conservation. Wrong ones.",
    },
    ["ratchet"] = {
        "Neutral port, goblin run, everyone's welcome, everyone's watched.",
        "Ratchet: if Booty Bay and Gadgetzan had a smaller, sweatier cousin.",
        "The goblin harbormaster has seen every kind of trouble. You're Tuesday.",
        "Trade winds, trade goods, and tradeable secrets. Welcome to Ratchet.",
    },
    ["troll"] = {
        "The trolls here have been here longer than most things. They'll remain.",
        "Stranglethorn's trolls are not subtle about their feelings regarding visitors.",
    },
    ["grom'gol"] = {
        "The Horde's toehold in Stranglethorn. It is a very sweaty toehold.",
        "Jungle all around, trolls all around, and a lot of determination.",
        "The drums in the distance are not ceremonial. Probably.",
    },
    ["nethergarde"] = {
        "The Dark Portal looms nearby. The keep watches it constantly.",
        "Standing guard over the end of the world. Steady work.",
        "Nethergarde: where vigilance is not a virtue, it's a survival skill.",
    },
    ["stonard"] = {
        "The Swamp of Sorrows earns its name every day.",
        "The Horde built something here in spite of everything. Admirable.",
        "Mud, misery, and surprisingly good fortifications.",
    },
    ["sentinel hill"] = {
        "Westfall has seen better days. The Defias remember them fondly.",
        "The fields are fallow. The watchtower is not.",
        "Something is wrong with Westfall. Everyone knows it. No one agrees what.",
    },
    ["menethil"] = {
        "The harbor here smells of fish, rain, and old Alliance grief.",
        "Menethil stands at the edge of the Wetlands and the edge of history.",
        "Ships come and go. Some carry supplies. Some carry things best forgotten.",
    },
    ["refuge pointe"] = {
        "Arathi Highlands: wind, stone, and old war.",
        "The Syndicate and the Forsaken both want this region. The Alliance disagrees.",
        "Highland winds cut through everything here. Pack an extra layer.",
    },
    ["revantusk"] = {
        "The Revantusk trolls chose the Horde. It was not a simple choice.",
        "The Hinterlands are disputed by everyone and beloved by very few.",
    },
    ["aerie peak"] = {
        "The Wildhammer dwarves live here because they prefer the sky.",
        "Gryphon breeding, ancient grudges, and excellent views.",
        "Higher than most dwarves prefer, but the Wildhammer are not most dwarves.",
    },
    ["southshore"] = {
        "A quiet harbor town. The Forsaken to the north are not a comfort.",
        "Southshore: where the fish are good and the political situation is not.",
        "The dock creaks in the wind. Gulls circle. Everything seems fine.",
    },
    ["tarren mill"] = {
        "The Forsaken hold Tarren Mill with grim efficiency.",
        "Hillsbrad smells of old conflict and new plans.",
        "The Horde's presence here is a message. Southshore is reading it.",
    },
    ["strahnbrad"] = {
        "The Syndicate's reach extends into the Alterac ruins.",
        "Cold, grey, and full of people with swords and bad intentions.",
    },
    ["chillwind"] = {
        "The edge of the Western Plaguelands. The blight starts just ahead.",
        "Chillwind: where optimism comes to take stock of the situation.",
        "The wind blows south from the Plaguelands. Bring a mask.",
    },
    ["lights hope"] = {
        "The last candle in the darkness of the Plaguelands.",
        "The Argent Dawn does not rest. You can see it in their eyes.",
        "Hope is stubborn here. Against considerable evidence.",
    },
    ["thorium point"] = {
        "The Thorium Brotherhood appreciates coin more than conversation.",
        "Searing Gorge below, Blackrock Mountain above. Lovely neighborhood.",
    },
    ["kargath"] = {
        "Badlands: where the terrain has given up and the dragons are angry.",
        "The Horde outpost here has a view of absolutely nothing pleasant.",
        "Gnolls, dragons, and dwarves. The Badlands lacks for nothing unpleasant.",
    },
    ["uldaman"] = {
        "The titan complex stirs beneath the stone. It has been doing this for ages.",
        "Ancient secrets, trogg infestations, and confused archaeologists.",
    },
    ["fuselight"] = {
        "Goblins, naturally, built a town here because the minerals were good.",
    },
    ["camp taurajo"] = {
        "The Southern Barrens are quieter here. For now.",
        "Tauren hospitality is genuine and the tea is excellent.",
    },
    ["hunter's hill"] = {
        "The hills here are quiet. The wildlife is not.",
    },
    ["emerald sanctuary"] = {
        "The Cenarion Circle tends what remains of Felwood's hope.",
        "Even in corruption, the druids find something worth saving.",
    },
    ["lake kel"] = {
        "The waters of Kel'Theril shimmer with old elven memory.",
        "Something is preserved here that the rest of Winterspring forgot.",
    },
    ["valiance keep"] = {
        "The Alliance pushes into Northrend. The cold pushes back.",
        "Freshly built, already besieged. Northrend welcomes no one warmly.",
        "Ships from Stormwind unload here daily. Morale varies.",
    },
    ["warsong hold"] = {
        "Garrosh's ambition carved this fortress from the Borean Tundra.",
        "The Horde plants its banner in Northrend. The Scourge takes note.",
        "Iron and determination. Garrosh has plenty of both.",
    },
    ["borean tundra"] = {
        "The tundra stretches to the horizon. Something moves on it.",
        "Cold, flat, and contested by forces older than kingdoms.",
        "The wind here has opinions. Negative ones.",
    },
    ["howling fjord"] = {
        "Vrykul territory. They are tall, ancient, and irritable.",
        "The cliffs of the Howling Fjord are genuinely spectacular. The vrykul, less so.",
        "Old Norse everything as far as the eye can see.",
    },
    ["vengeance landing"] = {
        "The Forsaken bring their particular enthusiasm to Northrend.",
        "The Horde's dark fleet has anchored here. The locals are not pleased.",
    },
    ["utgarde"] = {
        "The vrykul citadel looms with a thousand years of architecture and intent.",
    },
    ["the nexus"] = {
        "Malygos's attention is somewhere nearby. This is not comfortable.",
        "Magic saturates the air around Coldarra. Your fillings may tingle.",
    },
    ["sholazar"] = {
        "Warmth in the middle of Northrend. The titans planned this.",
        "Lush, improbable, and full of things that want to eat you warmly.",
        "Sholazar Basin: a pocket of summer in a continent of death.",
    },
    ["zul'drak"] = {
        "The Drakkari sacrifice their own gods to survive. It's not working.",
        "Troll empires fall in ways that echo for centuries.",
        "The ice trolls here are desperate, which makes them more dangerous, not less.",
    },
    ["grizzly hills"] = {
        "Pine forests, Vrykul, and the distant sound of drums.",
        "It smells like a logging camp and an ancient battlefield. Because it is both.",
        "The Grizzly Hills would be beautiful if they weren't trying to kill you.",
    },
    ["crystalsong"] = {
        "The trees here are crystal. The silence here is complete.",
        "Even sound behaves differently in Crystalsong. Notice it.",
        "Below Dalaran, above the madness. A strange in-between place.",
    },
    ["storm peaks"] = {
        "The Sons of Hodir live here. They are not immediately friendly.",
        "The peaks bite with cold and with the wind's specific spite.",
        "Titan architecture looms through the blizzard. It was built to last.",
        "Up here, the world feels like a rough draft.",
    },
    ["icecrown"] = {
        "The Citadel is visible from here. That's intentional.",
        "The Scourge presence increases with every step north.",
        "Cold beyond cold. The Lich King's influence is in the very air.",
        "Everything here serves a single terrible purpose. Don't forget that.",
        "Icecrown: where hope comes to be tested, often fatally.",
    },
    ["argent tournament"] = {
        "The Argent Crusade holds its grand tournament in the shadow of the Citadel. Brave or mad.",
        "Jousting, honor, and a very pointed statement to the Lich King.",
        "Champions gather here. You're one of them now, apparently.",
    },
    ["hrothgar"] = {
        "The edge of the world, roughly. The edge of the campaign, definitely.",
    },
}

-- ---------------------------------------------------------------------------
-- Internal helpers
-- ---------------------------------------------------------------------------

local function getTimeQuip()
    local hour = tonumber(date("%H")) or 12
    for _, band in ipairs(TIME_QUIPS) do
        if hour >= band.from and hour <= band.to then
            local lines = band.lines
            return lines[math.random(#lines)]
        end
    end
    return "Wherever you go, there you are."
end

local function getDestQuip(destination)
    if not destination then return nil end
    local lower = destination:lower()
    for key, lines in pairs(DEST_QUIPS) do
        if lower:find(key, 1, true) then
            return lines[math.random(#lines)]
        end
    end
    return nil
end

-- ---------------------------------------------------------------------------
-- Public API
-- ---------------------------------------------------------------------------

function M:ShowArrival(destination, duration, cost)
    DEFAULT_CHAT_FRAME:AddMessage(string.format(
        "|cFF33CCFFFlightTimer:|r  Welcome to |cFFFFD700%s|r!  "
        .. "Flight time: |cFF00FF00%s|r  •  Cost: %s",
        destination or "your destination",
        FlightTimer:FormatTime(duration),
        FlightTimer:FormatMoney(cost)
    ))

    if not FlightTimer.DB:GetSetting("funnyMessages") then return end

    local destQuip = getDestQuip(destination)
    local timeQuip = getTimeQuip()

    local line
    if destQuip then
        -- Roll: 40% both, 35% dest only, 25% time only
        local roll = math.random(100)
        if roll <= 40 then
            line = destQuip .. "  " .. timeQuip
            FlightTimer:Debug(string.format("Quip roll: %d => both (dest + time)", roll))
        elseif roll <= 75 then
            line = destQuip
            FlightTimer:Debug(string.format("Quip roll: %d => dest only", roll))
        else
            line = timeQuip
            FlightTimer:Debug(string.format("Quip roll: %d => time only", roll))
        end
    else
        line = timeQuip
        FlightTimer:Debug(string.format("Quip roll: no dest match => time only"))
    end

    DEFAULT_CHAT_FRAME:AddMessage("|cFFAAAAFF  " .. line .. "|r")
end