# Online Co-op Shared

Play full Hades II runs with 2 to 4 players, over private Steam lobbies and invites. Everyone fights the same enemies and bosses in the same rooms, and builds their own Melinoë.

Experimental, unofficial fan mod. Windows, Steam version of the game.

**Make a backup copy of your save files before you use mods. On Windows, the save files are in `C:\Users\<username>\Saved Games\Hades II`.**

## Features

**A co-op menu in the game**

- Host, invite Steam friends, answer invites and see who is in the party, in a menu in the game's own look. It opens with one key in the Crossroads and from the boon screen during a run.
- An invite shows as a small card in the game, with Accept and Decline.
- The mod's settings are in the same menu.
- A player with another version of the mod is told which one to get.

**One fight for everyone**

- Enemies, bosses and their attacks are the same on every screen. Every player's hits count, and health stays in step.
- Bosses wait until everyone is there and change stages together. A player who arrives late catches up.
- Artemis, Heracles, Icarus and Nemesis fight for the whole party.
- Curses, casts and boons that react to them work together across the party.
- Enemy health grows with the size of the party.

**Your own build, one route**

- Everyone has their own boons, rewards and shops.
- Everyone votes on the next door. The most votes win, a tie is drawn by lot. The host can change that rule.
- See your friends' boons and arcana in your boon screen, and the party's results after the run.

**Nobody is out for good**

- If you fall, you watch the others. A Revive Token from Charon's shop brings a fallen friend back.
- If your connection drops, the mod reconnects you to the run.
- Shared runs can be continued another day. A waiting screen shows who is ready and who is still missing, and a different player can host than last time.

**Both routes, special rooms included**

- Underworld and surface, from the first room to Chronos and Typhon.
- City of Ephyra, the ships in the Rift of Thessaly, the locked trapdoors in Oceanus, the cages in the Fields of Mourning, Infernal Troves, and Chaos gates bought at a Well of Charon.
- Fixed and random Chaos Trials. Everyone needs to unlock the selected Trial. Random Trials roll each player's equipment separately.
- The host sets the party's Vows. Your own unlocks still determine Fear credit.
- Vote on Charon's Zagreus contract when everyone has access.

Dream runs are solo only for now. Direct IP / LAN is there as an alternative to Steam.

## Install

1. Install [r2modman](https://thunderstore.io/c/hades-ii/p/ebkr/r2modman/) (use `Manual Download`, then run the setup executable).
2. Find this mod on the `Online` tab, or use `Install with Mod Manager` on the mod's Thunderstore page. All dependencies are installed automatically.
3. Start the game through the mod manager using `Start Modded`.

If the manager can't find your game: open `Settings`, choose `Change Hades II directory`, and select `Hades2.exe` in the game's `Ship` folder.

Every player needs their own copy of the game and the same version of this mod.

## Play together

1. Everyone loads a save and waits in the Crossroads. Similar progress works best.
2. The host presses the key named at the bottom left (`Co-op`, the same key that shows your boons in a run) and chooses `Host and invite friends`, then a friend.
3. The invite shows in the friend's game. They press the key it names and choose `Accept`. Accepting in Steam works, too.
4. Start the run. During a run the menu is behind the `Co-op` tab of the boon screen.

To continue a shared run another day, everyone loads the save they played with. The game waits on a black screen with the same menu until the party is back.

Only play with people you trust. Direct IP / LAN is in the Hell2Modding menu (usually the `Insert` key) under `Online Co-op`. For it, the host's UDP port 27777 has to be reachable.

## Settings

The common ones are in the co-op menu. A change counts the next time you load a save from the main menu. All of them are in the mod's config file (`Config editor` in r2modman), for example:

- `RouteVote`, `RouteVoteRule`: vote on doors, and how a vote is decided
- `ScaleEnemyHealth`, `EnemyHealthPerExtraPlayer`: enemy health for bigger parties
- `ReviveTokens`, `ReviveTokenCost`: revive tokens and their price
- `ShowOtherShots`, `PlayerOpacity`, `ShowHud`: what you see of the others
- `PlayerName`: the name for Direct IP / LAN

## Good to know

- Finish or give up a shared run before you disable or remove the mod.
- Do not use it together with other co-op mods, such as OnlineCoop or OnlineCoopReloaded.
- Chaos Trials: every player must have unlocked the Trial in their own save. Random Trials roll equipment separately and use the host's vows.
- Small visual differences between players can happen, and a slow connection shows friends' attacks later.
- The mod contains `CoopSteam.dll`, a small library made for this mod. It connects the mod to Steam's lobbies, invites and messages. It is not made by Valve and not signed. Its [source code](https://github.com/hades2trucoop/OnlineCoopShared/tree/main/native) is public.
- To report a problem, open the Hell2Modding menu (usually the `Insert` key), choose `Online Co-op` and then `Save bug report`. After a crash, start the game again and choose `Save bug report of the last game`. The file is saved in the profile's `ReturnOfModding` folder, without your Windows user name, player names, addresses and IDs. Other mods may write things of their own, so have a look before you share it.

## AI Usage Disclaimer

This mod contains code created by Generative AI:
- The majority of the mod's core logic was created by Generative AI.
- Generative AI was used during bug fixing, for tests and to explain the game's codebase.
- The mod does not contain portraits, textures, voice lines or music created by Generative AI. In the game it uses the art that is already installed with Hades II.
- The mod's icon, description and changelog were created by Generative AI. The icon uses no artwork from the game.
- The following AI models were used: Claude (Anthropic) and GPT models (OpenAI).

## Credits

Based on [OnlineCoop 0.1.10](https://thunderstore.io/c/hades-ii/p/ARRAY/OnlineCoop/) by ARRAY / Scooby (MIT licence).

Thanks to the makers of Hell2Modding, ENVY, Chalk, ReLoad, SJSON and ModUtil.

Not affiliated with or endorsed by Supergiant Games or Valve.
