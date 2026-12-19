# AKForeverTargeter

## 0.4.0

- **In a battleground: the other team on the panel.** Walk into Warsong Gulch or Arathi Basin and every
  player of the other team has a row - a click targets that player. The name wears its class's colour, the
  class's icon stands beside it, and the classes that can heal (priest, paladin, shaman, druid) come first,
  with a green "+" before the class. That is told by the class alone: the game keeps everybody's spec to
  itself while the match is on. The key for "any of them" tries the players in that order and passes over
  the dead, so it lands on the first healer-class player who is around and alive.
- **Your team against theirs, by class.** Three small lines above the rows: a column for every class
  either side has, in its colour, with your count and theirs underneath, and "10 v 9" beside the title.
- **In there the panel is about the match.** Of your quests only the PvP quests - what the game tags as
  PvP - keep their rows, below the players; a quest of the world outside or a turn-in for somebody in town
  has none, in Alterac Valley too (`/akt zone off` shows them all). A name you typed in stays on top. A right-click hides a player for this match only - nothing
  about another player is saved. Twenty rows at the most.
- **During a fight** a row cannot be made or removed (they are secure buttons): a player who joins has a
  row when the fight is over, one who left goes dim and says "gone". The team lines follow at once.
- **No player rows or team lines in Alterac Valley**: forty rows are no list. `/akt bg off` leaves every battleground alone.
- The names come from the game's scoreboard, asked for on the moments of a match (a fight starting or
  over, a death, a new target, a node changing hands) and never more than once in five seconds. With the
  scoreboard's Alliance or Horde tab picked the game hands over that side only; the other side then keeps
  the players it was last seen with - the "All" tab shows everybody again.

## 0.3.5

- **The Shaper's Terrace has its rows.** The game calls the dungeon "The Shaper's Terrace"; the list had
  it as "Shaper's Terrace", so the panel showed nothing in there. It is now found by the game's own name
  and number. Its bosses stand in the order you meet them, with Izha'Rel and Tor'Rel added, and King Op is
  listed as the rare it is.
- **A "The" more or less no longer hides a dungeon.** A dungeon whose number is not on the list is found
  by its name whatever the capitals, the spaces around it, or a leading "The".

## 0.3.4

- **Stratholme: Live or Undead, the side you are on.** Like Blackrock Spire's Lower and Upper. Through the
  main gate (King's Square, Market Row, Crusaders' Square, the Scarlet Bastion) the panel keeps Live's six
  bosses with Skul, Hearthsinger Forresten and Postmaster Malown; through the service entrance (Elders'
  Square, the Gauntlet, Slaughter Square, the Slaughter House) it keeps Undead's six bosses with Stonespine
  and the Black Guard Swordsmith. The header says "Live" or "Undead". A boss of one side going down
  decides as well, and the latest sign wins: on a full run the list turns over at the gate between the
  two. Festival Lane, which joins them, changes nothing. Until the game names a room of one side, every
  row shows.

## 0.3.3

- **Blackrock Spire: Lower or Upper, the side you took.** At the entrance every boss and rare of the Spire
  has its row, as before. Step into a room of one side - the game names the room you are in - or kill a
  boss of one side, and only that side's bosses and rares stay: Upper is seven bosses and Jed Runewatcher,
  Lower is nine bosses and seven rares. The header says which side ("Upper" / "Lower"). Walk into the
  other side and the rows follow; a room both sides walk (Hordemar City, the Hall of Blackhand) changes
  nothing. A rare the addon learned in there shows on either side. A `/reload` and the way back after a
  death keep the side; walking in afresh starts with every row again.
- **Rares inside a dungeon: a try at a second way to their names.** Inside a dungeon or raid the game
  names no mob to an addon, in a fight or out of one - so a rare met in there was never learned and a dead
  rare never crossed off (bosses are: the game announces their deaths by name). The addon now asks the
  mob's own tooltip for the name instead: for rares and skull-level mobs only, out of a fight, the look
  after a fight included. Whether the game hands that line out in there is not known yet. If it does not,
  the addon stops asking after twenty-five tries and rares behave as before; the diag report says which
  of the two it was.

## 0.3.2

- **Blackrock Depths: the Shadowforge Flame Keeper has a row of its own**, on top of the dungeon's rows,
  and the **circle** is its marker - always, and nobody else's in there. A corpse is passed over for the
  next name, and the row is never crossed off: the Lyceum is full of them.
- **The rares that were missing.** Blackmaw Hold has five, not one: Tunnelweb Matriarch, Gortek the
  Apprentice, Sabella No-Eyes and Mopes join the Moontouched Wanderer. Krol'dok Stronghold has Kroog.
- **A rare met in a fight is learned when the fight is over.** In combat the game keeps a unit's name to
  itself, so a rare that was first looked at after the pull was never remembered. Your target and your
  group's targets are now looked at again the moment the fight ends.
- **Inside, the dungeon's own rows always fit.** Blackrock Spire has sixteen bosses and eight rares: the
  last rares waited off the panel until bosses died. The dungeon's rows and what you typed are all shown;
  the quest rows take what is left of twenty.

