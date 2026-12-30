# ThreatPleb

Tank threat colors and percentages on enemy nameplates for OctoWoW (WoW 1.12).

Early version (0.1): tested against a simulated game, not yet in the real client.

## Install

1. In OctoLauncher: Addons, Add custom git addon, paste `https://github.com/swangful/threatpleb` (the repo must be public). Or copy this repo into `Interface\AddOns\threatpleb` by hand.
2. Turn on enemy nameplates (V).

## Colors

| Color | Meaning | Text |
|---|---|---|
| Green | Mob is on you | Closest challenger's % of your threat, when available |
| Orange | Still on you, challenger at 80%+ | Their % and name |
| Magenta | Mob is on someone else | Holder, plus your % if it is your target |

## Commands

- `/ot` shows SuperWoW, group, plate and server reply status
- `/ot test` toggles a color preview
- `/ot debug` prints server threat packets

## Notes

- Without SuperWoW only your current target is colored.
- Percentages come from the server and need a party or raid.
