# Changelog

## [0.9.87]

Everyone needs the same version. Back up your saves before testing.

- Added experimental co-op Dream Dives. Guests follow the host’s region order. Delayed route messages no longer replace newer selections.
- Dream spectators can follow a confirmed boss clear without collecting a reward. This fixes a case where a fallen host stayed behind after Eris.
- The party shares the roll for Hypnos to appear after a Dream boss. Individual voice lines can differ.
- Loading a saved run waits for a connection choice before starting Steam invite listening. Choose **Wait for a friend’s invite** to receive one.
- Set your party name and browse six groups of settings from the saved-run screen, Crossroads or in-run co-op menu. Changes to your name apply on the next connection.
- Clarified case switching and Back navigation, and removed the recovery action from the hub.

## [0.9.81]

Everyone in the party needs this version. A player with another one is now told in the game which version to get.

The co-op menu

- Host, invite friends, answer invites, see the party and change settings in a menu in the game's own look. In the Crossroads the key named at the bottom left opens it (the one that shows your boons in a run). In a run it is behind the `Co-op` tab of the boon screen.
- The black screen after loading a shared run has the same menu and shows who is ready and who is missing.
- Invites show in the game, with Accept and Decline, and go away after 30 seconds.
- Changed settings count the next time you load a save from the main menu, never in the middle of a run.
- The mod's version is at the bottom right of the main menu.

Players

- Friends have the sparks of the laurel and the glow on the arm in every room, and the outline of the Dark Side hex.
- With the mod MelSkin: the colours some outfits give the sparks, the arm glow and the outline show for friends who have MelSkin, too.
- Friends no longer hold their weapons in the Crossroads.
- The boon screen shows your friends' boons and arcana more clearly.

Technical

- `CoopSteam.dll` is new, for the invites in the game. Its source code is in the `native` folder.

## [0.9.79]

Update the whole party. It still connects to 0.9.69 (protocol 627), but the fixes only work between players who have 0.9.79.

New

- "Save bug report of the last game" in the Online Co-op menu: after a crash, start the game again and it makes the same cleaned copy from the log of the game before.

Bosses

- While a boss waits for somebody still in a conversation, hits no longer put Daze and other curses on them.
- Summoned helpers and Typhon's eggs are only removed when they really are the ones the others have beaten.

Friends who join fights

- Heracles starts from the same place on every screen, also when Athena is there.
- Damage enemies do to each other is evened out separately from what Heracles, Icarus, Artemis and Nemesis do.

Enemies

- A mine is laid once for everyone, and fast dashes no longer keep the direction of the walk before.

Players

- The purple glow of the scythe (Aspect of Thanatos at full Mortality) shows for everyone in every room.
- A revival whose confirmation got lost on the way is made up for by itself, without a second Revive Token.
- The way out of the Crossroads no longer stays shut for a guest whose own vows limit Grasp, when the host's vows allow the Arcana the guest carries.
- A Random Trial's loadout comes back after the save is loaded again.

Crashes fixed

- When the host dropped out just as the party went into a miniboss room, the game closed for a player whose own save hasn't unlocked that fight.
- A hit that arrived after a player had fallen and was back in the Crossroads could close the game when the Arcana gave a Death Defiance.

## [0.9.69]

Update the whole party. It still connects to 0.9.40 (protocol 627), but the fixes only work between players who have 0.9.69.

New

- "Save bug report" in the Online Co-op menu: a copy of this game's log without your Windows user name, player names, addresses and IDs. It is saved beside LogOutput.log.

Bosses

- Everybody's hits count, also when one player's boss begins his next stage a moment before the others', or when one player has beaten him already.
- Stages change together. A boss no longer adds one more attack first.
- His helpers are the same for everyone, also when a stage ends while he calls them.
- He starts the fight at the same moment for all, and waits only once for somebody who loads very slowly.
- Whoever arrives late at a boss the others have beaten is through with him in moments, helpers included.

Enemies

- Enemies that dash while they attack follow the host's way on every screen, without being pulled back.
- The health of enemies matches much more closely between screens. In Olympus, those already wounded when you arrive were wounded differently for each player.
- Enemies that stand in a room from the start wake at the same moment for everyone.
- Hits on a wave count for a player whose wave comes a little later.

Friends who join fights

- A hit by Heracles, Icarus, Artemis or Nemesis takes the same health off an enemy on every screen.
- Heracles marks the same enemies for everyone, and his and Nemesis' contests have one score for the whole party.

Rift of Thessaly

- The ship's wheels offer the same kinds of reward on the same sides for everyone. Each player still picks their own.