- **One character, one profile - a surname is no realm.** Since 2026-11-23 the game names no realm at
  login for characters it named one for the day before. The addon then took the surname for the realm and
  began a second, empty profile ("Chain - Rain" beside "Chain Rain - Realm"): everything saved for that
  character looked reset. A character is now known by its first and last name and keeps the profile it
  has, whatever the game says about the realm that day. The profile begun in between is folded into it at
  that character's next login: the long-standing one keeps its values, what was only set since fills
  the gaps. The diag report says when the game named no realm.

## 0.3.1

- **The five new dungeons are on the list:** The Drowned City, Krol'dok Stronghold, Alcaz Prison (also
  found by its old name, Alcaz Island Prison), Blackmaw Hold and Shaper's Terrace - their bosses and rares
  as rows the moment you zone in. The names come from the guides written since launch; a name the game
  spells differently gets no target - '/akt hint' puts it right, and say so.

## 0.3.0

- **Ground markers in the marker menu.** The mouse button decides: left-click a cell puts that marker
  over your target's head as before; **middle-click** puts it on the ground - Blizzard's placement circle
  comes up, click where it goes; **right-click** clears both your target's marker and that cell's ground
  marker. The middle cell clears every ground marker on a middle-click, and everything on a right-click.
  Placing goes through Blizzard's own world-marker button action - the same call as the raid frame's
  World Markers menu - so you need to be in a group (leader or assist in a raid). `/akt menu` says
  whether the client runs ground markers at all, and a middle-click that cannot place one says why.
- **Pings in the marker menu.** A row of four ping buttons under the grid - Attack, Warning, On my way,
  Assist - with Blizzard's own ping icons. A ping goes to your target; with no target, to the ground
  under the mouse. If pings are switched off in the game's options, the menu says so.
- **Credit:** the marker menu is inspired by and designed after **DejaMark**.

## 0.2.4

- **Back from a death, the dead stay dead.** A release takes you out to the graveyard, and the run back
  walked into the instance afresh - which cleared the kill marks of the very instance you had died in, so
  every boss you had killed came back to life on the panel. Leaving a dungeon or raid dead or as a ghost is now
  remembered for the character (a /reload on the way keeps it), and walking back into that same instance
  within half an hour goes on with the visit. Entering another instance first, or coming back later, is a
  fresh visit as before. Walking out alive and back in is a fresh visit too: whether the instance was reset
  meanwhile is nothing the client tells an addon.

## 0.2.3

- **Hall of Thanes** (levels 13-18, under Ironforge) and **City of Dalaran** (28-33, through the Underbelly)
  are on the list: Faldrim Anvilmar, Magmatus, Plunder and Durgen Dirgehammer; Atrexis the Grave Knight,
  Arcane Anomaly, Fel Ancient, Unstable Sentinel and Shade of the Archmage in the order they are met, then
  the Mana Wraith, Mana Devourer, Mana Elemental and Arcanic Enigma, with Lyn the Ignored as the rare. Both
  are known by name until their map ids are seen. The Deadmines was on the list all along. The Forever
  dungeons that have not opened yet wait: their bosses are guesses so far, and a guessed row is worse than
  none.

## 0.2.2

- **Ruins of Lordaeron**, Forever's dungeon above the Undercity (levels 15-20), is on the list: The Baron,
  Witherfang, The Abandoned, Bjork, Rath'mael and Viktor the Vile in the order they are met, and the
  Lordaeron Captain, who is not there on every run. Inside, the panel showed nothing of it before.

## 0.2.1

- **The living come first.** A name whose nearest bearer is a corpse no longer counts as found: a row and
  the any-target key let go of it (`/cleartarget [dead]`) and try the next name, so a dead mob at your feet
  does not stand in the way of a living one further down the list - and a corpse is never left targeted
  in place of something alive. What no macro can do is pass over a corpse for a living mob of the *same*
  name: `/targetexact` takes the nearest one.
- **Excavation Site: Wetlands**, Forever's own dungeon, is on the list: Saltspine, Shadetooth, Highland Horror,
  Relic Guardian. (Its bosses are ordinary elites of ordinary level, so the panel could not learn them on
  its own - learning only takes a rare or a skull-level boss.) Known by its name until its map id is seen.
- **A typed name is a `/target`**: the beginning of a name will do. `Defias` in the type-in box finds the
  nearest Defias of any kind; a full name still finds exactly that mob. Everything the addon works out
  itself - a quest's mob, a boss, somebody to hand a quest in to - is still asked for by its exact name.
- **Settings follow the character again.** Client build 1.60.1.70170 (Oct 1 2026) moved a character's
  surname into the realm slot of `UnitName`, so every character started a fresh, empty profile. The profile
  is now keyed by the full name and the realm (`Purrdee Bubson - ClassicBetaPvE`, the spelling the older
  builds saved under) and bound at PLAYER_LOGIN, when the client knows the name for sure, so a cold login no
  longer lands in an `Unknown` profile. Profiles saved under the other spellings are folded into it the
  first time each character logs in: the long-standing profile keeps its values, the others fill its gaps,
  and `/akt diag` says what was adopted.
