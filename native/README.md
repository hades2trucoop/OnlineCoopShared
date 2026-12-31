# CoopSteam.dll

A small Lua library for Windows x64 made for this mod. It lets the Lua code use the Steam lobbies, invites and messages of the running game. MIT licence, not made by Valve.

- It uses the game's own `steam_api64.dll` and `lua52.dll` and changes neither.
- It opens and joins private lobbies, sends invites and notices those of friends, reads the names and IDs of online friends for the invite list, and passes the mod's messages between the members of the lobby (Steam Networking Messages, channel 27614).
- It takes messages only from members of the lobby.
- It contacts no other server, writes no files and starts no programs.

`src/net/steam.lua` loads it from the mod's own folder: the folder is put in `package.cpath` for that one `require` and taken out again.

## Build

In an x64 MSVC developer command prompt with the Windows SDK:

    cl /nologo /std:c++17 /EHsc /MT /LD /O2 /W4 /wd4191 steam.cpp shell32.lib /link /Brepro /out:CoopSteam.dll

SHA-256 of the file in `src`: `ac693cf4a480ff423db82c39e614362b3f57e1bd7fbd5d5dad7f5a0ff2bcdd90`
A different version of the compiler can give a different file.