## [0.9.56]

Update the whole party. It still connects to 0.9.40 (protocol 627), but the fixes only work between players who have 0.9.56.

Builds and curses

- Curses work together: wounds (Ares) and marks (Artemis, the raven, Hades) from one player count for everyone's damage and critical hits, and curses from different players count together for Origination.
- Hitch, Blitz and Froth also react to the hits of teammates.
- An enemy that one player turns into a sheep is a sheep for everyone, and a cast holds enemies in every game.

Vows and Trials

- The Vow of Time has one countdown for the whole party. It stands still while anybody is choosing something, talking or loading, and is shown above the party panel.
- Joining a random Chaos Trial after its first room no longer stops the game with an error.
- A friend's hit takes the hit shields of a vow off for everyone.

Enemies and bosses

- Enemies and bosses walk, run and face the same way on every screen.
- Boss health bars, stages and defeats stay together, also for a fallen player and for someone whose boss fell behind.
- Hits on the Shadow-Spiller in its fog count for everyone.
- Olympus' entrance starts its fight for the whole party.

Party

- Joining late works in rooms with two fights, and fights that the others have won are skipped for someone who comes back.
- Revive Tokens: exactly one is spent for each revival, also when two friends offer one or the answer comes late. After using yours you can buy a new one. Charon's sign shows when you already carry one.
- The party panel no longer goes missing in some rooms, names no longer cover each other, and messages no longer overlap.
- City of Ephyra, Oceanus' trapdoors and thrown casts look the same for everyone.
- Outfits of the MelSkin mod show for friends who have it, and as the usual dress for friends who don't.

## [0.9.40]

Update the whole party together. Back up your saves first.

- Fixed a victory timing issue that could leave players without Chaos Trial credit after killing the final boss. Repeated victory messages count only once.
- Guests now use inactive Vow effects when the game disables Vows.
- Fixed a spectator getting stuck during the Zagreus phase change. This remains an experimental build. A spectator may see Typhon linger at 1 HP until room completion arrives.

## [0.9.38 preview]

Update everyone to protocol 627.

- The host's vows set the combat rules. If the party's Fear exceeds your unlocked maximum, you can still win without earning a Fear record or Testament. Adjust Arcana before joining when the host limits Grasp.
- Charon's Zagreus contract follows the host's roll and requires party-wide access. Vote on it like any other door.
- All four random Chaos Trials use personal kit rolls and shared vows. The game keeps each player's own Trial eligibility, streaks and rewards.

## [0.9.37]

Update the whole party to protocol 626. Dream runs stay solo. The party sees a notice when someone tries the Dream door, and joining a Dream is blocked.

## [0.9.36]

Everyone in the party needs this version. It does not connect to 0.9.31 or older.

Added

- Chaos Trials together. The host picks a Trial at the Pitch-Black Stone, the others head out to join. Every player must have unlocked that Trial in their own save, and if someone hasn't, everybody reads who. Each player's own setup is handed back afterwards, and each keeps their own wins and rewards. A fallen player gets the win too. The random Trials are not included.
- "Share gold or a token" is always there in Charon's shops for everyone who is standing.

Changed

- Gates that cost health: voting costs nothing, and everyone pays only when the whole party goes through. If one player can't pay, everyone reads who, and the party votes again for another door.
- Doors open and everyone leaves at the same moment. Enemies wait until everyone can move.
- Boons: same place and same god for everyone, but each player gets their own three choices.
- Mourning Fields: same reward circles for everyone, and enemies there go for any player.
- Asphodel: one shared green ring.
- Friends and enemies move more smoothly on guests' screens.

Fixed

- Stutters in busy fights.
- A guest's screen could stay black for up to a minute when entering a room.
- A fallen player could get stuck when the others went on to the next room.
- Slow motion from one player's armor break or Death Defiance froze the others.
- Eris, Chaos gates and wells could appear for only some of the players.
- A white ball at the hand of a friend with the staff.

## [0.9.31]

- New icon. Works together with 0.9.30.

## [0.9.30]

First public version (protocol 623). Compared with OnlineCoop 0.1.10, which it is based on:

- Private Steam lobbies and invites.
- Enemies follow the host's game: movement, attacks, warnings and boss phases.
- Friends' attacks, casts, hexes, sprints and familiars are shown.
- Voting on doors, and the party leaves together.
- Watching after a fall, and Revive Tokens in Charon's shop.
- Friends' builds in the boon list, and the party's numbers after a run.
- Shared runs can be continued after everyone has quit.
