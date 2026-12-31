# TFDuels 1.17.5

Vampire 1v1 duels for Project Rediscovered 1.6.6 (`discovery-12.01-1439418`).

You fight one opponent at a time on a floating 40 x 40 m block. There is no natural healing:
the only way to get health back is to deal damage. Win and you move up an arena, lose and you
move down, and the next round starts right away with a new gun.

## Download and update

**[Download the newest version](../../releases/latest)**: take the `TFDuels-....zip` file under Assets.

To update, close the game and the server, delete the old `TFDuels` folder in `<game folder>\Discovery\Mods`, and copy
in the new one. Do not copy over the old one: leftover files make the game reject the mod. Your settings are kept.
To hear about new versions, choose Watch > Custom > Releases at the top of this page.

## Contents

1. What is in this zip
2. Quick start
3. Installing TFDuels
4. Hosting a server
5. Joining a server
6. How a duel works
7. Keys
8. The menu (F4)
9. Round modifiers
10. Challenges
11. The practice bot
12. Guns and specializations
13. Optional mod: TFDuelsSights
14. Saved stats and settings
15. Updating and uninstalling
16. Troubleshooting
17. Good to know

---

## 1. What is in this zip

| Folder | What it is | Who needs it |
|---|---|---|
| `Mods/TFDuels` | The game mode: map, rules, menus, bot | The host and every player |
| `Optional/TFDuelsSights` | Makes players' own sights, skins and charms carry over | Only the host, only if wanted |

**Do not copy `TFDuelsSights` in without reading section 13.** Until you mark it as trusted,
the server will not start with it.

Do not add, remove or edit files inside the two mod folders. The game checks them against a list
and rejects a mod whose files do not match. That is also why this readme is outside them.

## 2. Quick start

