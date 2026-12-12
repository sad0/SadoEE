# SadoEE on Icewind Dale: Enhanced Edition (rough port)

SadoEE 1.0.15 is the first version that installs on **Icewind Dale: Enhanced Edition 2.7**. It is a **rough port**: SadoEE was made for Baldur's Gate, and on IWD:EE it has been tested less. Expect rough edges and please report them (see the end of this page).

## Requirements

- Icewind Dale: Enhanced Edition **2.7** (tested on the Steam version).
- **Windows**: [EEex](https://github.com/Bubb13/EEex/releases) **1.1.0 or newer** (the first version that supports IWD:EE 2.7).
- **Linux**: IEX support for IWD:EE is coming. Until it ships, SadoEE can't run natively on Linux IWD:EE.
- Install SadoEE last, after every other mod, like on Baldur's Gate.

## What works on IWD:EE

| # | Component | On IWD:EE |
|---|---|---|
| 0-4 | Party Stash | Yes. The BG2 look (recommended) or the BG1 look, laid out for IWD:EE's own inventory screen |
| 1 | Sorted loot | Yes |
| 5 | Stash weighs nothing | Yes |
| 10 | Rest camp | Yes. The parchment sits at the top left of the world map (IWD's map has no Travel button) |
| 12-15, 17, 50-53 | Camp people: Old Scholar, waiting members, Faceless, Faceless recruits, necromancer, priestess prices | Yes. They are built from IWD:EE creatures (IWD's people have no voices, so the camp is quiet) |
| 20-32, 34, 35 | Quality of life (trap detection and disarming, valuable containers, FPS counter, endless ammo, small footprint, lasting modes, attack-move, mouse buttons, keep gear, chests in the ground bar, Auto-Roller, allies clear the fog, join level) | They install. See the known limits below |
| 60 | Install every switchable feature, with the in-game SadoEE options page | Yes |

## Not available on IWD:EE

These components are skipped by the installer on IWD:EE:

- **#6, #7** campaign change options: Baldur's Gate's BG1 to SoD to BG2 moves.
- **#11** grand merchant: its catalogue is built on Baldur's Gate areas (maybe later).
- **#16** quest chronicle: Baldur's Gate's quests.
- **#33** NPC pairs, **#36 / #37** romances: Baldur's Gate's companions.
- **#40-#43** big party (maybe later).

## Known limits

- Tested so far on a WeiDU install of every component, and in game on Linux with an early IEX build: start-up, stash, camp trip and return, the camp's people, options page, Auto-Roller. **Not yet tested with EEex on Windows**, nor through a whole campaign.
- A few quality of life features patch the engine directly (endless ammo, attack-move, small footprint, keep gear, chests in the ground bar, respec at the camp). They only turn on for the engine builds SadoEE knows. If one does nothing on your game, please tell us which one.
- The SadoEE button of the Esc menu sits under Return on IWD:EE, because IWD's big logo takes the usual place.
- Other mods for IWD:EE (UI mods especially) have not been tested with SadoEE.

## Reporting a problem

Open an issue on [GitHub](https://github.com/sad0/SadoEE/issues) or post on the [Sado Mods Discord](https://discord.gg/3XzeQv7HeS). Please say it is **IWD:EE**, and include your WeiDU.log, your game version, whether you use EEex (Windows) or IEX (Linux), and what you did when it happened.
