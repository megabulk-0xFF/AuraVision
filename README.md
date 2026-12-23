# AuraVision

**1.0.0** · Megabulk · World of Warcraft Forever · Russian interface

Track your buffs, procs and target debuffs with timer bars and icons. Rogues and Druids in Cat Form can also see combo points under the target's cast bar.

[CurseForge](https://www.curseforge.com/wow/addons/auravision) · [Releases](https://github.com/megabulk-0xFF/AuraVision/releases) · [Changelog](CHANGELOG.md)

## Начало работы

1. Откройте редактор командой `/av`. При первой установке список эффектов пуст.
2. Перетащите умение или предмет на вкладку «Полоски». Аддон показывает распознанные усиления персонажа зелёным. Если у дебаффа цели другой ID, выберите строку и укажите ID эффекта.
3. Во вкладке «Мои проки» добавьте бафф по точному названию или ID самой ауры. Для прока можно выбрать полоску или иконку.
4. Перетащите строки в нужном порядке. Для эффектов со стаками можно задать порог отображения.

## Комбо-очки

Выберите `/av` → «Настройки» → «Комбо-очки». Разбойник по умолчанию видит зелёные клинки, друид в облике кошки — кошачьи глаза. В этом разделе можно сменить стиль, скрыть ряд или включить тест на 40 секунд. Без цели рядом с окном появится пример. При входе в бой тест завершится.

Стрелки сдвигают ряд на одну единицу, с зажатым Shift — на пять. «Сброс» возвращает стандартную высоту. В бою для отображения очков нужна видимая полоска здоровья цели.

## Профили

Профили разделены по персонажам и наборам талантов. Дважды щёлкните по имени профиля для переименования. Для переноса настроек между персонажами используйте «Экспорт» и «Импорт».

## English quick start

Type `/av` to open the editor. Drag a spell or item onto **Полоски** to track its effect. Use **Мои проки** to add a player buff by its exact name or aura ID. Drag rows to set their priority. Open **Настройки** to change the layout and preview combo points, even without a target. Use **Профили** to manage profiles by character and talent group.

- `/av move` toggles panel positioning. Use `/av move reset` to restore the default position.
- `/av procs` checks player buffs. `/av check` checks target effects.

## Installation and compatibility

Extract the release ZIP into `_forever_/Interface/AddOns/`. Check that the file is at `AddOns/AuraVision/AuraVision.toc` and restart WoW. The addon targets WoW Forever 1.60.1 (Interface 16001).

Combat restrictions can hide stack counts from addons. When that happens, a native WoW bar may appear below your preferred threshold. A bar may briefly flicker when stacks or targets change.

## License

All rights reserved by Megabulk. See [LICENSE](LICENSE).
