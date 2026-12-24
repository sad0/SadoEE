# SadoEE: multiple romances, any gender or race (spec)

Requested on G3 by Kalros (2026-11-09). John chose to build our own component (2026-12-05) instead of pointing players
to Tweaks Anthology's "Romance Cheats".

## Goal

The protagonist can romance several companions at once, whatever the protagonist's gender or race. This covers the
vanilla romances of BG1EE (incl. Siege of Dragonspear) and BG2EE/ToB, on BGEE, BG2EE and EET. With the big party,
every lover can travel in the party at the same time.

## Decisions (John, 2026-12-05)

| Topic | Decision |
|---|---|
| Scope | Vanilla romances of BG1EE/SoD and BG2EE/ToB. No romances from other mods (later, maybe). |
| Gender and race | Our component removes the gender and race checks itself (no Tweaks Anthology dependency). |
| Conflicts | Sub-component chosen at install: **vanilla conflicts** (the "choose between us" talks stay) or **no conflicts** (they are neutralised, every romance keeps going). |
| Gendered lines | Original texts kept. Only the checks change; some lines may use the wrong pronoun. |
| Activation | A WeiDU component plus an on/off switch on the SadoEE options page (M_SQOPT.lua / SQOPT.menu). |
| ToB epilogues | Every romanced companion gets their romance epilogue. |

## Work to do

1. **Inventory**: list every vanilla romance and its variables, per game: the romance-active globals, the start
   conditions (gender, race, other romance active), the conflict talks and the lines that end a romance, and the
   epilogue scripts/2DAs. Check what BG1EE/SoD really has (Corwin in SoD; whether others exist) and write it here.
2. **Checks**: patch the triggers that test gender and race in those dialogues/scripts. Patch them where they are
   (DLG/BCS), keyed on the triggers rather than state numbers, so other mods that touched the files still work.
3. **Conflicts**: "no conflicts" sub-component neutralises the triggers that start a conflict or end a romance
   because another one is active. "Vanilla conflicts" leaves them alone.
4. **Epilogues**: ToB end text shows the romance epilogue of every companion whose romance is active.
5. **In-game switch**: when off, the vanilla checks apply again (how: a global the patched triggers also test).
6. **Install order / compatibility**: with Tweaks Anthology's Romance Cheats installed, detect it and say so (skip or
   coexist, to decide during step 1). Still installed at the very end, like the rest of SadoEE.

## Inventory (vanilla BGEE + SoD, BG2EE + ToB, read 2026-12-05)

| Game | Romances | Start gated by gender / race | Rivalry |
|---|---|---|---|
| BGEE | Neera (NEERA_ROMANCE), Rasaad (RASAAD_ROMANCE), Dorn (DORN_ROMANCE1/2 timers) | Neera male (every step, 1 to 3), Rasaad female (start only; + good alignment, left as is), Dorn none | none: no file tests another lover's romance (see below) |
| SoD | Corwin, Dorn, Glint, Neera, Rasaad, Safana, Viconia, Voghiln (`bd_<npc>_romanceactive`) | BD<npc>.BCS `bd_<npc>_romancecheck` blocks: Glint, Neera, Safana, Viconia (+ race) male; Rasaad, Voghiln female; Corwin, Dorn none | J dialogues ("No one but you" sets the others to 3), BDROMnn scripts (rival talks) |
| BG2EE | Aerie, Anomen, Jaheira, Viconia (`<Npc>Match` set in BALDUR.BCS by gender + race), Dorn, Hexxat, Neera, Rasaad (own script, gender) | as listed | each NPC script's top blocks end the other romance; banter files hold the "choose between us" talks |
| ToB | the same 8 (`<Npc>RomanceActive` = 2) | NEER25, RASA25, HEXXA25 lovetalk start (gender) | the wraith (HGWRA01) takes the shape of one lover only (LovedOne) |

BGEE rivalry (read 2026-12-09, BGEE 2.7.3 + SoD merged, test copy eetclean-bgee): there is none. NEERA.BCS / NEERAJ, RASAAD.BCS / RASAADJ and
DORN.BCS / DORNJ never test another romance. DORN_ROMANCE_FIGHT is not a lover rivalry: DORNJ states 229-255 ("Who
dares gossip about me?") let the player name a companion, Dorn attacks that one (1..26 = the companion, 25 Rasaad,
26 Neera; 99 = over; each <NPC>Z dialogue sets -1). Only the player's choice starts it, so it is left as is. What did
block a multi-romance: Neera's last step (NEERA_ROMANCE 2 -> 3) also tests Gender(Player1,MALE); fixed 2026-12-09.

Epilogues: AR6200.BCS picks each NPC's romance epilogue from their own `<Npc>RomanceActive` = 2, so several lovers
already get several romance epilogues; nothing to patch. EET: the BG1 copies are NAME_.BCS, and SoD's talks of
Dorn, Neera, Rasaad, Viconia and Safana sit in their BG2 J dialogues.

