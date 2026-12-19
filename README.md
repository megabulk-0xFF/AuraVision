# AuraVision

**0.32 Beta** · Megabulk

AuraVision tracks your buffs, procs and target debuffs in World of Warcraft: Forever. Arrange effects by priority and choose a timer bar or a framed icon for each player proc.

## Getting started

1. Type `/av` to open the editor. A fresh installation starts empty.
2. Drag a spell into the editor to track a target effect. If the debuff uses a different spell ID, select **ID дебаффа** and enter the aura ID.
3. In **Мои проки**, add a player buff by its exact name or aura ID. Click its display button to switch between an icon and a bar.
4. Drag rows to reorder them. In **Настройки**, preview your layout for 40 seconds without entering combat.

## Profiles and layout

- Separate profiles for each character and talent group. Double-click a profile to rename it.
- Import and export individual profiles with a text code.
- Adjust opacity, fonts, bar dimensions, spacing and icon size.
- Set minimum stacks for recognized stackable effects.

## Beta limitations

Russian interface. Designed for WoW Forever 1.60.1 (Interface 16001). Combat restrictions can hide stack counts from addons. When that happens, a native WoW bar may appear below your preferred threshold. Brief flicker during stack or target changes is under investigation.

Use `/av move` to reposition the display, `/av move reset` to restore its position and `/av procs` to check player effects.

## Manual installation

Extract the release ZIP into `_forever_/Interface/AddOns/`. The resulting path should be `AddOns/AuraVision/AuraVision.toc`. Restart the game.

## По-русски

Откройте настройки командой `/av`. Добавьте дебаффы цели на вкладке «Полоски», а собственные усиления на вкладке «Мои проки». Для проков используйте ID самого баффа. Профили хранятся отдельно для каждого персонажа и набора талантов.

## License

All rights reserved by Megabulk. See [LICENSE](LICENSE).
