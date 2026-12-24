# IRONX (8 agents, 2 maps, 13 guns)

A private 5v5 tactical FPS for Android, built in **Godot 4.7** (Mobile renderer).

- **Bot Match** (main menu): full 5v5 on one of two original two-site maps, *Foundry* or *Monsoon* (or a random one), against bots and with bot teammates.
  Swiftplay (first to 5), Standard (first to 13, side swap at 12, overtime win-by-2) or **Blitz** (first to 4,
  swap at 3, sudden death at 3-3; no shop: every round everybody gets the same random gun, light shields and full
  abilities). Deathmatch is the free-for-all (see below).
  Buy phase with spawn barriers, credits economy (win/loss streak/kill/plant bonuses, 9000 cap),
  Core carry/drop/plant (4 s) / defuse (7 s, half-way checkpoint) / detonation, weapon drops,
  spectating teammates after death, minimap, scoreboard, end screen.
- **Play with friends** (same Wi-Fi or the host phone's hotspot): one phone hosts a room with a
  4-letter code; friends join with the code (found automatically on the network), by tapping the room, or by IP.
  The host picks teams, mode and bot difficulty; empty slots become bots. If a friend disconnects, a bot takes over
  their slot, and they can tap **REJOIN THE MATCH** (same name) to get it back as it stands: team, agent, score,
  money, guns, health and ultimate points.
  After the match the host can bring everyone back to the room.
- **Agents** (8): Aria, Blaze (Assault agents) · Major, Vatic (Control agents) · Scout, Tremor (Recon agents) ·
  Shifa, Deon (Anchor agents), each with three abilities (one is the signature) and an ultimate. Every ability has its own icon. Pick your agent in Training (switch any time), in the main menu for bot
  matches, and in the friends lobby (one of each per team). Every agent has the same height and hitboxes.
  Abilities are bought in the buy phase, the signature is free each round, and ultimates charge from kills, deaths,
  plants, defuses and the two ultimate orbs in mid. Bots use abilities too.
- **Training**: unlimited credits (every gun free), targets, strafing bots, wall-penetration test, spray wall, duel bot. Tap II, then **EXIT TRAINING** to leave. A height barrier stops chained Highglides at 4 m
  (`RangeMap.HEIGHT_LIMIT`); matches have no barrier.
- **Opening screen**: the IRONX artwork with the theme music (tap to skip, otherwise 6.5 s). The theme keeps playing
  in the main menu and fades out when you leave it. The artwork is also the app icon
  (`tools/art/build_brand.py` rebuilds the images).

## Open and play on your PC
1. Install **Godot 4.7.2** (standard build, not .NET).
2. Godot → Import → pick this folder's `project.godot` → **Run (F5)**.
3. Desktop test controls: click to capture the mouse, **WASD** move, **Shift** walk,
   **Ctrl/C** crouch, **Space** jump, **LMB** fire, **RMB** aim, **R** reload,
   **1/2/3** or **Q/wheel** switch, **Tab** menu, **Esc** release mouse.
   To try the phone controls on PC: Project → Project Settings → Run → Main Run Args: `--touch`
   and enable *Input Devices → Pointing → Emulate Touch From Mouse*.

## Career (stats, levels, achievements)
Every finished match you play (bot match or with friends; not Training) is saved on your phone in
`user://career.json`. Each phone keeps its own player's record.

- **CAREER • LV n** (main menu, top right) opens your Career:
  - **Overview**: matches and W/L/D, win rate, K/D, kills/deaths/assists, headshot %, damage per round,
    first bloods, plants/defuses, MVPs, aces and 3-kill rounds, most kills in a match, time played.
  - **Agents**, **Guns** (kills and headshot kills per gun, with its icon), **Maps & modes** (win rate on each).
  - **Last matches**: the last 30, with result, score, map, agent, K/D/A, ACS and XP.
  - **Achievements**: 18 to unlock (First Win, Ace, Flawless, Tourist = win on every map, Boar Rush, ...).
- **XP and levels**: a match earns 100 XP, plus 10 a round, 20 a kill, 10 an assist, 30 a plant or defuse,
  200 for a win (80 a draw) and 50 for match MVP (Deathmatch: 15 a kill, 150 for first place). Level 2 needs
  500 XP, each level after 100 more. Titles: Recruit, Operator (5), Veteran (10), Elite (20), Specialist (35),
  Legend (50).
- The results screen shows the XP the match earned, your level bar, LEVEL UP! and new achievements.
- In a room, everyone's level shows next to their name.
- Settings > Profile > RESET CAREER STATS wipes it (tap twice).

## Maps
Two original maps. Pick one (or Random map) under BOT MATCH on the main menu, or in your room as host (everyone
plays the host's pick; it is kept if a friend rejoins).

- **Foundry**: sunny old town. Sites A (west) and B (east), a library courtyard in the middle, mains up both
  sides, bent covered links from the courtyard into each site, heaven paths from the defenders' spawn.
- **Monsoon** (new): rain-washed brick quarter in the late afternoon. Three ways onto each site:
  - A: **A Long** (a straight 8 m lane up the west side, long sightlines), **A Short** (market -> Tea House ->
    up the short -> site, bent so the market can't see the site), and the **A Backstreet** from the defenders' spawn.
  - B: **B Main** -> the covered **Garage** -> **B Gate** (twisty and close-range), the **Spice Arcade** ->
    **B Window** (a narrow 2 m gap into the site's side), and the **B Backstreet**.
  - Middle: the **Market** with a tall shrine (it blocks the long look from the canal down the market lane),
    **Canal Walk** to the defenders, **Market Lane** to the attackers' **Station Yard**.
  - Defenders can set up on both sites, the canal and the arcade in the buy phase, but not reach the market.
  - Monsoon has its own look (red brick, painted plaster, asphalt streets, a low warm sun from the other side, more haze), its own
    baked floor shading, callouts on the minimap and in the kill feed, bot routes and holds, smoke doorways and
    Total Lock doors. Deathmatch works on both.
- All of a map's data (walkable areas, callouts, cover, bot waypoints, holds, doorways, barriers and its look)
  is one dictionary in `scripts/world/maps/map_layouts.gd`; `FoundryMap.use(id)` switches to it before the
  match builds the map. Tests check every Monsoon route, edge and hold, that the market can't see either site,
  that the sites and spawns can't see each other, that the buy-phase barriers hold, and play a full bots-only
  match on it.

## Guns
Ten buyable guns. Prices in credits; damage is body / head per bullet at close range.

| Gun | Type | Price | Notes |
|---|---|---|---|
| Sidekick | Pistol | free | starting sidearm |
| Hush | Pistol | 500 | suppressed |
| Hammer | Revolver | 800 | one-tap head at close range |
| **Hornet** | SMG | 1000 | 16 rounds/s, 20-round mag: the eco gun |
| **Boar** | Shotgun | 900 | 12 pellets a shot; one blast kills up close, weak past ~12 m |
| **Heron** | Marksman | 1100 | bolt-action, 2x scope; head 202 / body 101 |
| Wasp | SMG | 1600 | |
| **Falcon** | Burst rifle | 2100 | 3-round bursts (one tap = one burst; hold to keep bursting), head 115 |
| Kestrel | Rifle | 2900 | suppressed |
| Raptor | Rifle | 2900 | one-tap head at any range |
| **Rhino** | Machine gun | 3200 | 100-round belt, goes through walls; you move ~8% slower holding it |
| Longbow | Sniper | 4700 | |

- A shotgun's 12 pellets fly in a fixed pattern (the crosshair grows to show it), so the host traces exactly the
  pellets your phone showed; all the pellets that hit one player count as one hit, with one sound.
- Bots buy the new guns too: Hornet or Boar on some eco rounds, Wasp / Falcon / Heron / Boar on half buys,
  and sometimes a Falcon or Rhino on a full buy.
- The five new models are CC BY 4.0 Sketchfab models by Bl4ckGh0st (see CREDITS.md), converted by
  `tools/guns/convert_gun.py` (barrel forward, grip and sight markers, one material, 1024 px textures). Their shot
  sounds come from `tools/audio/make_gun_sfx.py`.

## Comms (ping and quick chat)
- The **COMMS** button sits next to the scoreboard button (desktop: hold **T** and move the mouse).
  **Tap** it to ping what you aim at — it becomes **ENEMY SPOTTED** when an enemy is under the crosshair.
  **Hold and slide** toward one of eight choices: ENEMY SPOTTED, GOING HERE, WATCH HERE (pings where you aim),
  NEED BACKUP (a ping on you; the two closest bots come and say so), ROTATE, LET'S GO, GOT IT, NICE ONE (chat).
- Teammates see pings floating in the world (edge arrows when off screen) and on the minimap for 5 s, and every
  comm in the chat feed right of the minimap, with a sound. Comms work between phones; not in Deathmatch.

## Sound
- Every ability has its own sound, heard where it happens by everyone (enemies included), so you can tell
  a smoke from a molly or a flash by ear; an ultimate going up plays a heavy rising swell. Drones buzz while flying.
- Footsteps change with the floor (stone, tile or wood) and other players' running steps are heard from where
  they are. The sounds are synthesized by `tools/audio/make_ability_sfx.py` and `tools/audio/make_ui_sfx.py`
  (free to use); swap any `audio/sfx/*.wav` to change one.

## Match controls
- **BUY** (bottom-left, buy phase only) opens the buy menu. It also opens automatically each round. Tap an item to buy it; tap it again to sell it back.
- **USE** (yellow, appears when possible): hold it to plant on a site with the Core, or to defuse near a planted Core.
  You crouch automatically while planting or defusing (so do bots and friends), and stand up when you let go.
- **TAB**: hold to see the scoreboard. **SWAP** while dead switches which teammate you spectate.
- Desktop: **B** buy, **F** hold to plant/defuse, **Tab** scoreboard, **P** pause.
- Match rules live in `data/modes.json`, and bot difficulty (reaction, aim, headshot rate) is tuned there too.

## Playing with friends
1. Everyone connects to the same Wi-Fi, or turns on the host phone's hotspot and joins it.
2. Host: **PLAY WITH FRIENDS → HOST A ROOM**. The room code and the host's IP appear on screen.
3. Friends: **PLAY WITH FRIENDS → JOIN A ROOM**, then type the code (or tap the room under "Rooms nearby").
   If the room doesn't show up (some routers block discovery), type the host's IP instead.
4. Host: tap names to swap teams, choose the mode, then **START MATCH**.
- The host phone runs the match (the bots too), so keep it plugged in and don't switch apps on it:
  if the host leaves or the app goes to the background for long, the match ends for everyone.
- How it works: the host is authoritative (damage, kills, money, Core, rounds). Phones send their movement,
  shots and purchases; the host checks them and sends the results back.

## Abilities
- Four round icon buttons sit right of centre: three abilities and the gold ultimate. The same icons show in agent
  select, the buy menu and the ability descriptions (`assets/icons/abilities/<agent>_<slot>.png`; the slot letters
  C / Q / E / X are only internal names in the data and in this file). The dots show charges, a number shows the
  recharge time, and the ring on the ultimate fills with ultimate points.
- Throwables fly where you aim. Self abilities (dash, updraft, heal) fire instantly. **Smokes** and **Artillery Strike**
  open the tactical map: tap spots, then CONFIRM. It is the same labelled map as the zoomed minimap (turned the same
  way). A smoke is a solid violet disc at its true size, tagged with its number and place; if it will move into a
  doorway, the disc is drawn there. Your team's smokes also show on the minimap and the zoomed map. Smokes in the
  world are completely solid and only turn see-through while they fade out (last 0.6 s).
- **Recon Drone**: you fly it yourself for 4 s (move to fly, look to turn), FIRE tags an enemy; your body stays put
  and can be shot. It ends early if shot down.
- **Healing Orb** heals the teammate you aim at, or yourself. **Resurrection** revives the fallen teammate you aim at.
- **Flashes** (Flashorb, Shatterflash): when a flash pops, each player in range with a clear view of it (walls and smokes
  block it) is blinded. Looking straight at it gives the full blind, seeing it from the side a shorter one, the edge of
  vision a quick white-out, and facing away nothing. Nobody is immune: your own flash blinds you too, and teammates, if you look at it.
  Blinded bots lose track of everyone and stop shooting.
- **Teleports** (Foresight, Prophecy Gate, Zap Rift) have three timed phases, set in `data/agents.json`:
  wind-up (still at the start, CAN be shot, can't shoot) -> transit (invisible, no hitboxes, CAN'T be hit) ->
  arrival (CAN be hit again, can't shoot until it ends). Everyone sees a marker at the destination.
  Foresight: 0.5 s / 0.4 s / 0.3 s. Prophecy Gate: 1.6 s / 0.5 s / 0.6 s.
- **Watcher** (Deon's trap): spots an enemy within 7 m in its line of sight, arms for 0.5 s, then slows (50%, 6 s)
  and reveals them. It has 20 HP, so shoot it to destroy it. Press its button again within 5 m to pick it back up (charge
  returned). The button lights up and says PICK UP when you're close enough (PLACED when you're not). Once it has
  spotted someone, or been destroyed, it can't be picked up.
- **Map**: every way onto a site (main choke, link, heaven path) is 8 m wide, exactly one controller smoke.
  Both teams start in their own spawn room behind their own barriers (red for attackers, blue for
  defenders) and leave when the round starts.
- **Bot agent picks**: bots look at the team's composition and take the roles it's missing
  (e.g. two duelists + a controller → the bots take a sentinel and an initiator). A solo player
  keeps his pick and the bots fill a duelist/controller/initiator/sentinel around him.
- **In a friends room** each agent can be picked once per team: a teammate's pick is crossed out
  with their name on it (the other team can still pick it).
- **Recoil**: the first bullet of a burst has no recoil and goes exactly to the crosshair (only the
  small standing spread). Each next bullet climbs; pause briefly and the gun resets. A Raptor tapped
  about 3 times a second fires every shot as a "first shot"; 3-round bursts need a ~0.6 s pause.
  **Crosshair follows spray** (Settings > Controls, or Training's pause menu; off by default): the crosshair, sight dot
  and scope climb and drift with the spray, to where the next bullet will go (random wobble and spread still apply).
  Only attackers can pick up or plant the spike.
- **Zap Rift**: tap once to hold the rift, tap again to place it at your feet. From up to 20 m away, tap to teleport
  to it, once every 30 s. Within 2.5 m, tap to pick it up and place it again. The button says what a tap will do
  (HOLD / PLACE / TELEPORT / PICK UP / TOO FAR). It works before the round, where it recharges in 3 s.
- **Shatterflash** needs a wall: the charge sticks to it, the far side glows as it builds up, then it bursts out the
  far side. Flashes blind anyone looking at them, teammates and the thrower included.
- **Before the round** (buy phase) only Aria's Highglide and Deon's Watcher and Zap Rift can be used; the rest can be readied (see "Abilities in the hand before the round").
- **Signatures**: Blaze's Flashorb (1 free, buy a 2nd, two kills give one back), Aria's Excel (two kills
  recharge it). Recharging: Smokes and Veil 30 s, Fault Spike 35 s, Healing Orb 40 s, Recon Gun 40 s,
  Zap Rift 30 s.
- **Flashorb**: tap to take the flare into Blaze's hand, then swipe left or right to throw it curving that way (or
  press the button and slide in one motion). Swipes don't turn the view while the flare is held, so aim first.
  Tap the button again, FIRE or switch weapon to put it away. Arrow keys on desktop. The flare flies about 10 m
  along its curve and ends about 6 m to the side.
- **Blaze** starts healing as soon as he touches his own fire, and keeps healing for 3 s after.
- **Leech**: each bullet is one charge (up to 8). Press its button again to put it away. **Innate Hunter**: kills leave a slow field.
- **Blessing of the Holyfire**: if you die or 10 s pass, you return to the marker with full health. No kill is given.
- **Firewall** races out 12 m from Blaze straight through walls and buildings (it won't burn someone on the other side
  of a wall from the flames). Vatic's **Veil** is dark purple; other smokes are grey.
- **Firewall / Flames** heal Blaze when he touches them. **Dread Vision** and **Fault Spike** go through walls.
- **Agents**: each agent has their own model (female body: Aria, Shifa; male body: the other six) with their own
  outfit colours, hair and headgear, and glowing team armbands (blue = yours, red = enemy). All are the same height
  with the same hitboxes, 8.6k to 10k triangles and 4 draw calls each. See `tools/characters/README.md`.
- **First-person arms** match your agent's body and colours, with gloves.
- **Ability effects with Effekseer** (Settings > Graphics > "New ability effects", on by default; off = the older particles): Firewall,
  the burning ground of Flames, Molotov and Artillery Strike, the blast of Artillery Strike and Cataclysm, Blight Field and Blessing of
  the Holyfire. Drawn by [Effekseer](https://effekseer.github.io) (`addons/effekseer`, MIT, v1.80.7: Android arm64, Windows, Linux)
  through `scripts/fx/efk.gd`. The effects are `assets/effects/*/*.efkefc`: open them in the Effekseer editor to change them.
  `tools/effects/make_firewall.py` and `make_abilities.py` paint the textures and write the first versions. Old and new side by side:
  `tests/firewall_compare.tscn`, `tests/effects_compare.tscn`.
- **SAVE WITH GOOGLE** (Settings > Profile): ties the guest account to a Google one, so CB and skins survive an uninstall or a new
  phone. The sign-in runs in the phone's browser and comes back to `http://127.0.0.1:47811/ironx` inside the game
  (`scripts/core/google_link.gd`, OAuth with PKCE; `Online.link_google` / `load_google`). Supabase needs: the Google provider with a
  "Web application" key (its client secret lives only there, never in this repo), manual linking on, and that address in the redirect list.
- **PREPARE GAME** (`scripts/ui/prepare_game.gd`): on a phone the menu asks once per version; YES builds both maps and plays every
  effect once, so the graphics driver has compiled its shaders before the first match. Also a button in Settings > Graphics.
- **Baked shaders**: the GitHub build exports on a software Vulkan device with `shader_baker/enabled`, so the engine's and the
  materials' shaders are in the APK already compiled (about 5 MB). If that export fails, the plain one is used.
- **Enemy outline** (Settings > Graphics: Off / Red / Yellow / Purple, Red by default): a thin rim, about the same
  width at any distance, on living enemies only. Walls and cover hide it like the body; smoke and fire walls between
  you and the enemy switch it off. It costs 4 extra draw calls per visible enemy (`shaders/enemy_outline.gdshader`).
- **Reflex sight** on the Raptor, Kestrel and Wasp: aiming shows the view through the sight (dark hood frame,
  green circle-dot reticle). Pistols keep their iron sights; Longbow / Innate Hunter keep the scope.
- **Crosshair** sits about 9 degrees above the middle of the screen, clear of the gun (bullets still land on it).
- **Guns**: real 3D models (see CREDITS in the main menu): Sidekick pistol, Hush (PB suppressed), Hammer
  (revolver), Wasp (MP5SD), Raptor (AK-12), Kestrel (M4), Longbow / Innate Hunter (AWP), Leech
  (PSX revolver), knife. Converted with `tools/guns/` (forward-facing, real size, hand markers, phone-sized textures).
- **Flashed faces**: anyone blinded by a flash shows a yellow face for exactly as long as they're blind, so you can
  see who your flash caught (works for bots, dummies and friends over the network).
- Debuffs: blinded (white screen), nearsighted (dark tunnel vision), dazed (slower, less accurate, swaying view).
- Desktop keys: Z = C, X = Q, E = E, V = X.
- All ability numbers are in `data/agents.json`. Body models: `tools/blender/make_agents.py`
  (one shared skeleton, four role body styles, colours per agent; first-person arms recoloured per agent).

## Phone controls
- Left side: floating joystick. A light push walks (accurate, silent); a full push runs.
- Right side: drag anywhere to aim. Dragging from the big **FIRE** button aims while shooting.
- Buttons: FIRE (two: right and top-left), AIM, JUMP, CROUCH (toggle), R (reload), II (menu).
- **Default layout** (the one from your editor screenshot): small FIRE mid-left, big FIRE bottom right,
  AIM / JUMP down the right edge, CROUCH + R along the bottom, the four ability icons in an arc along the bottom,
  primary + secondary boxes bottom centre, knife box top right. Ammo counter sits right of centre so it never
  hides behind the slot boxes.
- **Jump cancels aim, and stands you up.** Jumping while scoped lowers the gun; jumping while crouched
  releases the crouch (button and all) as you leave the ground.
- **Pistol sights**: aiming a Sidekick / Hush / Hammer shows the iron-sight view from behind the slide
  (two rear blocks with a notch, front post centred in it, hands low at the sides). Rifles and SMGs keep the reflex.
- **Weapon slots**: primary, secondary and knife, each showing the gun's icon and
  name; tap one to switch, the equipped slot is lit gold. On PC: 1 / 2 / 3, Q or the mouse wheel cycles.
- **Kill banner**: killing an enemy pops a skull badge (red ring); a headshot kill shows a gold ring with a
  bullet through the skull. Dots under it count your kills this round. It sits centre-left in the lower half by default and
  can be moved/resized in Settings → Edit button layout, like the buttons.
- **Leech** (Deon) now has the reflex sight; aiming shows the same sight view as the rifles.
- **Tap a dropped gun** to pick it up (it shows "TAP TO PICK UP" when you're within 4.5 m). Your
  current primary is dropped in its place. On PC: look at it and press **G**.
- **Settings** (main menu gear, pause menu, or training menu): look / ADS sensitivity, **crosshair
  height** (0 = centre, default 3°), size and opacity of all buttons, graphics, FPS counter, your name.
  **Edit button layout**: drag any button to move it, tap it and use the slider to resize just that
  button, RESET puts everything back. The layout is saved on the phone.

## Mobile helpers
Helpers for playing on a phone; all are in Settings -> Controls.
- **Aim assist** (Off / Low / High, default Low): your swipe slows down while the crosshair is on an enemy
  you can see. It never moves the crosshair for you.
- **Gyro aiming** (off by default): tilt the phone to fine-aim while scoped. Axes follow Godot's
  screen-oriented gyro values; **not tested on a real phone yet**, so tell me if an axis is flipped.
- **Footstep markers**: white chevrons on a ring round your crosshair point at enemies running within 26 m.
  Walking (light joystick push / Shift), crouching, jumping and dashing show nothing. Brighter = closer.
- **Killed-by panel**: when you die it shows who killed you and how much health they have left.
- **Quick buy**: three one-tap packs at the top of the buy menu. SAVE = Hush + light shield, HALF = Wasp +
  light shield + 2 abilities, FULL = Raptor (or Kestrel / Wasp) + heavy shield + 3 abilities. Each only buys
  what you can afford; tap an item again to sell it as usual.

## Barriers, smokes and the Shifa wall
- **Buy-phase barriers**: attackers stay behind their red barrier in the attacker spawn. The defenders' blue
  barrier is pushed out to where attackers would enter - across **A main**, **B main**, **both links** and
  **mid top** - so defenders can hold sites and heaven paths while buying but never reach the courtyard.
  (The line follows your description:
  "till the attackers' site entrance"; positions are in `FoundryMap.BARRIERS`.)
- **Flush placement**: every entrance is 8 m (links into the courtyard 6 m) and listed in `FoundryMap.ENTRANCES`.
  A big smoke (radius >= 3.5 m: Smokes, Veil...) that lands within 4.5 m of an entrance centres on
  it and seals it exactly. Shifa's wall is now 5 x 1.6 = **8 m** and snaps across an entrance when you face it.
- **Wall hologram**: tap the wall ability and a hush wall appears where it will go (cyan = free spot, **green = locked
  flush across an entrance**). Tap it again or FIRE to place it; another ability, a weapon switch or dying cancels it.

## Map look (Foundry, original industrial pass; restyled in v0.2.3 below)
Gameplay geometry is unchanged; the look is layered on top (`scripts/world/maps/foundry_dressing.gd`,
`foundry_props.gd`):
- **A Site, furnace hall**: brick walls, glowing furnace with sparks, chimneys, molten channel, gantry + crucible.
- **B Site, loading dock**: corrugated iron, rolling shutter, roof trusses with lamps, containers over the wall.
- **Mid, library**: bookshelves, wood floor, chandelier, and a bronze **tiger statue** on a marble plinth
  (the old centre pillar's spot; the plinth and the tiger's body block bullets).
- Sunset sky, warm sun, haze, and an industrial skyline around the map: a painted 2D backdrop
  (`assets/sky/skyline.png`, made by `tools/props/skyline.py`) wrapped on a ring far outside the walls,
  so looking far always shows factories, cranes and chimneys (one draw call).
- Textures and sky are CC0 from Poly Haven (1K colour, 512 normal/roughness maps, compressed for Android,
  about 20 MB). The tiger is original: `tools/props/tiger_sdf.py` sculpts it, `tiger_build.gd` makes the mesh.
- Performance: walls and floors are merged into ~50 meshes; props into a few more. With the FPS counter
  on (Settings → Graphics), the readout shows draw calls and triangles. Low drops shadows, glow, lights,
  sparks and normal maps; High adds longer shadows and more sparks.

## Training extras
- Menu → **Range → Infinite ammo**: the magazine count never drops and there's nothing to reload (training only,
  never in matches; the choice is remembered).
- Menu → **Agents**: a simple list, one row per agent with its role; tap to switch.

## Characters
- Bots hold guns with both hands: the arms bend to the gun, the hands turn to the grip and the fingers wrap
  around it (rifles at the shoulder, pistols out in front with the support hand cupping the shooting hand).
- Smoother movement: bots ease into and out of movement and turns, the walk/run cycles play at the speed they
  actually move (no skating), walking backwards plays the cycle in reverse, and when strafing the legs turn
  toward the movement while the upper body keeps aiming.

## Lobby
The main menu is a 3D lobby: your agent stands on the centre pad and the rest of the squad behind.
Pick an agent from the strip at the bottom. In a friends room, your team stands on the stage with
their names and agents.

## Haven-style closed layout, tappable map, knife quick-switch (v0.2.4)
- **No sightlines into sites**: each side's link is now a bent, covered route: courtyard -> small arch hall -> narrow passage north -> turn west into the site. From mid or the courtyard you cannot see onto either site, and the sites cannot see each other (`tests/layout_tests.gd` ray-casts hundreds of lines to prove it).
- **Covered rooms**: links, heaven paths, main chokes, spawns and lobbies have a wooden ceiling and a tiled roof (visual only; sites, the courtyard and the long mains stay open to the sky).
- **Tap the minimap** (top left, small corner mark) to open a big map with every callout name, your team and the spike; the red **X** (top right) closes it. Desktop: **M** toggles it, **Esc** closes.
- **Tap the weapon you are holding again** (or press 1 / 2 again) to switch to the knife; tap the knife again to go back to that gun.
- Still two sites (A and B), so the bots, the Core rules and the buy-phase barriers are unchanged; only the link entrances moved (A link entry at z -20, smoke/wall spot snapped there).

## Sunny-town look and new guns (v0.2.3)
- **Foundry restyle**: bright blue daytime sky, warm sun with lavender shade, A side terracotta stucco, B side lavender stucco, cream middle, sandstone bases and floors, cream cornice trim under terracotta roof-tile tops, arched windows and doors, wooden balconies, potted plants, wall lanterns and a pastel town skyline with bell towers. The mood follows a sunny Mediterranean-town reference; every texture is original and generated by `tools/art/make_town_assets.py` (no third-party art). All decoration merges into shared batches (about 12 extra draw calls), glow stays High-only, Low drops normal maps.
- **Guns**: all weapons now use CC0 models from Quaternius "50+ LowPoly Guns" (https://quaternius.com, CC0 1.0), converted to game-ready glTF by `tools/props/import_guns.gd` with Muzzle / Grip / Mag / Sight markers; reflex sights added in code. The earlier models with unclear licences were removed.
- Characters (updated): agents are now built from Quaternius "Universal Base Characters [Standard]" (CC0). The old soldier body is gone; its idle / walk / run / crouch / death animations are retargeted onto the new bodies.
- Credits: Quaternius guns CC0; Poly Haven textures CC0 (older assets under `assets/textures`).

## Mobile performance pass (v0.2.5)

Based on how PUBG Mobile, Fortnite mobile and Valorant stay smooth on phones (draw less, load less, tick smoothly, per-tier quality). Same picture; measured on the swiftplay benchmark (`tests/perf_bench.tscn`, Medium): **draw calls 482 -> 313, triangles 215k -> 149k**.

- **New agent models.** Vatic, Tremor and Blaze are the new 10k-triangle builds (2 draw calls each instead of 4, half the triangles).
- **GPU-compressed textures.** Agent skins, gun textures and the sunny-town map/sky textures were stored uncompressed on the GPU. They are now VRAM-compressed (ETC2/ASTC on phones): about 320 MB -> 80 MB of texture memory if everything is loaded, and much less memory bandwidth (heat). The embedded GLB images now get stable names (`<model>_<part><n>`) so their `.import` settings can live in the repo; the APK gets a bit bigger in exchange.
- **Occlusion culling.** Every wall block and tall cover box has an invisible occluder, so bots, props and effects fully hidden behind walls are not drawn (the Mobile renderer has no depth prepass, so hidden things were shaded for nothing). Reveal arrows, ally pins and other through-wall markers are exempt.
- **Mesh LOD per quality.** Low / Medium / High use LOD thresholds of 4 / 2 / 1 px, so simplified meshes take over sooner on weaker settings.
- **Particles cast no shadows.** Sparks, smoke puffs, dust and ability particles skip the shadow pass.
- **Bots think on different frames.** Their 0.12 s enemy scan and 0.5 s ability check used to land on the same physics tick for all nine bots; each bot now has its own phase.
- **Map batching.** After the map is dressed, plain opaque meshes that share a material are merged per 24 m chunk of the map (124 -> 85 map draw calls, same triangles; `scripts/fx/static_batch.gd`). Chunks keep far rooms cullable; transparent, scripted or range-limited meshes are left alone.
- **Auto quality has one more step.** After the lowest resolution and shadows off, it turns MSAA off and makes far meshes switch to their simple LODs twice as early. It gives these back first when the game is smooth again.
- **Texture filtering per quality.** Anisotropic filtering: off on Low, 2x on Medium, 4x on High.
- **Merged meshes keep LODs.** `MeshMerge` rebuilds LODs for big merged meshes (the merge used to drop them).
- **Menus at 30 FPS on phones.** Intro, main menu and lobby are capped at 30 FPS (or your cap if lower) so 90/120 Hz phones don't heat up before the match. The match and range use your FPS setting as before.
- **Tests:** `tests/perf_opt_tests.tscn`.

## Smoother frame rate (v0.2.2)

Frame-drop pass. Everything below keeps the picture the same; nothing was measured on a real phone yet, so turn on **Settings > Graphics > Show FPS** and send a screenshot of a bad moment (it now shows FPS, frame ms, worst frame, hitches, draw calls, triangles and the quality / auto-quality level).

- **Far bots animate less often.** Bots near you animate every frame; mid-range every 2nd, far every 3rd, and out of view every 8th. The pose holds between updates (`BotCombatant.lod_interval_for`).
- **Gun hold IK is cached.** Bone lookups and grip nodes are found once per gun instead of every frame, with identical results.
- **Guns are merged.** A gun was 10-54 separate meshes (draw calls); now one mesh per material, built once and shared by every copy (all guns together: 142 -> 50 draw calls, same triangles, same look; markers like Muzzle / grips / sight stay put). `scripts/fx/mesh_merge.gd`.
- **Shot effects are pooled.** Tracers, bullet holes, sparks, blood puffs, muzzle flashes and the flash light are reused instead of created and freed per shot (`scripts/fx/effects_pool.gd`).
- **No first-use stalls.** All sound effects are pre-decoded, effect shaders are warmed up at round start, and the merged guns are built once.
- **Lighter UI.** HUD and touch controls redraw only when something changed, and no longer allocate every frame.
- **Quality tiers.** Low: no shadows, no glow, no AA. Medium: one shadow cascade, no glow, MSAA. High: two cascades, glow. FXAA is no longer stacked on top of MSAA.
- **Auto quality is calmer.** It waits out the loading frames, no longer flip-flops, and stops trying to raise quality after a raise failed.
- **No physics snowballing.** At most 3 physics steps per frame, so one slow frame can't trigger a spiral of catch-up steps.
- **Tests:** `tests/lod_tests.tscn` (animation LOD) and `tests/merge_tests.tscn` (gun merge: triangles, bounds, markers, draw calls). Headless, the 12-match test run is about twice as fast as v0.2.1.

## Aiming, Training and agent select (v0.2.1)

- Hip-fire crosshair and every sight (pistol iron sights, rifle/SMG reflex, sniper scope) sit on the same screen point, on any screen shape. Aiming down sights no longer shifts the picture: it zooms around the crosshair.
- Training: magazines and ability charges always stay full, ultimate always ready (Training menu > AMMO & ABILITIES to turn it off).
- Agent select: agents walk onto the pad and turn to face you, the info panel types in, and LOCK IN plays a flash, a ready stance, a light burst and a camera push.

## Performance, online play and help (v0.2)

- **Settings > Graphics:** Quality preset, FPS limit (30 / 60 / 90 / 120, default 60), Resolution slider, and **Auto quality**: if the game stays well under the FPS limit for ~4 s (big fights, a hot phone) it lowers resolution step by step, then shadows; after ~25 s of smooth play it gives quality back.
- **Ping** is shown to friends during a match. The host corrects for lag: shots are checked against where the target was on the shooter's screen (half the ping + 100 ms, max 300 ms).
- **Host checks:** friends' positions can't jump faster than running speed (except right after dashes, teleports and respawns); ability/buy/pickup requests are rate-limited; shot origin, fire rate and loadout were already checked.
- **Friends elsewhere:** use Tailscale (free). Join screen > PLAYING FROM DIFFERENT PLACES has the steps; the host's room shows the 100.x Tailscale IP to type into JOIN BY IP.
- **Tutorial:** offered on first launch, also HOW TO PLAY on the main menu and Settings > Profile. The buy menu has WHAT DO THEY DO? for your agent's abilities.
- **Error log:** the game writes logs on the phone. Settings > Profile > COPY ERROR LOG copies the latest lines (paste them in chat). If the game closed unexpectedly, the menu tells you on the next start.

## IRONX agents (original kits)

Roles: Assault, Recon, Control, Anchor. Objective: the Core. Guns: Sidekick, Hush, Hammer, Hornet, Boar, Heron, Wasp, Falcon, Kestrel, Raptor, Rhino, Longbow, Combat Knife.

Each agent's origin and story are in [docs/AGENTS.md](docs/AGENTS.md) and on the STORY button in agent select.

| Agent | Role | Ability 1 | Ability 2 | Ability 3 | Ultimate |
|---|---|---|---|---|---|
| Aria | Assault | Smokescreen | Highglide (pre-round) | Excel (dash, signature) | Enraged Gust: a 22 m x 5 m line ahead, through walls; enemies in it float for 4 s, no shooting or abilities |
| Blaze | Assault | Firewall (heals Blaze) | Flashorb (hold + swipe to curve, signature) | Flames (heals Blaze) | Blessing of the Holyfire: 15 s, heals 8 HP/s, bullets burn 5 dmg/s for 5 s |
| Major | Control | Stun Grenade: deafen + daze 2 s | Molotov | Smokes (3 map smokes) | Artillery Strike |
| Shifa | Anchor | Blight Field: map-placed, 12 m, 8 s, enemies slower + 2 dmg/s | Boost: allies in 12 m +15% for 6 s | Healing Orb | Resurrection |
| Scout | Recon | Recon Drone | Seeker: slow heat-seeking missile, 40 HP, 30 dmg + 2 s ping | Recon Gun: ball pings enemies, 80 HP, shootable | Total Lock: seal A, B or Mid entrances for 6 s |
| Vatic | Control | Foresight | Dread Vision | Veil | Prophecy Gate |
| Tremor | Recon | Seismic Charge | Shatterflash | Fault Spike | Cataclysm: map spot, 2 s warning, 10 m, daze 4 s + armour break |
| Deon | Anchor | Watcher (pre-round) | Leech: heals 50% of damage dealt | Zap Rift | Innate Hunter: 5-shot sniper, 25% of kills rise as zombies (80 HP, 10 dmg) |

All numbers live in `data/agents.json` and `data/weapons.json`.

## Rounds and the end of a match
- Each buy phase is headed **ROUND n**. The last round of a half says **LAST ROUND BEFORE SWITCH**; the next says
  **SIDES SWITCHED**. At the switch guns, shields, credits, ability charges, ultimate points and the loss bonus all
  reset. The score and your K/D/A carry on.
- When a match ends, the MVP moment plays (tap to skip), then the results screen has **BACK TO LOBBY** (host or solo)
  or **LEAVE ROOM** (a friend; the host moves the whole room back).

## Agent select, quick-buy presets, MVP and Deathmatch

- **Agent select** (tap the agent card on the main menu, or the agent button in a friends room): portrait grid with a role filter, your agent big in the middle (drag to turn it), role and ability panel (tap an ability icon to read it, STORY for the agent's origin), red LOCK IN. In a room, agents a teammate already locked are crossed out with their name and the squad's picks are listed.
- **Quick-buy presets** (Settings > Buy presets): define what SAVE, HALF and FULL buy (gun, pistol, shield, abilities). In the buy menu the three QUICK buttons buy exactly that, only what you can afford. An empty preset shows "SET X PRESET FIRST" and opens the settings tab.
- **MVP ceremony**: at the end of a match the MVP agent spins in on the hangar stage with a banner, KDA / score cards and confetti. Match MVP = best player on the winning team, then the TEAM MVP of the other side. Tap to skip.
- **Deathmatch**: free-for-all, 8 players. You and any friends in the room, bots fill the rest (or all bots when you play alone). Random gun on every respawn, respawn after 3 s far from the others, no abilities, buying or spike. Ends at 30 kills or after 6:00 (edit `data/modes.json`). Pick it in the main menu mode row or as the host in a room.

## Graphics (loop 1: lighting, first-person guns, interiors)
Phones use Godot's **Mobile** renderer (no SSAO/SSR/SDFGI), so the look comes from what it does well:
- **Lighting** (`FoundryProps.lighting`): ambient is half sky light, half the map's cool tint, so shapes read in
  the shade; haze is 40% of before (no pink veil over the near street); +0.1 contrast; sun 15% stronger.
- **First-person guns** (`shaders/viewmodel_gun.gdshader`, `scripts/fx/viewmodel_look.gd`): the gun's own PBR
  textures lit by a fixed "studio" (soft key box above, warm strip left, cool strip right, cool fresnel rim) that
  moves with the camera, so guns look glossy and crisp anywhere instead of mirroring the sky. Guns with flat
  paint get a finish (`SKINS`: the Rhino is graphite with orange glow). Third-person guns keep the plain material;
  Low quality keeps the plain material everywhere.
- **High quality extras:** a reflection probe in every covered room (own warmer, dimmer indoor ambient and
  box-projected reflections, rendered once at load) and 4x MSAA (tile-based phone GPUs resolve it on-chip).
- **The loop:** `tests/look_loop_screens.tscn` shoots the same views every run with the phone renderer
  (Vulkan Mobile on lavapipe under xvfb: `--rendering-driver vulkan --rendering-method mobile`). Env:
  `LOOK_MAP`, `LOOK_QUALITY`, `LOOK_ONLY`, `LOOK_OUT`, and sweeps `LOOK_ENV_SWEEP` / `LOOK_VM_SWEEP` to compare
  lighting or gun-finish variants in one run. On a 2-core machine add an `override.cfg` with
  `[threading] worker_pool/max_threads=8`, or Godot's worker pool can deadlock while loading.

## Graphics (loop 2: lobby, wall kitbash, baked lighting, Monsoon)
- **Lobby** (`scripts/ui/lobby_fx.gd`): neon IRONX sign, light shafts, waving banners (`shaders/flag_wave.gdshader`),
  a rotating gun on a lit pedestal, drifting embers and a slow camera drift. Nobody stands on the pads until you
  pick: tap a **mode card** (Swiftplay / Standard / Blitz / Deathmatch) → choose your agent → the match starts.
  The **AGENTS** button only browses. **Training** always starts as Aria.
- **Wall kitbash** (`scripts/world/maps/foundry_kitbash.gd`): every outside wall is a mix of 3D pieces (stone
  plinths, string courses, corner quoins, conduits with brackets and meter boxes, pots, bins, sacks) and 2D cards
  from one atlas (`assets/textures/decals/kitbash.png`: ivy, exposed brick, vines, stains; plants in pots are
  crossed leaf cards). All merged per material, so it adds a few draw calls.
- **Baked lighting**: replaced by the path-traced bake below ("Graphics (loop 8)").
- **Training range** (`scripts/world/range_dressing.gd`, `shaders/facility_surface.gdshader`): real texture sets
  (painted concrete, wall concrete, diamond plate, planks) projected in world space with bevelled panel seams and
  cyan glowing seams on dark steel; steel pilasters with light strips on the outer walls, a lit gantry over the
  lanes, painted lane floors, a warm-bordered spawn pad and a city skyline beyond the walls. Low keeps the grid look.
- **Monsoon**: higher, warmer sun (33°), lighter sandstone floors on A site and mid, rain **puddles** on the open
  streets (glossy alpha cards from `assets/textures/decals/puddles.png`).

## Graphics (loop 3–4: agents, gun skins)
- **Agents:** the team arm band is a glossy anodised plate with a faint glow (shaded, not a flat sticker); body
  rim light a little stronger so agents separate from shadowed walls.
- **Gun skins** (`scripts/fx/gun_skins.gd`, **ARMORY** button on the main menu, `scripts/ui/skins_panel.gd`):
  7 finishes for every gun and sidearm: Stock, Graphite, Ember, Glacier, Gilded, Voidline, Verdant. A finish
  repaints the gun's neutral paint (two tones, metalness, gloss), turns its coloured trim into the accent colour,
  tints the edge rim, and can add engraved or glowing vein lines. Tap a finish to equip it (saved per gun in
  `user://settings.cfg [skins]`); the gun turns on a lit stage, drag to rotate. Skins change your own first-person
  gun and the lobby showcase only; Low graphics keeps stock paint. Preview in the look loop with
  `LOOK_SKIN=<finish>` (`look_loop_screens`) or `LOOK_ARMORY=<gun>:<finish>,<finish>` (`look_lobby_screens`).

## Graphics (loop 5: map polish)
- Rooms with a roof get a warm lamp-bounce fill from the baked light volume (`interior_fill` in
  `shaders/map_surface.gdshaderinc`, default 0.32 in `MapLook`), so spawns and arcades read warm instead of cold blue.
- Potted plants and planters are leafy bushes (three crossed leaf cards round a small core, `FoundryKitbash.bush`)
  instead of solid green blobs.
- Foundry defender spawn walls: neutral painted plaster (was loud lavender). Monsoon B site floor: stone paving
  (was a dark, muddy concrete).

## Graphics (loop 6: puddles, Training skyline)
- **Puddles** (`shaders/puddle.gdshader`): each pixel walks its reflected ray over a top-down plan of the map
  (`FoundryKitbash.floor_plan`, made from the layout at load) and draws the facade or the sky it would hit, so
  reflections line up with the real walls. Agents and cover are not reflected.
- **Training skyline** (`RangeDressing._skyline`, `shaders/city_tower.gdshader`): two rows of stepped towers with
  window grids, some lit, rooftop tanks and antennas, and haze that keeps them darker than the target bots.

## Graphics (loop 7: cover props, window glass, range bots)
- **Cover** (`scripts/world/maps/foundry_cover.gd`): each cover box becomes a crate stack, stone block, market stall,
  desk, shrine or shipping container, picked from the layout's `cover_tex`. Teleport ledges are containers too.
  Collision is unchanged; `layout_tests` fails if a prop sticks out more than 12 cm sideways from its box.
- **Windows** (`shaders/window_glass.gdshader`): the blue panes show a small room behind the glass (interior
  mapping), some lit, some with curtains, plus a sky reflection. Medium and High; Low keeps the flat panes.
- **Training bot** (`training_bot()` in `tools/blender/make_models.py`): a plated android of about 5,200 triangles
  that follows the hitboxes. Accent colours still show its armour.

## Graphics (loop 8: gun effects, Training props)
- **Gun effects** (`scripts/fx/effects_pool.gd`, atlas `assets/textures/fx/gun_fx.png` baked by
  `tools/art/make_gun_fx.py`): muzzle stars with a flame tongue, streaking sparks, chipped bullet holes, lathe-turned
  brass casings. `FoundryCover.surface_at` tells an impact whether it hit metal, wood or stone. Everything is pooled.
- **Training range**: crates and teleport ledges use the match maps' props. The dark lanes are painted by the ground
  shader (`zone_a` / `zone_b`); do not lay thin slabs on the floor, they flicker as the camera moves.
- **Foundry B side**: the lavender plaster is tinted to a dusty grey-mauve (`TINT` in `foundry_dressing.gd`).
- `tests/fire_screens.tscn` shoots the muzzle flash and one impact per surface.

## Smoothness (what caused hitches, and the rules that keep them away)
- **First uses happen behind the loading screen** (`LoadingScreen._warm_first_uses`): every gun is merged and every
  ability texture drawn before the match. Add new ones to `GameData.weapons` / `Vfx.KINDS` and they are covered.
- **Guns are built once** (`ModelFactory._merged`): copies share one mesh. `_tame_materials` marks each material so it
  is adjusted once only; adjusting it on every build used to darken guns by 10% each time.
- **The touch overlay repaints only when something on it changes** (`TouchControls._state`). If you draw something new on
  a button, add what it depends on to `_state`. The joystick and the minimap floor plan have their own layers.

## Phone input rules
- **Back button / edge swipe** (`scripts/core/back.gd`): presses the topmost visible button in the group `go_back`. Add
  every new CLOSE / BACK button to that group. With nothing open a match pauses; the main menu asks twice before exiting.
- **Full-screen overlays that swallow touches** must emit `finger_up` for lifted fingers (see `MapViewer`), or the stick
  and FIRE stay stuck. Losing focus (call, notification shade) lets go of everything, in matches and in Training.

## Crosshair and enemy colour
- **Settings > Crosshair**: style (*Dynamic cross* opens with your real spread, *Fixed cross*, *Dot*, *Circle*),
  colour (7), length, thickness, centre gap, black outline and centre dot, with a live preview. Drawn by
  `scripts/ui/crosshair.gd`; saved under `[crosshair]` in `user://settings.cfg`.
- **Enemy colour** (Settings > Graphics): Red / Yellow / Purple sets the enemy outline *and* the enemy dots on the
  minimap, the big map and the Training map, so a colour-blind player can pick yellow or purple and see it everywhere.

## Build the APK
**Option A: GitHub Actions (no Android SDK needed).** Push this folder to a GitHub repo.
`.github/workflows/android.yml` runs every test suite, then builds the APK: **release-signed** when the
repository secrets `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_ALIAS` and `ANDROID_KEYSTORE_PASSWORD` are set
(updates install over the old app), otherwise a debug APK. It is attached to the run (*IRONX-apk*) and published
as a pre-release tagged `build-<run number>` on the commit that was built.

**Option B: on your PC.**
1. In Godot: Editor → Manage Export Templates → Download and Install.
2. Install Android Studio (gives the SDK) and JDK 17.
3. Editor → Editor Settings → Export → Android: set the *Android SDK Path* and *Java SDK Path*.
   Godot creates a debug keystore automatically.
4. Project → Export → Android → **Export Project** → `IRONX.apk` → copy to your phone and install
   (allow "install unknown apps"). Or plug the phone in with USB debugging and press the Android
   "Remote Debug" button at the top right of the editor.

## Run the tests

The 15 suites below all run in CI (add `--audio-driver Dummy` on a machine without sound). The `net_*` tests need
two processes (host and client); the `*_screens` / `zz_*` scenes only take screenshots.

```
godot --headless --path . res://tests/test_runner.tscn                              # gunplay
godot --headless --fixed-fps 60 --path . res://tests/match_tests.tscn                 # rules, economy + full simulated bot match
godot --headless --fixed-fps 60 --path . res://tests/agent_tests.tscn                 # agents & every ability
godot --headless --fixed-fps 60 --path . res://tests/batch2_tests.tscn                # flashes, teleport window, trap, ...
godot --headless --fixed-fps 60 --path . res://tests/fix_tests.tscn                   # buy menu, map taps, crosshair, bot paths
godot --headless --fixed-fps 60 --path . res://tests/rules_tests.tscn                 # pre-round, signatures, trap pickup, swipe flash, Zap Rift
godot --headless --fixed-fps 60 --path . res://tests/ux_tests.tscn                    # settings, layout, tap pickup, hands, lobby, aim, quick buy, assist
godot --headless --fixed-fps 60 --path . res://tests/perf_opt_tests.tscn              # compressed textures, occluders, LOD, particle shadows, bot phases
godot --headless --fixed-fps 60 --path . res://tests/dm_tests.tscn                    # Deathmatch + MVP
godot --headless --fixed-fps 60 --path . res://tests/kit_tests.tscn                   # IRONX kits, zombies, bots using every ability
godot --headless --fixed-fps 60 --path . res://tests/phase_tests.tscn                 # lag compensation, host checks, performance governor, tutorial
godot --headless --fixed-fps 60 --path . res://tests/lod_tests.tscn                   # level of detail
godot --headless --fixed-fps 60 --path . res://tests/merge_tests.tscn                 # map mesh batching
godot --headless --fixed-fps 60 --path . res://tests/layout_tests.tscn                # both map layouts: paths, cover, sites, spawns
godot --headless --fixed-fps 60 --path . res://tests/marker_tests.tscn                # map pings and markers
# multiplayer: run both at once on one machine (also net_dm_test, net_rejoin_test)
godot --headless --path . res://tests/net_test.tscn -- --role=host
godot --headless --path . res://tests/net_test.tscn -- --role=client
```

## Project layout
| Path | What it is |
|---|---|
| `data/weapons.json` | **All tuning**: weapon damage/falloff, fire rate, mags, reload, spread, recoil, armor, movement. Edit and re-run. |
| `scripts/core/` | Pure gameplay logic (damage, ballistics, weapon state, health), reusable on a server in Milestone 2 |
| `scripts/player/` | Player controller and weapon/viewmodel controller |
| `scripts/targets/training_bot.gd` | Range targets and the duel bot that shoots back |
| `scripts/ui/` | Touch controls, HUD, pause menu |
| `scripts/world/range_map.gd` | The practice range, built in code |
| `models/` | Original low-poly models (generated by `tools/blender/make_models.py`) |
| `audio/sfx/` | Placeholder synthesized sounds (generated by `tools/audio/make_sfx.py`). Drop in your own `.wav` with the same name to replace one. |
| `data/modes.json` | Match modes (rounds, timers, economy) and bot difficulty |
| `scripts/match/` | Match manager, rules, economy, buying, Spike (server-ready, no UI code) |
| `scripts/bots/` | Bot players and team tactics |
| `data/agents.json` | Agents, abilities, prices, charges, ultimate costs |
| `scripts/agents/` | Ability engine (effects), kits, status effects, arms, agent visuals |
| `scripts/net/net.gd` | Multiplayer: hosting, room codes, LAN discovery, all network messages |
| `scripts/ui/lobby.gd` | Play-with-friends lobby |
| `scripts/world/maps/map_layouts.gd` | Foundry and Monsoon layouts: areas, cover, waypoints, plant zones, spawns, light |
| `scripts/world/maps/foundry_map.gd` | Builds the chosen layout (`FoundryMap.use(id)`) |
| `scripts/core/career.gd` | Career: XP, levels, titles, achievements, match history (`user://career.json`) |
| `tests/` | Automated tests and screenshot scripts |

## Next
- More agents in batches (same system: mostly data + new effect types), more maps.
- Internet play beyond the same Wi-Fi (today: hotspot, LAN or a Tailscale-style VPN): a relay or a small server.

## Graphics (loop 8: arms, bounced light, skies, skyline, Ultra)
- **First-person arms** (`tools/art/make_fp_arms.py` -> `models/characters/agents/fp_arms_*.glb`,
  `shaders/viewmodel_arm.gdshader`): gloves sculpted as distance fields (blended knuckles, padded guards, buckled
  strap) and sleeves with folds, straps and a three-plate bracer, in each agent's colours. The mesh's vertex colour is
  data (part, ambient occlusion, worn edges); weave, stitching and leather grain are drawn by the shader, which uses
  the same studio light as the guns. `tests/arms_screens.tscn` shoots every agent.
- **Baked light** (`tools/art/bake_bounce.c/.py`): sunlight, sky light and lamps are path traced (up to 4 bounces)
  through the map's real triangles into a 3D texture, 0.25 x 0.5 x 0.25 m cells up to 10 m. RGB = coloured light
  bounced off nearby walls and floors, A = open sky with corners darkened. `shaders/map_surface.gdshaderinc` reads it
  with one texture sample. (The old volume was read with two axes swapped, which smeared streaks across walls.)
  Wall decals use the same light (`map_surface_blend.gdshader`). Per-map strength: `"bounce"` in `map_layouts.gd`.
  Re-bake after changing a layout, wall colours or the sun (about 7 minutes a map):
  ```
  godot --headless --path . --script tools/art/export_light_grid.gd -- /tmp/foundry_grid.json foundry
  BAKE_MAP=foundry BAKE_OUT=/tmp/foundry_tris.bin godot --rendering-method mobile res://tools/art/export_map_tris.tscn
  python3 tools/art/bake_bounce.py foundry
  ```
- **Skies** (`tools/art/make_sky.c` -> `assets/sky/sky_<map>.jpg`): ray-marched clouds lit from the map's own sun.
  Foundry is a clear afternoon with one big cumulus, Monsoon a storm breaking up with low gold light.
- **Skyline** (`tools/art/make_skyline.py`, Blender Cycles -> `assets/sky/skyline_<map>.png`): a hillside town of about
  1,900 houses, bell towers, domed churches, trees and two mountain ranges, with haze by distance. In the game it is one
  image on a ring (one draw call); the 22 plain box houses round the map are gone.
- **Ultra quality** (Settings and Training menu): 16x texture filtering, 4096 shadow map with four cascades out to
  90 m, softer shadow edges, full-detail meshes for longer. High keeps its old settings.

## Abilities in the hand before the round

- `AbilityInput.PRE_HOLD` lists what can be taken out in the buy phase and what it looks like in the hand. It stays there (another tap or a swipe only says "ready"); once the round is on, one tap (Flashorb: the swipe) uses it. FIRE or switching weapon puts it away for free.
- **On the map** (Major's Smokes and Artillery Strike, Vatic's Veil and Prophecy Gate, Shifa's Blight Field, Scout's Total Lock): the map opens in the buy phase, PLACE keeps the spots (`AbilityInput._plans`) and nothing is fired or spent. The button says PLACED, then TAP TO USE; one tap fires them. Opening it again before the round moves or removes them. If you have walked out of smoke range, the map opens instead. The plan lives on your own phone and is gone next round.
- **Leech and Innate Hunter** can be taken out and scoped, but don't shoot before the round (`WeaponController`, and the host refuses it too). Shopping keeps them in your hands (`set_loadout(..., keep_ult)`).
- Still locked: Excel, Boost, Holyfire, Resurrection.
- Models: `seeker_missile`, `hand_orb`, `wall_charge`, `fault_spike` in `ability_models.gd`.

## One face each, run, new lobby, dropped guns, frame rate back

- **Heads**: `tools/art/make_heads.py` shapes each head from the outline of the front and side drawing and paints the face from the front drawing only (it used to be painted from several sides at once, so eyes and mouths repeated). The paint sits in a strip under the old sheet (1024 x 1344). The same script closes the gaps at the shoulders. Drawings: `tools/art/head_tiles.py`.
- **Run**: `tools/art/make_run.py` writes the clip `run` (0.6 s per cycle at 6 m/s). `HoldIK.carry` lowers the gun while running; it is up again before a shot. After `make_heads.py`, run `make_run.py` again.
- **Lobby** (`main_menu.gd`): one line of tabs, a play card in the corner (mode, settings, PLAY) and a mode picker with Basics, the tutorial. Your choice is remembered (`Settings.play_choice`). Career is one page.
- **Deathmatch** skips agent select (last agent you locked, `Settings.last_agent`). **Basics** switches unlimited ammo off (`WeaponController.real_ammo`).
- **Drop your gun**: DROP button or H (`MatchManager.request_drop`). It keeps its bullets, anyone can take it, also in the buy phase; it can't be sold back afterwards. Not in Deathmatch or Blitz.
- **Seeker**: locks onto the first enemy it sees, follows round corners along the bots' paths for 2.5 s without sight, and skims walls and floor.
- **Frame rate**: the architecture kit had doubled the triangles of the map. It now has a light version of every piece; 25 m cells swap by distance (`FoundryKit.SWAP`), shadows use the light shapes. Medium: about 580k -> 280k triangles, High: 770k -> 340k, same number of draw calls.

## Knife swing, Molotov, smoke reach

- Knife: two cuts that take turns, keyed in `WeaponController.SWINGS`; arc in `scripts/fx/blade_trail.gd`; other players' bodies cut with `HoldIK.slash()`.
- Molotov: `AbilityModels.molotov()`, held then thrown on a second tap (`"held": "molotov"` in `data/agents.json`).
- The smoke map shows only what is in range of the player and refuses taps outside it.
- New installs start with a 90 FPS limit on phones that can show it. The FPS readout shows the limit.
- Pictures: `tests/hands_screens.tscn`.

## Graphics (loop 11: sights, grips, knife)

- **A sight for every gun**: `tools/props/make_sights.py` models 11 sights and takes the old solid optics off the guns. `"optic"` in `data/weapons.json` says which one, where, how close to the eye (`dist`) and how much the gun is foreshortened while aiming (`squash`). Aiming shows your own gun, skin and hands; `gun_sights.gd` only draws the reticle. Longbow, Heron and Innate Hunter keep full-screen scopes, each its own.
- **Fitted hands**: `tools/art/make_grips.py` closes a pair of hands round each gun and the knife (`fp_grips.glb`, `data/grips.json`). `view_arms.gd` and `hold_ik.gd` both use them. Run it again when a gun's shape or grip changes.
- **Agent hands**: `tools/art/rig_hands.py` moved the elbow, wrist and finger joints into the arms and gave hands and fingers their own weights. Its input is the `agent_*.glb` from before this change (git history).
- **Knife and Innate Hunter**: `tools/props/make_melee.py`.
- New gun? Model, then `make_sights.py`, `make_grips.py`, `render_gun_icons.gd`. Look with `tests/grip_screens.tscn` and `tests/hold_close.tscn`.

## Graphics (loop 10: agents, Training city, tiger)

- **Agents**: `shaders/agent_body.gdshader` draws every body in one surface: cleaned paint, a mask (`agent_*_mask.png`: shading, roughness, team band, glow), cloth weave, the map's baked light, coats that trail behind. Maps are made by `tools/art/make_agent_maps.py` (needs the original full `.glb` files, see git history before this change).
- **Movement**: `hold_ik.gd` adds breathing, aim up/down, lean, recoil and flinch; bodies fall away from the shooter.
- **Training**: `sky_range.jpg` (`make_sky.c range`) and `skyline_range.png` (`make_skyline.py range`, city in `make_city.py`) replace the box towers. One draw call.
- **Tiger**: sculpted in `tools/props/tiger_sculpt.c`, baked by `tiger_make.py`, built by `tiger_build.gd`. The plinth is `FoundryProps._plinth()`.
- Look at them with `tests/agents_screens.tscn`, `tests/agent_moves_screens.tscn` and the `f_tiger` views in `tests/look_loop_screens.gd`.

## Graphics (loop 9: architecture kit, surface textures)
- **Architecture kit** (`scripts/world/maps/foundry_kit.gd`): windows with moulded stone surrounds, glazing bars,
  louvred shutters and flower boxes; planked double doors under voussoir arches; wrought-iron balconies; rows of
  round clay roof tiles on shaped rafters; lanterns, scalloped awnings, air-conditioners, barrels, sacks, oil jars,
  shrubs, baskets and fruit crates; and a stone arch over every doorway between areas (`FoundryMap.ENTRANCES`), from
  3.3 m up. Pieces are built in code once (sweeps, lathes, bevelled blocks) and copied into merged batches per
  material and map quarter. Visual only, no collision. Medium uses lighter versions; Low keeps the flat windows.
  To add a piece: write a `_name(p: Piece, ...)` and a light `_name_lite`, list both in `piece()`, place it with `FoundryKit.put(...)`.
- **Surface textures** (`tools/art/make_surfaces.py`): stone, flagstones, clay tiles, plaster, roof tiles and planks
  repainted at 1024 px from height fields (chips, pits, chisel marks, worn edges, wood grain, nails). These textures
  had no mipmaps before, so they shimmered in the distance; they do now.
- **Paint colours**: vertex colours are read as linear light, so `FoundryDetail._color` now converts the picked colour.
  Bunting, signs and pipes used to look washed out.
- The light was baked again with the new pieces in place (roofs, arches and awnings cast their shade).
