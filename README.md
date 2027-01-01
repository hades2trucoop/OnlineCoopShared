# Online Co-op Shared

Take **2–4 players** through the Underworld to Chronos or across the Surface to Typhon. Trap enemies in your Cast while a friend attacks, vote on the next god, then pick different boons from the same reward.

**Windows · Hades II on Steam · Experimental fan mod**  
Back up your saves before playing. You'll find them in `C:\Users\<username>\Saved Games\Hades II`.

## What happens in a run

- **Fight together.** The mod synchronizes enemy positions, attacks, damage, summons and boss phases. Boss fights wait for the party to finish dialogue. Enemy health can scale with party size.
- **Combine builds.** Share Casts and effects like Weak, Daze and Freeze. Allies including Artemis, Heracles, Icarus and Nemesis contribute to the fight. Inspect teammates’ boons and Arcana, then compare results after the run.
- **Choose your route.** Vote by majority, require agreement or let the host decide. Each player rolls their own boon choices and shops independently.
- **Stay in the run.** Spectate surviving teammates if you fall. A friend can buy a Revive Token from Charon and choose whom to bring back. Reconnect after a drop or resume a shared save later, even with a different host.
- **Play special encounters.** Tackle Ephyra, the ships of Thessaly, Oceanus trapdoors, Fields cages, Infernal Troves and Chaos gates. Vote on Charon’s Zagreus contract when everyone qualifies.
- **Try Chaos Trials.** Fixed and random Trials require everyone to have access. Random Trials roll individual loadouts with the host’s Vows. Your unlocks determine Fear credit.

Use the **Co-op** menu at the Crossroads or in the boon screen to invite Steam friends, accept invites, check the party and adjust settings. Direct IP and LAN are also supported. 

**Experimental Dream Dives.** Form the party before entering, then let the host use the Dream gate first. Everyone needs the gate unlocked. The host sets the region order. Fallen teammates can follow the party after a boss clear without automatically receiving Dream Points. Dialogue and story eligibility can differ between saves.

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

To continue a shared run another day, everyone loads the save they played with. The game waits on a black screen with the same menu until the party is back. On this screen, guests should select **Wait for a friend’s invite** before the host invites them.

Only play with people you trust. Direct IP / LAN is in the Hell2Modding menu (usually the `Insert` key) under `Online Co-op`. For it, the host's UDP port 27777 has to be reachable.

## Settings

Choose **Your name** before connecting or set a new name for your next connection. **Settings** groups doors, combat, difficulty, boons, party display and startup options. Reload your save to apply gameplay changes. Startup and overlay changes need a restart. All of them are in the mod's config file (`Config editor` in r2modman), for example:

- `RouteVote`, `RouteVoteRule`: vote on doors, and how a vote is decided
- `ScaleEnemyHealth`, `EnemyHealthPerExtraPlayer`: enemy health for bigger parties
- `ReviveTokens`, `ReviveTokenCost`: revive tokens and their price
- `ShowOtherShots`, `PlayerOpacity`, `ShowHud`: what you see of the others
- `PlayerName`: your party alias for Steam and LAN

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
