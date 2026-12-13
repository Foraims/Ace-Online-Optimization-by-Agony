ACE ONLINE OPTIMIZATION MOD
===========================

TWO FILES
---------
ACE-Optimization-Setup.exe        installs the mod (window with checkboxes)
ACE-Optimization-Uninstaller.exe  removes it again (no window, one message box)

HOW TO INSTALL
--------------
1. Double-click ACE-Optimization-Setup.exe
2. Press "Yes" on the prompt (it asks nothing else - the parts are pre-selected)
3. In the window:
     - the game folder is found automatically; if not, press "Portable..." and
       pick the folder that contains ACEonline.atm
     - tick / untick the parts you want (all ticked by default)
     - press INSTALL

HOW TO UNINSTALL
----------------
1. Close the game.
2. Double-click ACE-Optimization-Uninstaller.exe and wait (it can take a
   minute or two, it writes ~430 MB of original map files back).
3. "ACE Online Optimization Mod has been removed." appears when it is done.

The uninstaller is completely self-contained: it carries its own pristine copy
of every file the mod ever touches (including the big 512x512 map ground
textures), so it works even if you deleted the mod folder, the backups or the
installer itself. You do not have to install first - running it on a clean game
just puts the original files back.

NOTES
-----
- The setup file is a single self-contained executable. It unpacks to a
  temporary folder in %TEMP% and never touches your desktop.
- Both tools carry a pristine copy of every file they touch, so the
  uninstaller always restores the original game files byte-for-byte.
- Part "18-map-sky": on the flying maps (Robenia City Orbit, Chaos,
  Dimensional Corridor, Fantasy Flow, G-ARK, the Rock's Nest family, Bark City
  Skies, Mesos Floor) the sky is kept but its texture is shrunk
  (512x512 -> 64x64, clouds -> 128x128) so the horizon is still there; on every
  other map the sky + cloud files are removed completely. Part "19-water" removes
  the water surface with the same technique as the 2025 optimisation pack: both
  shared water textures
  (water.tex / black.tex) become one flat, opaque, dark 8x8 colour, so the
  shiny water plane, its reflection and its glare are gone everywhere. No .dat,
  no map data and no ms.wok is modified, so nothing about the map itself changes
  (this is the only water technique that never moved the ship on spawn).
  Part "20-sky-gate" redraws the mid-air warp portals as crisp bright
  rings instead of black smoke. UNINSTALL puts everything back.
- Part "23-map-textures" shrinks the ground macro textures inside every
  Res-Map\*.map from 512x512 JPEG to 4x4 JPEG (408 MB -> 427 KB in total).
  The map keeps its colours and layout, so you still recognise where you are,
  but all the fine detail is gone: much less video memory, much less texture
  traffic, and the fake backdrop past the map edge becomes invisible.
  Those files are up to 7 MB each, so the originals are NOT carried by the
  installer: they are shipped inside ACE-Optimization-Uninstaller.exe and put
  back from there. The installer never creates a backup folder in the game.
- Part "22-border-panels" (+ optional "24-border-panels-extra", OFF by default)
  removes the fake "the map still goes on" previews behind the map limit (baked terrain, water, scenery
  pictures). The COMPLETE reference set of 695 models is replaced by empty
  413-byte stubs (no mesh, transparent texture), exactly the way the reference
  client (ACEonline-Mod-H18) does it, so nothing is drawn past the end of the
  map. Part 22 (87 models) and part 24 (608 models) are both on by default; if a
  map ever behaves strangely, untick part 24 first.
  The originals are not shipped by the installer: they travel inside
  ACE-Optimization-Uninstaller.exe, so no backup folder is created in the game.

- Part "03-plasma-effects" (OFF by default) swaps steff.tex (the special-effect
  atlas) for the compact plasma atlas from the 2021 pack (5.16 MB -> 61 KB).
  spreff.tex is never modified: recolouring those sprites turned the sun/moon
  into a brown square and darkened the screen in third-person view.

- Part "32-map-textures" shrinks the per-map terrain DETAIL texture (the one that
  costs frames on rough ground) from 512x512 to 8x8 and stores it as lossless RLE
  TGA (entry re-decoded and pixel-compared before it is accepted). The minimap
  picture inside the same container is left completely default. 159 maps.

- Part "26-map-objects": EVERY map object that the field maps use becomes 8x8 -
  shared city objects and teleporters included (1100 models, 409 MB -> 36 MB).
  Only objects used exclusively by the six city maps stay at full quality (139).
  Meshes are never touched.

- Part "30-npc-effects" (EXPERIMENTAL, off by default) removes every non-combat
  effect from the 182 monster characters (6543 effect entries).
  The originals of parts 26/27 travel inside ACE-Optimization-Uninstaller.exe
  (uback) - the installer never creates a backup folder in the game.
- Part "29-options" drops in a tuned option.sys (same 144-byte struct size):
  sLowQuality = 1 (the engine clips particles / effect sprites when this is set -
  this is the flag that actually reduces the cost of monsters and NPCs),
  sTerrainEffectRender = 0 (no terrain detail effects) and sShadowState = 0
  (shadows off). Volumes, chat and controls are untouched. Uninstall restores
  your previous option.sys.
- Part "30-npc-effects" (EXPERIMENTAL, off by default) keeps at most one effect
  per body condition for every monster (182 characters, 2073 effect entries
  removed) inside objectinfo.inf, so the effect / particle load of monsters drops
  to the minimum. City NPCs and props are untouched. Enable only to test it.
- Part "33-npc-shots" works ONLY on NPC shots: the effects of the NPC projectile
  characters (objectinfo 075xxxxx / 079xxxxx) MINUS every effect that any player
  gear/weapon character uses. GUIDED shots get the plasma sprite in plasma orange,
  DIRECT shots are restored to their original effect with the particle density cut
  to 30%. 14 guided + 344 direct records. (The first version also touched effects
  your own standard gun fires, which crashed the client on the first shot.)


- Part "36-black-loading" replaces every loading / map-transition picture with a
  single black pixel: 55.9 MB -> 1.3 KB, so transitions are a plain black screen
  and load instantly.

- Your own _mods content is preserved: it is moved aside during install and
  put back afterwards.
- Nothing else is left behind in the game folder.