- The same client build reads saved settings back again, so the saved-settings bridge
  (`tools/Install-SavedStateBridge.ps1`) is no longer needed and `-Remove` takes it out.

## 0.2.0

- **In a dungeon or raid, the bosses and the rare spawns are rows** the moment you zone in, **on top of
  the panel**: a built-in list of the instances with their bosses in order and their known rares
  (`/akt dungeon list` prints it, `/akt dungeon off` turns it off). Inside, the panel is about the
  dungeon and nothing else: of your quests only the dungeon's own get a row, below the bosses - what its
  map carries, or what the client tags as a dungeon or raid quest, since this client will not say which
  map you are on in there. A quest ready to turn in waits outside with its NPC, and a quest after a boss
  takes no second row. Twenty rows fit instead of twelve; `/akt zone off` shows everything. Forever does not load the Adventure Guide, so the client has no list to
  ask; what your group meets corrects and extends it - a rare or a skull-level boss seen on your target,
  under the mouse or on a party member's target is remembered for that instance. A boss that dies is
  crossed off - a line through its name, dimmed, sorted last - so the panel doubles as "what is left";
  heard from the client's encounter events and from a dead boss on anybody's target. A `/reload` keeps
  the marks, walking in afresh clears them. Bosses and rares are marked like quest mobs and join the any-target key after them;
  the markers go to the quest mobs first, and the dead give theirs back.
- **The cave in front of an instance** has rare spawns of its own - Trigore the Lasher and Boahn before
  the Wailing Caverns portal, Marisa du'Paige and the Brainwashed Noble in the mine before the Deadmines,
  Digmaster Shovelphlange in the dig before Uldaman. Out in the world, where the subzone carries the
  instance's name, they are rows after the quest rows.
- The instance is recognised three ways (`IsInInstance`, the instance's own type, a dungeon's world map by
  a listed name); `/akt dungeon list` says which one knew, or - out of any instance - what the client says
  about where you are.
- The end of a flight re-reads the map. In the air the zone events fire at the borders, but landing fires
  none, so the rows of the zone you took off from stayed until the next quest event.
- **Quest hints** for the mobs no tooltip will ever name: Mad Magglish, stealthed in the Wailing Caverns
  cave with the 99-Year-Old Port (the quest is "Trouble at the Docks"), is built in;
  `/akt hint add <quest title or objective> = <mob>` teaches more.
- **A row before you have met him.** A bounty names its mob in the title (`WANTED: Bruuz`) and a trophy
  names its owner (`Besseleth's Fang`; `Serena's Head` in the quest "Serena Bloodfeather"). An objective
  that names nobody gets that name as a guess - the row's tooltip says so - until the mob's own tooltip
  has taught the real one.
- **When more rows want in than fit**, the ones that wait are no longer simply the last in the tracker:
  the quest you picked in the tracker always keeps its rows, the nearest quests stay where the client
  gives distances, and somebody to turn in to gives way before a mob does. The note beside the title
  counts them (`+3 more`).
- **The quest you picked in the tracker is here**, wherever the map puts it.
- **A type-in box at the bottom of the panel**: a name, Enter, and it has a row - on top, marked,
  never cut, wherever you are. Right-click the row to take it off; `/akt add`, `/akt remove`, `/akt typed`,
  `/akt typein off`.
- `/akt diag`: the report you asked for is kept (the one taken at logout, with the world already coming
  down, goes beside it), and it carries the panel's last pass quest by quest - here or not and why, what
  each objective names, which rows did not fit.

## 0.1.0 - first public release

For **World of Warcraft: Forever** (1.60.1, Interface 16001).

A small "Targets of interest" panel beside the quest tracker: one row for every mob your tracked quests
want, each a secure button that targets it - and, with marking on, marks it - in and out of combat.

- Rows for the mobs of your **kill objectives** (from the objective's own wording, in any language the
  client speaks), the mobs **learned from tooltips** for collect objectives, and - for a quest ready to
  turn in - its **quest giver**, remembered as you accepted the quest. Optionally the zone's **flight
  master** (`/akt flightmaster on`), learned when you open the taxi map.
- **One key** (Key Bindings > AddOns > AKForeverTargeter) targets whichever of them is around, in the
  panel's order, skull then cross.
- A **marker menu** at the mouse on a secure key, respecting your own keybinding; `/akt mark off` if
  the rows should only target.
- **Right-click a row** to hide it, Shift + right-click to put it last; a right-click on the panel
  brings every hidden row back. A note beside the title counts what is hidden or waiting in another
  zone (`/akt zone off` shows them all).
- The panel wears Blizzard's own tooltip backdrop, is dragged by its title, and remembers its place -
  through the saved-settings bridge this beta client needs.
- Nothing of Blizzard's is re-parented, hidden or unregistered; protected frames are only ever anchored
  to the screen and to our own panel, which is what this client allows.
- `/akt` lists the commands; `/akt diag` writes a report for bug reports.
