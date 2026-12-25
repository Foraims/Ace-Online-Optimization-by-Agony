# ACE Optimization Mod

A client-side performance mod for **ACE Online**. It keeps the game's original look, balance and gameplay, but makes the client do much less work — lighter effects, smaller textures, simpler models and cleaner map data — so the game runs smoother, especially in combat.

Everything the mod changes can be put back with the included uninstaller.

## How to Set Up the Mod?

1. Go to the **Releases** page of this repository and download `ACE-Optimization-Setup.exe`.
2. Double-click the downloaded file and wait a moment for the installer to load.
3. Once the interface appears, click **Install**.
4. That's it! The installation is complete.

**Note:** If your game is installed in a different directory than the default one, select the **Portable** option in `ACE-Optimization-Setup.exe` and choose your game directory (the one containing `aceonline.atm`).

## How to Uninstall the Mod?

1. Go to the **Releases** page of this repository and download `ACE-Optimization-Uninstaller.exe`.
2. Double-click the downloaded file and wait a moment for the uninstaller to load.
3. Once the interface appears, click **Uninstall**.
4. That's it! The uninstallation is complete.

**Note:** If your game is installed in a different directory than the default one, click **Browse** in `ACE-Optimization-Uninstaller.exe` and select your game directory (the one containing `aceonline.atm`).

## How to Set Up Manually?

1. Go to the **Releases** page of this repository and download `ACE-Optimization-Manual-Install.7z`.
2. Extract the downloaded archive and follow the instructions provided in its `README.txt` file.

## What Does This Mod Do?

- **Makes combat effects much lighter.** Skill, weapon, impact, charge and city effects are simplified: particle counts are reduced or switched off, heavy 3D effect models are replaced with tiny sprites, and effect textures are shrunk.
- **Gives every standard weapon a new, very light shot effect.** Instead of the original heavy models, particles and trails, every standard weapon now fires the small glowing shot sprite of the game's own standard weapon "Drum", recoloured to the weapon's own colour (for example Epperiel purple, Kronos teal, Zelus green, Rantea orange) and blended so the colour stays clearly visible against the bright sky. It looks native to the game, you can still tell at a glance which weapon is firing, and each shot costs almost nothing.
- **Turns all advanced weapon effects into a simplified plasma.** Every advanced weapon (plasma) effect is converted to a heavily simplified variation of plasma: the shots keep their plasma look, but with far fewer particles, no heavy models or trails and much smaller textures.
- **Simplifies NPC and monster attacks.** Enemy fire effects are replaced by one small, uniform magenta "bud" model; the original trails, smoke and projectile effects are removed, so big fights with many enemies create far fewer particles and models.
- **Lightens map objects and world textures.** Map objects use tiny 8×8 textures (with their original colours), ground and detail textures are reduced to a few pixels. On sky maps the map objects use 8×8 textures while the skies and clouds stay clear at 128 px.
- **Cleans up cities and hubs.** Holograms, floating signs, glow objects, bubble objects and other decorative effects are removed or simplified.
- **Small extra savings.** Loading screens, radar/UI pieces, water and various effect textures are optimised too.
- **Fully reversible.** The uninstaller restores the original files, including the original game tables and textures.

## How Does It Optimize?

- **Fewer particles:** many effects emit one particle instead of dozens, or none at all, and the remaining ones live for a shorter time.
- **Smaller pictures instead of big ones:** large textures (256×256, 512×512, 1024×1024) are rebuilt as 8×8, 32×32 or 128×128 versions. The colours and the image format are kept, only the detail is reduced.
- **A simple effect instead of heavy models:** where an effect used several 3D models, animations and trails, the mod uses one small sprite (the new standard-weapon shot effect is the best example).
- **Nothing unnecessary is touched:** menus, physics, gameplay logic and sounds are left alone, and files that don't need to change stay exactly as they were.
- **Formats are preserved:** when a texture has to stay in its original format (TGA, JPEG, PNG), the same format, bit depth and pixel mode are used, so the game reads it exactly as before.

## Known Weaknesses and Limitations