## Implementation (SadoEE #36 / #37)

- `SadoEE/qol/romance/sq_romance.tpa` (source: SadoQoL `romance/`), `M_SQROM.lua`, options page row
  Party > Free romances (per save, global `SQ_ROM_VANILLA`: 0 = free, the default; 1 = vanilla).
- Gender / race: a script block that sets a romance, match or lovetalk variable to 1 (or moves a romance variable
  from n to n + 1, as BGEE's Neera does up to 3) gets
  `OR(2) Gender(...) Global("SQ_ROM_VANILLA","GLOBAL",0)` (and one more choice in a race list).
- #37 no conflicts: in each romanced NPC's own scripts and dialogues, tests on another romance become
  `EEex_LuaTrigger("return(SQRom_Cmp(SQRomV.<Var>,SQRomV.EQ|GT|LT,n))")` (a romance in progress reads as 0 while free),
  and setting another romance to 3 becomes `EEex_LuaAction("SQRom_End(SQRomV.<Var>)")` (only with the switch off).
  SoD's BDROMnn / BDPORT01 hold several romances: the owner of each block is the first romance it tests.
- ToB: Aerie gets the skip the other lovers already have when the wraith picked someone else (else her ToB
  lovetalks stop at ExpLoveTalk 5).

## Known limits

- BGEE main campaign: Viconia's interjection (VICONJ state 22) still ends Rasaad's romance (RASAAD_ROMANCE -1) when
  the player picks one of its two mocking replies: a player choice, not a rivalry, left as is.
- With #37, choosing another lover in a rival's dialogue (e.g. Dorn asking about Rasaad) no longer ends that romance;
  ending one is done in its own dialogues.
- A SoD romance whose check already failed with the switch off (romancecheck = 2) does not start later.
- Gendered lines stay as written (decision above).
- Tweaks Anthology's Romance Cheats is not detected: both patch by adding tests, so they can sit together, but this
  has not been tried.

## Done when

- A female human protagonist can start Aerie's and Jaheira's romances; a male half-orc can start Anomen's; with
  "no conflicts", both Aerie and Viconia keep going after the point where vanilla would end one of them.
- With "vanilla conflicts", the vanilla conflict talk still fires.
- With the in-game switch off, a new save behaves like vanilla.
- In ToB, the end text shows the romance epilogues of every active romance.
- BGEE (SoD) romance start conditions are lifted the same way.
- Tested on a test copy (never John's play installs), headless where possible.

## Test results (2026-12-05)

- Install: #36 on the EET 2.7.3 test copy (gender / race only, BAERIE untouched); #37 on the EET 2.7.3 test copy and on the BG2EE 2.7.3 test copy: installs cleanly; decompiled
  BALDUR, HEXXAT, NEERA, NEERA_, BDVICONI, JAHEIRA, AERI25, BDROM16, BAERIE, DORNJ show the expected rewrites.
- In game (BG2EE test copy, male human protagonist, headless gamescope):
  - switch on: AnomenMatch reset to 0 is set back to 1 by BALDUR.BCS (Anomen needs a female); switch off: stays 0;
  - switch off: Aerie (romance 2) ends Neera's romance (1 -> 3) through SQRom_End; switch on: Neera stays 1;
  - options page: the Party section lists Free romances; turning it off / on writes SQ_ROM_VANILLA 1 / 0.
- 2026-12-09: #37 on a copy of the EET test copy (eet-romance-rival): installs cleanly; NEERA_.BCS's last romance
  step (NEERA_ROMANCE 2 -> 3) now has the switch, no other patched script changed (SQ_ROM_VANILLA counts compared).
- 2026-12-09, in game (EET 2.7.3 test copies, headless gamescope, Lua driven; evidence in E:/Dev/_tests/romances-2026-12-09):
  - SoD: bd_neera_romancecheck on NEERA7 joining: female + switch on 1, female + switch off 2, male 1 either way;
  - BGEE Neera step 3 after rest: female + switch on 2 -> 3, female + switch off stays 2, male + switch off 2 -> 3;
  - ToB wraith (AERI25): LovedOne 2 -> Aerie ExpLoveTalk 5 -> 6, LovedOne 1 stays 5 (skip kept);
  - ToB epilogues (AR6200, Aerie and Viconia both at 2): both romance texts shown (AERIEND2 strref 73917, Viconia romance);
  - #37: Aerie at 2, Viconia at 1: switch on Viconia stays 1, switch off Viconia ends (3); #36: Viconia ends with either;
  - Tweaks Anthology v18 Romance Cheats (#3183: race, gender, multiple, nothing kills) then #37: both install, no
    error; Tweaks' blocks win (romances open and never end whatever the switch). Its "multiple" block also sets a
    romance back to 1 when LoveTalk < 36: a Tweaks behaviour, not ours.
- Not run in game: a whole romance from start to end.
