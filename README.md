<p align="center">
  <img src="images/readme/logo-black.png" width="96" alt="dig-macro">
  <img src="images/readme/logo-white.png" width="96" alt="dig-macro">
</p>

<h1 align="center">dig-macro</h1>

<p align="center">
  A free macro for the Roblox experience <b>DIG</b>.<br>
  It reads the game's memory, so it sees the real game instead of pixels on screen.
</p>

<p align="center">
  <a href="https://github.com/Jhdrs/dig-macro/releases/latest"><img src="https://img.shields.io/github/v/release/Jhdrs/dig-macro?label=download&style=for-the-badge&color=2ea043" alt="Download"></a>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Windows-10%20%7C%2011-0078D4" alt="Windows 10 and 11">
  <img src="https://img.shields.io/badge/AutoHotkey-v2-334455?logo=autohotkey" alt="AutoHotkey v2">
  <img src="https://img.shields.io/badge/licence-AGPL--3.0-blue" alt="AGPL-3.0">
</p>

> [!WARNING]
> Automating Roblox with external programs is against its Terms of Use and can get your account suspended. Use it at your own risk.

## Highlights

| | |
|---|---|
| ⛏️ **Digs on its own** | Predicts where the bar will be and clicks the Sweet Spot, falling back to the Normal Spot when Endurance runs low. |
| 🗺️ **Works an area** | Mark a patch of ground and it walks to the next free spot, never digging on a hole. |
| 🚶 **Moves like a player** | Walks around the area, looks around and varies its timing between digs (experimental). |
| 🛡️ **Guards** | Pauses, leaves or rejoins when a player comes near, a friend, a watched player or DIG staff joins, or someone mentions macros in the chat. |
| 💰 **Sells, horns and totems** | Auto Sell at the Merchant or anywhere, Auto Horn for the weather or event you want, Auto Totem and Gear swap. |
| 🔔 **Discord** | A live status message, alerts for the rarities you pick, and buttons to start, stop or check on it from your phone. |
| 👁️ **Overlay** | Holes, your area, other players, the Traveling Merchant and the meteor, drawn over the game. |
| 🔄 **Keeps going** | Reconnects after a disconnect, rejoins on a timer and updates itself with signed releases. |

## Getting started

**You need**

- Windows and [AutoHotkey v2](https://www.autohotkey.com/) (64-bit).
- Roblox from roblox.com (the Microsoft Store version cannot be read).
- **Shift Lock Switch** turned on in the Roblox settings.

**Then**

1. Download `dig-macro.zip` from the [latest release](https://github.com/Jhdrs/dig-macro/releases/latest) and unzip it.
2. Open DIG and equip your shovel.
3. Run `DigMacro.ahk`.
4. Optional: press **Mark** and drag over a clear patch of ground (about 15 × 15 studs), then stand inside it.
5. Press **Start**. Everything else is in **Settings** (the gear button).

| Key | Action |
|---|---|
| F1 | Start or stop |
| F2 | Calibration mode |
| F3 | Show or hide the overlay |
| F4 | Mark the area (Esc cancels) |
| F5 | Clear the area |
| F8 | Exit |

The keys work while Roblox or a window of the macro is in front.

<details>
<summary><b>More features</b></summary>

- **Passive mode**: only plays the minigame while you do everything else, boss fights included.
- **Rarity filter**: digs only the rarities you pick, always or during a chosen weather or event.
- **Fast finish**: clicks as fast as it can at the end of a dig.
- **Charm Chisel**: chisels a Charm until the stats you want reach the rank you ask for, within a spending limit, and shows the odds from your own Chisels.
- **Clips**: presses your recorder's clip key (Medal, Xbox Game Bar, OBS) after a high rarity or when a run stops with a problem.
- **Showcase mode**: hides your name, title, badges, server region and game version for videos.
- **Run summaries and History**: what each run dug, sold and earned, and who came near, with their avatars.
- **Dig in place** and **mouse turns** (experimental).
- **Light and dark theme**.
- **Background session** (experimental): digs in a second Windows session over Remote Desktop while you use the PC. Its setup installs RDP Wrapper, a third-party program that goes against the Windows licence and that antivirus flags; the Background tab explains each step before anything is installed.

</details>

<details>
<summary><b>Offsets, updates and your files</b></summary>

- **Offsets**: when Roblox updates, the macro downloads the new offsets from [Theo's Offsets](https://offsets.imtheo.lol), checks each one against the game and repairs the ones that moved. When a version is not out yet, it finds them in Roblox's memory itself (about 10 seconds, once per Roblox version).
- **Updates**: an **Update** button shows when a new version is out. Every release is signed, and an unsigned or altered one is never installed. If a new version fails to start, the previous one is put back.
- **Your files**: settings and logs are kept in `%LOCALAPPDATA%\dig-macro`, shared by every copy and version. **Zip logs** in Settings, Info packs the logs into one file to share when you report a problem.

</details>

<details>
<summary><b>For developers</b></summary>

- `DigMacro.ahk`: entry point.
- `shared/Dig*.ahk`: the macro.
- `shared/Memory.ahk`, `Read.ahk`, `Process.ahk`, `OffsetsRemote.ahk`, `Http.ahk`: memory and offsets reader, from XTernal.
- `shared/OffsetsRepair*.ahk`, `OffsetsDiscover.ahk`: check the offsets against the game and find the ones that moved or are missing.
- `data/charms.json`: the pips each Charm can roll, from the [official DIG wiki](https://dig.miraheze.org/wiki/Charms).
- `library/JSON.ahk`: third-party library.
- `tools/`: research tools for the game (`Explorer.ahk`, `Overlay.ahk`, `ReplayAim.ahk`) and the release tools (`SignRelease.ps1`, `PublishBackup.ps1`, `update-worker/`). Their messages are in Spanish.

</details>

## Problems

Known problems and their workarounds are listed in [Issues](https://github.com/Jhdrs/dig-macro/issues).

## Licence

Based on [OpenMacro XTernal](https://github.com/termx3/OpenMacro-XTernal), a memory macro for Fisch, Copyright (c) 2026 (@anorexc), and distributed under the same licence: **GNU Affero General Public License, version 3.0 only**. See [`LICENSE`](LICENSE) and [`NOTICE`](NOTICE).

You may use, study, change and share it, as long as your version is also published under AGPL-3.0 with its full source code. `library/` holds third-party code under its own licence.