- **Areas with many NPCs still lose FPS.** In zones crowded with NPCs the frame rate drops regardless of the mod. This is caused by the NPCs themselves being there (their models, animations and server/AI load), not by their effects; we could not reduce the quality of the NPCs themselves, so the mod does not help there.
- **Crowded maps were not tested.** We have not measured the mod in very crowded situations (large battles with many players, NPCs and effects at once), so the exact results there are unknown. Even so, in practice the mod still visibly performs better than other optimization mods in crowded fights.
- **Installer categories were not tested one by one.** The installer lets you choose categories (map, city / hub, skill, charge shot, standard weapon, advanced weapon (plasma), NPC, P.E.D (pet), general effects and low-HP burn effect), and each category contains its own final tuning, but the installer has only been tested with all categories selected. We do not know whether a category works correctly when it is installed on its own, so please install with all categories selected.
- **Standard weapon shots look different on purpose.** The original standard-weapon effects are replaced by a simple coloured glow in the weapon's own colour; the original shape, model and animation are not kept.
- **Not every effect in the game is covered.** A few rare, event-specific or mission-specific effects may still use their original (heavier) versions.
- **Client-side only.** The mod only changes how the game looks and how much work your computer does. It does not change gameplay, stats or server behaviour, and it cannot fix lag caused by your internet connection or the server.
- **Game updates can overwrite it.** After a major game update, run the installer again (or restore the files with the uninstaller first).
- **Keep the uninstaller.** It contains the original files needed to restore the game, which is why that package is large.

## Open Source and Usage Rights

This mod is open source under the **MIT License** (see [`LICENSE`](LICENSE)): you are free to use, modify, share and adapt the mod's own scripts, tools and modifications. The original game files included in the uninstaller (only so it can restore the game) belong to their respective rights holders and are **not** covered by that license.

## Benchmarks and Performance Comparisons

Empty map tests:
<img width="1920" height="1150" alt="ACE_Online_Benchmark_Report" src="https://github.com/user-attachments/assets/851f6ba4-5fec-4bc1-82f2-3ef863c2158c" />

Warp tests:
<img width="1920" height="1150" alt="ACE_Online_Warp_Time_Report" src="https://github.com/user-attachments/assets/98b854e0-080f-46ec-abdd-71ffd61081e2" />

## Visual comparisons

<img width="1920" height="1080" alt="Video_Compare_9" src="https://github.com/user-attachments/assets/fd0b69e6-260d-4954-9e9c-547f31a0f2b6" />
<img width="1920" height="1080" alt="Video_Compare_8" src="https://github.com/user-attachments/assets/33667513-3732-4a8f-b7eb-237ca6513506" />
<img width="1920" height="1080" alt="Video_Compare_7" src="https://github.com/user-attachments/assets/007693de-5a86-4a7b-b4d3-7298a292f791" />
<img width="1920" height="1080" alt="Video_Compare_6" src="https://github.com/user-attachments/assets/bc744730-4986-4ce4-94be-3a46e167beaf" />
<img width="1920" height="1080" alt="Video_Compare_5" src="https://github.com/user-attachments/assets/d19ba2ae-8b85-428d-abee-94698fca70f5" />
<img width="1920" height="1080" alt="Video_Compare_4" src="https://github.com/user-attachments/assets/bba6d278-d6d3-4cd6-966a-f9ad23068a45" />
<img width="1920" height="1080" alt="Video_Compare_3" src="https://github.com/user-attachments/assets/1a1b97ca-9dd2-4887-8a78-10c3f28484b2" />
<img width="1920" height="1080" alt="Video_Compare_2" src="https://github.com/user-attachments/assets/2a673690-8e59-4b4a-b205-c4566d3cdfff" />
<img width="1920" height="1080" alt="Video_Compare_1" src="https://github.com/user-attachments/assets/f553c776-3c8b-43d8-8ead-13b0e87106ad" />

Note: Charge shot is optimized differently — its shape was changed to a simple shape, and its charging, explosion and bullet effects were simplified alongside it.