1. Unzip this file.
2. Copy `Mods/TFDuels` into `<game folder>\Discovery\Mods\`.
3. In the launcher, check that TFDuels is on in the Mods tab.
4. In the server settings, choose the preset **TFDuels** and start the server.
5. Join it. While you are alone you fight the practice bot; the ladder starts when a second
   player arrives.

## 3. Installing TFDuels

`<game folder>` is the folder that contains `Discovery` and `Engine`.

1. Close the game and any running server. They lock the mod files.
2. Copy the whole `TFDuels` folder so that this file exists:

       <game folder>\Discovery\Mods\TFDuels\manifest.json

   If you see `Mods\TFDuels\TFDuels\manifest.json`, it is one folder too deep.
3. New mods are switched on by default. You can check in the launcher's Mods tab, or in
   `Discovery\Mods\enabled.json`:

       "TFDuels": { "enabled": true, "trusted": false }

TFDuels does **not** need to be trusted. It runs inside the normal mod sandbox.

## 4. Hosting a server

### From the launcher

Choose the preset **TFDuels** in the server settings and start the server. The preset sets the
map, the game mode and a limit of 12 players. Leave the launcher open: closing it stops the server.

### From a command line

Open PowerShell in the folder with the launcher, and use your launcher's file name:

    .\RediscoveredLauncher-0.5.1.exe --server --game-dir "<game folder>" --preset tfduels --port 7777

Useful options to add:

| Option | What it does |
|---|---|
| `--public` | Lists the server in the server browser. Without it the server is not listed. |
| `--hostname "My duels"` | The name in the server browser |
| `--description "..."` | The description in the server browser (up to 240 characters) |
| `--max-players 8` | A lower player limit |
| `--port 7777` | The game port (7777 is the default) |
| `--no-fakeip` | Direct connections instead of Steam's relay |
| `--address <your public IP>` | The address the server gives to players. Use it with `--no-fakeip`. |
| `--no-update` | Skips the update check when starting |

### Letting friends join over the internet

By default the connection goes through Steam's relay, which keeps your IP address hidden.

For direct connections, use `--no-fakeip --address <your public IP>`, forward the port (7777) in
your router for both UDP and TCP, and allow the game through your firewall. This can lower the
ping, but **players can then see your IP address**.

If friends cannot connect or cannot download the mod through the relay, forward the same port.

## 5. Joining a server

Join like any other server. If you do not have TFDuels, or have a different version, the game shows
"Server Mods Required" and offers **Download & Join**. You can also install the mod yourself as in
section 3. Players never need TFDuelsSights.

## 6. How a duel works

**The ladder**

- Players stand in ranked order: the top two fight in arena 1, the next two in arena 2, and so on.
- All ladder duels start together. When every one is decided, winners move up one arena, losers move
  down one, and the next round begins.
- With an odd number of players, one waits and joins at the bottom next round.

**A round**

- The first 2 seconds are a countdown in which nobody can be hurt.
- Then the damage you deal to your opponent is added to your own health, up to your maximum.
  The last hit on somebody with 5 health left gives you 5, not the gun's full damage.
- Health never comes back by itself.
- You lose if you die or fall off the block.
- After 90 seconds, whoever has the larger share of their health left wins.
- You can only hurt your own opponent, and nobody in another arena can see, hear or hit you.

**Loadouts**

- Both players get the same class, gun and specialization. There are no gadgets.
- Ammo never runs out, so there is no reloading. After a full magazine's worth of shots without
  letting go of the trigger, the recoil pattern starts over, as it would after a reload.

**After a round**

- A panel at the bottom shows who won, the gun, the damage, accuracy and headshots of both players,
  and whether your opponent plays on a controller or on mouse and keyboard (MNK).
- If your next opponent is somebody else, the same panel offers a rematch for 2 seconds. If you both press
  F6, you face each other again in the following round.

**Hit registration** is a little more forgiving than usual: when your screen and the server disagree
slightly about a hit on a player, the server more often accepts what you saw.

**Walking while aiming** works as in the real game. Rediscovered 1.6.6 does not slow you down while
you aim with most of the guns: the server never learns that you are aiming. TFDuels fixes that, so
every gun with an aim button walks at the speed of its class: Light 2.5 m/s, Medium 2.0 m/s, Heavy
1.8 m/s and 1.38 m/s with the M134. The Heavy values are those of the real game since update 12.7.0;
Rediscovered still has 1.5 m/s. Only this mode changes; other modes stay as they are.

## 7. Keys

The keys you can use right now are always listed in the top left corner.

| Key | What it does |
|---|---|
| F4 | Opens and closes the menu (Escape also closes it) |
| Tab (hold) | Scoreboard: arenas, everyone's stats and input (controller or MNK), and your ping, packet loss and jitter |
| F2 | Rest, or rejoin the ladder. Resting during a duel loses it. |
| F3 | While resting: start or stop spectating |
| Left / right click | While spectating: switch player |
| F5 | While resting or spectating: fight the bot. In a bot fight: stop it. |
| F6 | Accept a challenge or a rematch |

Resting puts you on a separate block where nothing can hurt you.

## 8. The menu (F4)

**WEAPONS**: choose the guns you like, one by one, by class, or with a preset: Automatics,
Semi-autos, Bursts, Precision, Close range or Everything. You can also choose between Evasive Dash
and Grappling Hook for Light.

- If both players have picked guns, they take turns: one round uses your list, the next uses theirs.
- If only one player has, about one round in five is random and the rest use that player's list.
- If nobody has, every round is random.
- Both players always get the same gun. The corner shows whether it was YOUR PICK, THEIR PICK or
  RANDOM.

**BOT**: practice bot settings, see section 11.

**PLAYERS**: everyone on the server, with a button to challenge them, see section 10.

**STATS**: your all-time stats, your results with each gun, and the server's top 10.

**MODIFIERS**: the round modifiers you would like to see, see section 9.

**COMMENTATORS**, at the top on every page: turns the voices that talk about your kills on or off.
It only counts for you and is remembered.

Changes to your guns and modifiers count from the next round.

## 9. Round modifiers

A modifier changes the rules for one round, for both players. A round never has more than one, and
a modifier nobody picked never comes up.

| Modifier | What it does |
|---|---|
| CLOSE RANGE | You both have to stay inside a small 12 x 12 m square. |
| LONG RANGE | You both have to stay on your own side, at least 20 m apart. |
| SKY FIGHT | Every time you land, you are launched into the air again. |
| TAKE TURNS FLYING | One flies, the other stays down. Then you swap. |
| 500 HEALTH | You both have 500 health, whatever the class. |
| 100 HEALTH | You both have 100 health, whatever the class. |
| SPEED BOOST | You both run 40% faster. |
| LOW GRAVITY | Jumps and falls are slow. |
| SUPER JUMP | Jumps are more than three times as high. |
| KNOCKBACK | Hits push you back. Mind the edge. |
| HEADSHOTS ONLY | Everything else does nothing. Never comes up with the CL-40. |
| NO HEALING | Damage you deal does not heal you. |

How often one comes up, in the ladder and in challenges:

- You both picked at least one of the same: a 20% chance per round of one you both picked.
- You picked nothing in common: a 10% chance per round of one that only one of you picked.
- Neither of you picked anything: never.

Against the bot, every round gets one of your picks. CLOSE RANGE and LONG RANGE draw lines on the
floor, and you are pushed back if you cross them.

## 10. Challenges

1. Open the menu, go to PLAYERS and press CHALLENGE next to a name.
2. They have 12 seconds to accept with F6. If one of you is in a ladder duel, the challenge starts
   once that is over.
3. You both choose modifiers. You can see what the other one wants. Whoever sent the challenge also
   sets its length: first to 3, 5, 7 or 10 wins.
4. It starts when you are both ready, or after 30 seconds.
5. Afterwards you have 8 seconds to play it again, if you both press F6.

Challenges run in an arena of their own beside the ladder. F2 gives up.

## 11. The practice bot

You face it automatically while you are alone in the ladder. To fight it at any other time, use
FIGHT THE BOT in the menu, or F5 while resting. Bot fights do not count towards all-time stats.

| Setting | Choices |
|---|---|
| Accuracy | 0% (it does not shoot) to 90%, in steps of 10 |
| Movement | Stands still, slow, normal, fast |
| Jump and crouch | On or off |
| Distance | Any, close, medium, far |
| Health | Half, normal, double, 4 times |
| Class | Same as you, Light, Medium, Heavy |

You always get the guns you picked under WEAPONS, so pick a single gun to practise with just that
one. Up to 6 bot fights can run at once. Each bot costs the server about as much as a player.

## 12. Guns and specializations

| Class | Guns | Specialization |
|---|---|---|
| Light | V9S, 93R, SR-84, M11, XP-54, LH1, ARN-220, Lightning Gun | Evasive Dash or Grappling Hook |
| Medium | AKM, R .357, CL-40, P90, CB-01 Repeater, FCAR, Pike-556, FAMAS, Lightning Gun | Shockwave |
| Heavy | ShAK-50, BFR Titan, Lewis Gun, M60, .50 Akimbo, Lightning Gun | None |

**Lightning Gun**: a new gun made for this mod, on every class. You can switch it on or off for each
class in the menu. It fires one steady beam for as long as you hold the trigger. 10 damage per hit,
20 hits per second, out to 25 m and not a step further. No recoil, no spread and no extra damage for
headshots, so only your tracking counts. On Heavy that makes for long duels. The Long range and
Headshots only modifiers never come up with it. On your own screen you only see its two prongs at the
bottom; everyone else sees the whole gun. The kill feed shows it with the P90's picture. Its stats are
counted together for all classes.

Shotguns, the MGL32, the minigun, the flamethrower, bows, throwing knives and melee weapons are left
out on purpose.

---

## 13. Optional mod: TFDuelsSights

### What it does

In the normal game your sights, weapon skins and charms are saved separately for each of your
contestants, and only the contestant you last selected comes into a match. TFDuels changes your
class all the time, so without this mod you would usually only see your own sights on **one** class
and default sights on the others.

TFDuelsSights fixes that. Whenever a player gets a gun, it:

1. looks through that player's own contestants for one of the class they are about to play,
2. prefers one that has that gun equipped, then one with a sight for it, then one with a skin for it,
3. copies that contestant's weapon looks (sights, skins and charms) onto the gun for this round.

It also works for TFPractice and TFMGE, and does nothing on other maps, and it does not give anybody items they have not set up themselves.

### What players have to do

Nothing to install. To get a sight on a gun, set it on a contestant of the right class in the
game's own loadout menu. For all three classes you need a Light, a Medium and a Heavy contestant.

### Why it has to be trusted

Contestants are account data, and the mod sandbox does not let mods read that. So this mod asks for
the sandbox to be switched off, and it only runs if you agree by marking it as trusted.

**A trusted mod can do anything on the computer it runs on that your user account can do.** That is
true of every trusted mod, so do not take our word for it: read
`Optional/TFDuelsSights/Script/TFDuelsSights.as` first. It is about 100 lines of plain text, and it
is the only script in the mod. If you are not comfortable with that, leave the mod out. TFDuels works
without it.

### Setting it up (host only)

1. Install TFDuels first (section 3).
2. Close the game and the server.
3. Copy the whole `Optional/TFDuelsSights` folder so that this file exists:

       <game folder>\Discovery\Mods\TFDuelsSights\manifest.json

4. **Before you start anything**, mark it as trusted in one of these two ways:
   - In the launcher's Mods tab, press **Trust** for TFDuelsSights. The launcher warns you that the
     mod is not verified by the Project Rediscovered developers and asks you to confirm.
   - Or edit `Discovery\Mods\enabled.json`. Add the TFDuelsSights line and keep everything else:

         "TFDuels": { "enabled": true, "trusted": false },
         "TFDuelsSights": { "enabled": true, "trusted": true }

     Entries are separated by commas, with none after the last one.
5. Start the server.

### Checking that it works

The server log is `Discovery\Binaries\Win64\rd-server.log`. Near the top it should say:

    mounted TFDuels 1.17.5 (sandboxed)
    mounted TFDuelsSights 1.1.1 (trusted-unsigned)

A warning about "trusting unsigned capabilities.json" is normal. When a player gets a gun there is a
line starting with `[TFDuelsSights]` with the gun, how many contestants the player has, and the
sight that was used. "None of this class" means they have no contestant of that class.

### Removing it

Close the server and delete `Discovery\Mods\TFDuelsSights`, or switch it off in the Mods tab.

---

## 14. Saved stats and settings

| What | Where |
|---|---|
| All-time stats (host) | `Discovery\Saved\ModData\Server\TFDuels\stats.txt` |
| Your own menu choices (player) | `Discovery\Saved\ModData\Client\TFDuels\settings.txt` |

- Only duels between two people count towards all-time stats.
- `stats.txt` contains players' account ids and names. Please do not post it publicly.
- To reset all stats, stop the server and delete `stats.txt`. To reset one player, stop the server
  and delete their line. Make a copy first.

## 15. Updating and uninstalling

**Updating:** close the game and the server, delete the old `TFDuels` folder in `Discovery\Mods`, and
copy in the new one. Do not copy over the old one: leftover files make the game reject the mod.
Stats and settings are stored elsewhere and are kept.

**Uninstalling:** close everything and delete the `TFDuels` and `TFDuelsSights` folders in
`Discovery\Mods`. To remove saved data too, delete the TFDuels folders listed in section 14.

## 16. Troubleshooting

**The server stops right after starting, and the log says "TFDuelsSights: signed capabilities.json
missing manifestSha256".**
TFDuelsSights is installed but not trusted. Trust it (section 13), switch it off or delete it.

**The TFDuels preset is not in the list.**
The mod is off or in the wrong folder. Check section 3, then restart the launcher.

**The mod is rejected because of a wrong hash or an unlisted file.**
Something in the mod folder was changed, or an old version is mixed in. Delete the folder and copy it
in again.

**Files cannot be deleted or replaced.**
The game or a server is still running from that folder.

**The log says "destruction graph build failed: no destructible bones in world".**
Harmless. Nothing on this map can be destroyed.

**Sights only work on one class.**
That is what happens without TFDuelsSights. With it, check that the player has a contestant of the
other classes with a sight on that gun.

**Players cannot connect.**
Check that everyone has the same game version, then see "Letting friends join" in section 4.

**Something else.**
Look for lines with `[error]` in `Discovery\Binaries\Win64\rd-server.log` (server) or `rd.log`
(player).

## 17. Good to know

- The mod's scripts are plain text files (`.as`), because that is how the game loads them.
- Made for exactly the game version at the top. Other versions may refuse to load it.
- This is a fan-made mod. It is not made or checked by Embark or the Project Rediscovered developers.
- Floor and wall textures: Kenney Prototype Textures (CC0).

## Source

`Source/TFDuels` and `Source/TFDuelsSights` are what the mods are built from. You do not need them to play. The scripts are
AngelScript (`.as`). To build, close the game and the server and run this in the game folder, which has the mod kit in `Authoring`:

    .\Authoring\Tools\Build-Mod.ps1 <path>\Source\TFDuels\mod.json -Install

After building TFDuelsSights, copy its `capabilities.json` into the built mod folder; the build does not do that.

The `make_` scripts and `ui` generate files in `Assets` and some of the scripts. Run them from the `Source` folder. `make_lightning.py` also needs the raw shape of the gun, which is not in here; the finished model is in `Source/TFDuels/Assets`.
