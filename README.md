# dig-macro

External macro for the Roblox experience **DIG**, written in **AutoHotkey v2**.
It reads Roblox's memory to see the real state of the game instead of looking
at pixels on screen.

Based on [OpenMacro XTernal](https://github.com/termx3/OpenMacro-XTernal), a
memory macro for Fisch, which the memory reader comes from. See
[Licence](#licence).

## What it does

- **Digs by itself.** It predicts when the bar crosses the Sweet Spot and clicks
  at that moment; if Endurance runs too low, it settles for the Normal Spot.
  An option in the Dig tab has it take the Normal Spot at once, instead of
  waiting for the bar to come back, when that does not add a click to the dig;
  how deep each spot digs is learned for each shovel during the run.
- **Passive mode**: ticking **Passive** in the window starts a run that only
  plays the minigame. You move, open the minigame and do everything else; Auto
  Sell, Auto Horn, Gear swap, Auto Totem, the rarity filter and reconnecting
  stay off, and Discord gets no messages. It also plays boss fights until the
  boss falls or you leave. Unticking it, or F1, stops it.
- **Does not dig on holes.** Each hole blocks its spot for 120 seconds. Without
  an area, the macro turns in place to the next free spot. It turns towards
  the next spot while the current dig is still going.
- **Light or dark theme** (Display tab in Settings): every window in either
  look. A new choice applies when the program starts again.
- **Clips high rarities** (Alerts tab in Settings): 5 seconds after a dig of a
  rarity you tick, it presses the clip key you set for the recorder you already
  run (Medal, Xbox Game Bar, OBS replay buffer). It also presses it when
  digging stops with a problem, so the clip shows what led to it (on unless
  you untick it). It records nothing itself. Each clip shows the name of the
  run's log, in the status window or under the problem, to find the two.
- **Digs in the background** (experimental, Background tab in Settings):
  Roblox only takes input in the window in front, so the macro and Roblox can
  run in a second Windows session over Remote Desktop to the same PC while you
  use it. The tab checks what that needs (Remote Desktop on and accepting
  connections, RDP Wrapper and its support for your Windows version, the
  graphics card for remote sessions and a minimized session kept drawing), on
  Windows Pro or Home. After two warnings, Set up runs `shared/BackgroundSetup.ps1` as administrator: it checks the
  download of RDP Wrapper 1.6.2 against its SHA-256, adds a Windows Defender
  exclusion for its folder, installs it with the community rdpwrap.ini (when
  that list does not know your Windows yet, it downloads RDPWrapOffsetFinder
  1.0, checked against its SHA-256, which works out the missing values from
  Microsoft's debug symbols), turns Remote Desktop on with the graphics card,
  creates the Windows account DigSession with a password you type and shares
  `C:\ProgramData\DigMacro` between your account and DigSession. The macro
  there is DigSession's shell: it signs in to no desktop or taskbar, only the
  macro (without a window) and Roblox, and programs set to start at sign in
  (its own or every account's) stay off there. With
  "Start and Stop run the background session" ticked, Start copies the macro
  and your settings (not your area) there and opens Remote Desktop full
  screen to sign in; that copy installs Roblox if it is missing, opens it in
  full screen for you to sign in and join DIG (straight into your private
  server when its link is in the Background tab), waits until Roblox's log shows
  DIG joined, and 15 seconds more for the character to load, before checking
  offsets, then asks you to mark the dig area there (Esc skips it) the first
  time; the session keeps that area for later sign ins. Remote Desktop is
  minimized once the area is marked or digging starts, and digging starts on
  its own once all is ready unless "Start digging there once DIG has loaded"
  is unticked. After that, Start, Stop, F1, Mark,
  Clear and Overlay in your window act on that session, and the window shows
  its status. Its overlay is a light one (the area's edge, ten frames a
  second at most), and Start turns it off; Overlay turns it back on.
  Restart session signs DigSession out (as administrator when its copy does
  not answer) and opens Remote Desktop again on a fresh copy; End session
  stops digging there and signs it out. At start, if a Windows update broke
  it, the macro offers the same repair once per Windows version. Every step
  and error goes to `logs\background.log`. RDP Wrapper (stascorp), its ini
  (sebaxakerhtc) and RDPWrapOffsetFinder (llccd) are third-party programs with
  no relation to this project; they go against the Windows licence and antivirus flags them. With a second
  session, the macro only reads the Roblox of its own.
- **Clicks past Trade and vehicle buttons.** When a player stands on you, or a
  vehicle is parked there, and their Trade, Driver or Passenger button covers
  the centre of the screen, the macro turns Shift Lock off for the clicks and
  clicks beside the button, then turns it back on to turn to the next spot.
- **Cancels purchase windows.** If a click opens a shop's purchase window (for example
  at the Magnet Crates), it presses Cancel and carries on.
- **Works an area.** With an area marked, it walks (Shift Lock, arrow keys and
  W/S) to the nearest free spot inside it, without waiting for holes to clear.
- **Digs in place** (experimental, Dig tab in Settings): it stays where it is
  and digs the spot you face at Start over and over. Before each dig it turns
  the camera to free ground with the mouse, clicks, and turns back before the
  minigame opens; the wait before turning back depends on your ping and is
  learned during the run. While the spot has no hole, as after a dig the
  rarity filter skipped, it clicks facing it without turning. Shift Lock must
  stay on. The area does not apply.
  It can also skip Divine and Prismatic digs, whose banner would show where
  you dig: they are cancelled before the first click.
  Normal digging is now almost as fast, so Dig in place is not worth its risk.
- **Turns with the mouse** (experimental, Dig tab in Settings): instead of the
  arrow keys, which turn the camera at about 120 degrees a second. It measures
  your camera sensitivity at Start. The background session keeps the arrows.
- **Moves like a player** (experimental, Dig tab, needs a dig area): after each
  dig the character keeps walking across the area with WASD, Shift Lock off,
  while the camera looks around, and clicks quick and often until the minigame
  opens. Its Style can instead take one short walk with W, A or D after each
  dig (now and then a few steps farther from the last hole) and dig where it
  stops if that spot is free, always step away from the last hole, or mix the
  three, changing every few minutes. When no short walk reaches a free spot it
  turns Shift Lock on and walks to a planned one. While a dig is
  open the camera is turned with a right-button drag that speeds up and slows
  down, and the next dig opens a varied moment after stopping. While another
  player is close enough to see, it waits longer before each dig and now and
  then clicks the Normal Spot. On the way to the Merchant and back it hops, and
  on the way there it often opens the glider. With the Player guard, it only pauses for a
  player within 30 studs who is not digging. Not with Dig in place nor in the
  background session.
- **Player guard** (Guard tab in Settings, recommended with Dig in place): when
  another player comes close enough for their camera to reach you (the game's
  camera zoom limit, 128 studs in DIG, plus 50), the run digs on for 1 to 4
  seconds, finishes the dig under way and waits with the shovel in hand, turning
  slowly part of the way towards the player (an option you can turn off). The other guards also keep the
  shovel in hand while they wait. It digs again once everyone has been farther than that for a
  few seconds. It can count all players, all but some usernames, or only some.
- **Watches for friends and players** (Guard tab): while a friend, or one of the
  usernames you list (with or without @), is in the server, wherever they are, the run pauses until
  they leave, stops, leaves the server (Esc, L, Enter) or keeps digging, as you
  choose. Friends are counted from the game's Friend Boost, all of them, all but
  some usernames, or only some; the game does not name them, so a listed
  username is counted by being in the server. Each arrival and departure is sent
  to Discord.
- **Watches for watchers** (Guard tab): a player without a shovel in hand who
  stands still within 60 studs of you for the minutes you choose (1 to 5) counts
  as watching you until they move away or leave. The same choice applies to
  them, and each one is sent to Discord.
- **Watches for followers** (Guard tab): a player who was also in two of your
  other servers in the last day counts as following you while they are in the
  server. Friends who join you count too. The usernames seen in each server are
  kept in `settings\servers-seen.json`.
- **Watches for DIG staff** (Guard tab): a member of DIG's Roblox group with a
  role from QA Tester up (testers, moderators, admins, developers) in the
  server counts until they leave. The members come from Roblox's public groups
  service once a day and are kept in `settings\dig-staff.json`.
- **Watches the chat** (Guard tab): a player who writes one of the words you
  list (macro, report, afk, bot and a few more by default) as a whole word in
  the chat counts while they are in the server. Your own messages and those already in the
  chat at Start are not counted, and each one is sent to Discord.
- While a guard holds the run, a short tap of the arrow keys every 10 minutes
  keeps Roblox from disconnecting you for being idle.
- **Turn off every guard** (bottom of the Guard tab): the next run starts with no
  guard at all, whatever each one is set to.
- At Start (button or F1), when a friend, a listed player, DIG staff or a
  follower is already in the server, a window lists them with **Stop** and
  **Continue anyway**. Those let in do not stop or pause the run while they stay.
- Pressing Enter in a field of usernames on the Guard tab shows each player's
  headshot, display name and user id from Roblox. **Yes, it's them** closes
  Settings; **No, it's not them** goes back to the field.
- **Sells the inventory** (Auto Sell, in Settings) when it reaches the amount
  you choose, with the Sell Anywhere gamepass or, without it, at the nearest
  Merchant: it walks to one within 100 studs, picks "I'd like to sell all my
  items." in its dialogue and walks back to where it stood. The way there must
  be clear.
- **Favorites items** (Auto favorite, in Settings, Items) right after the dig:
  it reads the game's "You dug up a ..." message and, when the item has a rarity
  you tick or the mutation, Shiny or Ancient you pick, searches it in the
  inventory and right-clicks it.
- **Uses a horn** (Auto Horn, in Settings) from the hotbar between digs whenever its weather
  (Rainy, Stormy) or event (Blue Moon, Meteor Shower) is not active. The horn
  and your shovel must be in the hotbar. The event horns only work at night, so
  by day a Horizon Horn from the hotbar skips to the night first. Clear, Foggy
  and Cloudy have no horn: Horizon Horns are used until that weather comes up.
  A **Combo** (under Auto Horn) adds a second horn of the other kind, used once
  the first goal is active: a weather during Blue Moon or Meteor Shower, or an
  event during Rainy or Stormy. With no horn chosen, it can instead skip Rainy
  and Stormy, whose effects cost frames, with a Horizon Horn (not during an
  event).
- **Places totems** (Auto Totem, in Settings): up to three different totems
  from the hotbar, at the centre of the area (or where you stand, without an
  area). When one runs out, it walks back and places it again. Switching it off
  keeps the chosen totems.
- **Swaps gear** (Gear swap, in Settings): while a chosen weather or event is active
  it opens the Equipment Bag from the hotbar, equips the chosen shovel and
  charm loadout, and puts the previous shovel and loadout back when it ends.
  The inventory (G) is closed first, since the bag does not work while it is
  open, and so is Roblox's chat, which covers part of the bag.
- **Reconnects** when Roblox shows Disconnected: after a minute it presses
  Reconnect, which returns to the same server, takes the shovel out of the
  hotbar again and carries on. When Roblox fails to connect (error 279, no
  Reconnect button), it rejoins as the Rejoin setting does. If the game kicks
  you instead, it stops.
- **Blocks and rejoins** (Guard tab): when another player is in the server,
  or stays within the chosen studs for the chosen time, it blocks them from
  Roblox's menu (People, their card, Block) and rejoins a public server, which
  Roblox does not share with a player you blocked. Only players whose card
  offers Add friend are blocked, so friends are never blocked. At most the
  chosen number of rejoins an hour; after that it pauses while they are there,
  keeps digging, stops, or blocks and rejoins again, as you choose. Blocks stay
  on your Roblox account.
- **Rejoins** (Servers tab) every chosen number of minutes, between digs, since a
  long stay in one server drops the frame rate: it closes Roblox and opens a
  public server of the place you are in, or your private server from the link
  in the Background tab. It leaves the server first. A public server waits a
  minute before joining, your private server opens at once. A minigame that stays open through lag, after the
  steps that close a stuck one and 30 s more, rejoins the same way. DIG puts
  you back where you left, on any server.
- **Keeps the PC awake** while it digs, so Windows does not sleep after its
  idle time. Closing a laptop's lid follows its own setting.
- **Warns when the PC is at its limit**: while the whole PC is 90% busy or
  more, a line under the status asks you to close other programs, as digs can
  be lost then.
- **Reports to Discord** (Discord tab in Settings) through a channel's webhook: a status
  message that updates every minute while digging (counters, last dig and
  money gained in the last hour), a report on a chosen interval, each dig
  of the rarities you tick (Secret by default) dug or lost, friends and watched players joining or leaving, reconnects and stops with a problem,
  and the summary when a run stops. Each kind can be ticked off. **Send status**
  posts the status at once.
- **Buttons on Discord** (Discord tab): with your own Discord bot (its token and
  a channel id), the macro posts a message with buttons to that channel: the
  current report, who is in the server, a screenshot of Roblox, start or stop,
  pause or resume after the current dig, and leave the server. Only the bot's
  owner can use them, and only they see the answers. **Invite the bot** opens
  Discord's page to add it to a server, and **Test** checks the token and the
  channel. A hidden PowerShell process
  (`shared\DigBotGateway.ps1`) keeps the bot connected while the macro is open.
- **Sums up each run** of a minute or more when it stops: length, digs per
  hour, rarities found, sold, time paused for nearby players and money gained,
  in a small window beside the macro's (can be turned off in Display) and on
  Discord. The History tab in Settings lists the last 100 of them, newest
  first, the background session's included, read back from the run logs.
- **Chisels a Charm** (Charm Chisel) until the stats you choose reach the rank
  you ask for, within a spending limit.
- **Overlay** on the game: holes, the area, dig spots and the next target. Its
  readings (holes nearby, area size) show in the window. Under Display in Settings
  each part can be switched on or off: the area, the holes, a dot over every
  other player (green far away, turning red as they come within Player guard's
  distance; one off the screen shows at its edge with an arrow their way), each player's distance in studs over their dot (off at first), each player's
  username between that distance and the dot (off at first),
  the Traveling Merchant with where it is, its distance and when it leaves,
  the meteor of a Meteor Shower with where it fell and the item it holds,
  boxes round the minigame's parts, and what the run is doing:
  totems with their circle, a line to the next spot, the horn or totem in use
  in the hotbar and the Dig in place spots. While the macro digs, it hides
  during the minigame. A switch there keeps it off while digging.
- **Showcase mode** for recording videos: covers your name, title and badges
  over your character, your name in the Equipment Bag, Journal and Bank, the
  server region and the game version in black. It is
  turned on under Display in Settings and stays saved.
- **Fast finish** (off by default, in Settings): at 11% depth or less it
  stops aiming and clicks as fast as possible, wherever the bar is or only
  while the bar is inside the Hit zone.
  **With shovel** limits it to one shovel, so a Gear swap shovel can dig
  without it.
- **Rarity choice** (in Settings): tick Prismatic, Divine, Secret or
  Primordial and every other dig is cancelled before the first click, by taking
  the shovel out again, so only those are dug. The window counts them as
  Skipped. **Skip just while** limits this to digs that start while a chosen
  weather or event is active; the rest are dug whatever their rarity.
- Stops with a message if Roblox closes, if it cannot read the game, if it leaves
  the area or if something fails several times in a row, and never leaves keys
  held down.

## Requirements

- Windows and [AutoHotkey v2](https://www.autohotkey.com/) (64-bit).
- Roblox installed from roblox.com (the Microsoft Store version cannot be read).
- **Shift Lock Switch** enabled in the Roblox settings.
- An internet connection when Roblox updates, to download the offsets for the
  new version from [Theo's Offsets](https://offsets.imtheo.lol). The macro
  checks them against the game, repairs the ones that come wrong and saves the
  result in `%LOCALAPPDATA%\dig-macro\settings\offsets.json`, which it uses
  until Roblox changes version.
  Until the new version is out there, it finds the pointers to the game in
  Roblox's memory (about 10 s, once per Roblox version: the result is saved
  the same way) and keeps the rest of the
  saved offsets. When the game does not read right with them, it finds again
  where objects keep their name, children, parent and class. Either way,
  each offset it reads is checked against the game, and one that moved is found
  again near where it was, or left out when that is not clear. One the download
  lacks starts from where the previous version had it. The check runs once
  Roblox's log shows you joined DIG, before Start, and the window shows
  "Finding offsets" while it searches.

## Usage

1. Open DIG and equip your shovel.
2. Run `DigMacro.ahk`. A small window appears, always on top of the game.
3. Optional: with **Mark**, drag over a clear patch of ground (about 15 × 15
   studs is enough) and stand inside it.
4. Press **Start**.

The window shows the state, the session counters, the weather and event, how
long the run has lasted, the area and a line listing what is switched on. While
a run digs it is minimized, and a small status window in its place shows the
time, digs done, lost, skipped and sold; clicks pass through it to the game,
wherever it sits. A passive run only minimizes the window. Every
option is set in **Settings** (the gear button), by tab: **Dig** (quick Normal Spot
clicks, Calibration and Fast finish, the rarity filter, Dig in place, mouse turns),
**Guard** (Player guard, friends, watched players), **Servers** (Block and rejoin,
Rejoin), **Items** (Auto Sell, Auto
favorite), **Events** (Auto Horn and its Combo, Auto Totem, Gear swap), **Alerts** (clips), **Discord**
(webhook, bot), **Display** (overlay layers, Showcase, run summary), **Background**,
**History** (past runs and who came near) and **Info** (help, Zip logs). The interface is in English; the Spanish translation has been
discontinued.

When a run stops, a summary shows what it dug and found and which players came
near. Its **Who came near** button lists each of them with their avatar,
display name, how long and at what times they were near, and who came with
them; the avatars are fetched from Roblox when the list opens. **Who came near**,
under History, opens the same list for earlier runs; so does a double click on a run
in History's list; one logged before this list
existed shows only the players its summary named, without times. A double click
on a player opens their Roblox profile in the browser; a right click also
copies their username or adds them to the watched players.

The game ignores clicks for a moment after the minigame opens, and some totems
or shovels make that moment longer. The macro learns it during the run from the
first clicks that go unregistered; **Adapting** shows at the bottom right of the
window while it does.
The window's title shows the version. At start the macro asks its update server on
Cloudflare for the latest version; when a newer version
is out, an **Update** button shows while the macro is stopped. It
downloads that version, checks its signature (every release is signed, and an
unsigned or altered one is never installed), installs it over the macro's files and restarts; if the new version does not start, the
previous one is put back. The previous version's files stay in `update/` until
the next update. Info in Settings also links to the release, to download it by
hand. The first start of each version shows what changed in it; Continue opens
the main window, and Info in Settings shows it again.
With Shift Lock on the cursor is locked to Roblox, so while the macro works it
is stopped with **F1**.
At Start the macro lists what Auto Horn, Auto Totem and Gear swap will need and
cannot find (a horn or totem missing from the hotbar, the Equipment Bag or the
chosen shovel), and asks before starting anyway. A shovel that is not in the
hotbar is put back in slot 1: the Equipment Bag equips the shovel next to it
for a second, then yours again.

The keys work while Roblox or a window of the macro is in front.

| Key | Action |
|---|---|
| F1 | Start or stop |
| F2 | Calibration mode: tries several click leads and writes them to the log |
| F3 | Show or hide the overlay |
| F4 | Mark the area by dragging over the ground (Esc cancels) |
| F5 | Clear the area |
| F8 | Exit |

Settings and logs are kept per Windows user in `%LOCALAPPDATA%\dig-macro`, so
every copy and version of the macro shares them. On its first start there, the
macro copies the `settings/` and `logs/` of an earlier version from its own
folder. The area is saved in `settings/area.json`; Auto Sell (and how it sells), Auto Horn, the Combo, the Chisel
spending limit, Showcase mode, Dig in place, Player guard, the friend guard, the watched players, Block and rejoin, quick Normal Spot clicks, Fast finish, the chosen rarities, Auto Totem, Gear swap (with the gear
to put back), the Discord webhook and bot, the overlay layers, the
last Settings tab shown and the window position in
`settings/dig.json`.
Each session leaves a log in `logs/`. **Zip logs**, under Info in Settings,
puts them all in one ZIP in that folder to share, with the saved
`settings/offsets.json` and, in a `background` folder, the background session's logs.

### Charm Chisel

1. Open the backpack on the Charms tab, with Shift Lock off.
2. In the window, switch to **Chisel**, press **Pick** and click the Charm's card
   in the game (Esc cancels).
3. Choose the minimum number of pips and, for each stat, the rank it must reach
   and on how many of its pips (when the Charm can roll several of the same).
   A percentage stat (%) and a flat stat (+) are separate rows. "Any rank" only
   asks for the stat to be there; "No target" ignores it. Other pips do not
   matter. Set the spending limit too. A Chisel also changes how many pips the
   Charm has. Under the targets, **Odds** shows how many Chisels the targets
   take on average and what they cost, estimated from your own logged Chisels
   of that Charm (from 30 on).
4. Press **Start** (or F1). The macro clicks the pencil and Yes, reads the price
   from the button and stops when the target is reached, when money runs short
   or when the next Chisel would go over the limit. **Stop** (or F1) ends it
   after the current Chisel. The card must be fully visible in the list.

If you set an Auto Sell limit at or below the number of items the game does not
sell (favourites, crates, tools), selling cannot bring the count down and the
macro stops.

## Tools

In `tools/`, for researching the game and checking changes (their messages are
in Spanish):

- `Explorer.ahk`: F6 saves the game's whole interface, F7 records the minigame
  and F9 records the camera, the character and objects appearing in the world.
- `Overlay.ahk`: the overlay on its own, with F5 to test walking to a point.
- `ReplayAim.ahk`: runs an F7 recording through the macro's aim.
- `SignRelease.ps1`: signs a release ZIP with the maintainer's private key.
- `update-worker/worker.js`: the Cloudflare Worker that serves the backup
  update source; `PublishBackup.ps1` publishes a signed release to it.

## Layout

- `DigMacro.ahk`: entry point.
- `shared/Dig*.ahk`: the macro (window, minigame, aim, turning, walking, area,
  overlay, Auto Sell, hotbar, Auto Horn, Auto Totem, Gear swap, reconnect, Charm Chisel,
  Showcase, Discord, update check).
- `shared/Memory.ahk`, `Read.ahk`, `Process.ahk`, `OffsetsRemote.ahk`,
  `Http.ahk`: memory and offsets reader, from XTernal.
- `shared/OffsetsRepair.ahk`, `OffsetsRepairWorld.ahk`: check each offset the
  macro reads against the game (GUI, and players, camera, parts and rule
  values) and find again the ones that moved.
- `shared/OffsetsDiscover.ahk`: finds the pointers to the game and the instance
  layout from Roblox's run-time type information when the offsets for its
  version are missing or wrong, or from the class names its descriptors point
  to should Roblox drop that information.
- `data/charms.json`: the pips each Charm can roll, taken from the Charms page
  of the [official DIG wiki](https://dig.miraheze.org/wiki/Charms).
- `library/JSON.ahk`: third-party library.

## Warning

Automating Roblox with external programs is against its Terms of Use and can
get the account suspended. Use it at your own risk.

## Licence

This project is a derivative work of **OpenMacro XTernal**, Copyright (c) 2026
(@anorexc), and is distributed under the same licence: **GNU Affero General
Public License, version 3.0 only (AGPL-3.0-only)**. See [`LICENSE`](LICENSE) and
[`NOTICE`](NOTICE), which must always accompany the code.

- You may use, study, modify and redistribute it, as long as your version is
  also published under AGPL-3.0 with its complete source code.
- It cannot be built into closed software, and the copyright, licence and
  attribution notices in the files cannot be removed.
- `library/` contains third-party code under its own licence.
