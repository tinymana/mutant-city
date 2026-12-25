# Mutant City

A 4–8 player co-op PvE superhero game from Tiny Mana Studios. Roll random mutant powers, defend a Manhattan-scale city from randomly generated threats (street gangs up to titans and all-out wars), then rebuild what the fight destroyed to earn XP.

- **Website:** [www.mutant.city](https://www.mutant.city), from `website/` (GitHub Pages, `.github/workflows/pages.yml`)
- **Engine:** Godot 4.7 (Forward+, Jolt physics), typed GDScript, PC first

## Phase 1: vertical slice (playable now)

One procedurally built district, "The Docks": an 8 × 4 grid of city blocks by the harbor.

- **Mutation roll:** power set, travel power (inherited, or earned at level 2), origin and quirk
- **Seven power sets,** three powers each: Fire, Kinetic, Gravity, Ice/Water, Lightning, Sound, Mind, plus two extras from a list of nine (X at level 3, Z at level 7)
- **Destructible buildings:** floors crack, break and bring everything above them down
- **Patrol and rare events:** roam the district helping out; the Threat Director rolls muggings (common), Red Hand raids, Big Mo (rare) and titan attacks (very rare) from the district's threat level
- **City jobs:** always on: rebuild floors, put out building fires, help hurt residents, dig out trapped ones, clear wrecks, fix the street and serve at the shelter for XP
- **Comic look:** cel shading, halftone shadows, ink outlines, sound-effect lettering
- Co-op for up to 8 on your network or by address

## Controls

| Action | Keyboard and mouse | Controller |
| --- | --- | --- |
| Move / look | WASD / mouse | Left stick / right stick |
| Jump (hold to glide with Super leap) | Space | A |
| Sprint | Shift | Left stick click |
| Basic / heavy / area power | Left click / right click / Q | RT / LT / RB |
| Travel power | F (Flight: Space rises, C sinks) | LB |
| Interact (hold) | E | X |
| Radio (find trouble sooner) | R | Y |
| Pause | Esc | Start |

## Project layout

- `scripts/autoload/game.gd`: hero build, XP, input map
- `scripts/world/`: district generation, buildings and floors, cars, residents
- `scripts/hero/`, `scripts/powers/`: hero controller and the power sets
- `scripts/enemies/`: Red Hand gang and Big Mo
- `scripts/director/`: Threat Director (patrol and events) and city jobs
- `scripts/ui/`: title screen, HUD, comic UI kit
- `scripts/comic.gd`: cel shader, outlines, sound-effect lettering

## Tests

```
godot --headless --path . res://tests/smoke_test.tscn
```
Plays the whole loop headless (destruction, every power, patrol events, Big Mo, titans, city jobs, the creator, the patrol report) and exits with the number of failures.


## Character, missions and teams

- Your character (level, build, gear, power ranks, Clout, missions, story) saves to `user://character.json` (`scripts/autoload/rpg.gd`). Tests and screenshot tools turn `Game.day_ends` off, which also stops saves.
- **I** opens the hero sheet (gear, powers, missions). **E** talks to a contact. **G** teams up with a nearby hero, or lets a teammate go.
- Enemies drop gear in five rarities. Clout upgrades what you wear. Powers rank up 1 to 10 from the K.O.s they land; rank 5 unlocks a bonus.
- Districts have level ranges (`Island.LEVELS`). Two contacts live in each (`Rpg.CONTACTS`); the story is `Rpg.STORY`, odd jobs are `Rpg.TEMPLATES`.
- The other heroes (`scripts/hero/ally_hero.gd`) are run by the computer. There is no online play yet.

## City of Heroes, with a bill

- **Roles** (`scripts/hero/roles.gd`): Blaster, Scrapper, Tanker, Defender, Controller. Each trades power for a different deal on property damage. Pick one in the hero sheet (I).
- **City Debt** (`rpg.gd`): what you break and leave broken becomes debt when the patrol ends. While you owe, half your fighting XP goes to the city. City jobs and Clout pay it down.
- **Indoor jobs** (`job_site.gd`, `site_door.gd`, `breakable.gd`): contacts hand out indoor missions with a $250K security deposit. Break less, keep more. Four kinds (beat the boss, free hostages, defuse bombs, grab it and run) in six places, with a random layout each time.
- **One island** (`world/city.gd`): five districts end to end (400 x 1000 m), no loading screens. The next district is built a few milliseconds per frame as you approach, far ones are lit silhouettes, and ones you leave are packed away with their damage and your bill written down (`City.ledger`).
- **Sidekicks** (`hero/sidekick_roll.gd`, `hero/sidekick.gd`): every new game rolls a random one: 13 creatures, any size from 2.5 to 11 feet, six powers, nine bad habits. T throws them. Add a creature by adding an entry to `CREATURES` and a head in `dress()`.
- **New Game** (title screen): starts over with a new city, powers and sidekick. Old saves are renamed with the date and `.old`.
- **Report card** (`autoload/year_book.gd`, `ui/report_card.gd`): each finished day is a month. After December the mayor grades six subjects. A: a statue in every plaza (`world/statue.gd`). D: probation. F: jail (`JobSite` kind `jail`). Grade limits and jokes are in `YearBook.SUBJECTS`.
- **Villain groups** (`enemies/gangs.gd`): Red Hand, Local 88, The Static, The Encore, The Repo Men. Each has its own look, turf and trick.
- **Sound** (`autoload/sound.gd`): everything in `assets/audio` is generated by `tools/make_audio.py`. Swap any .ogg for a better one with the same name.
- **Mind powers** (`powers/psychic_powers.gd`): Mind Jab, Yeet (lift one villain, or a parked car, and throw it where you look) and Puppet Show (a whole crowd goes limp in the air and follows your eyes, then gets thrown; press Q again to throw early). Lifting and throwing live in `Enemy.levitate` and `Enemy.fling`.
- **Alien invasion** (`enemies/saucer.gd`, `threat_director.gd`): from threat 30. Saucers beam up residents; hit one mid-beam and it drops them. A saucer you shoot down lands somewhere, and the crash is on your bill (the harbor is free). Then the mothership comes down. Beat it and everyone comes home; run out of time and trust drops for each one taken. ALIEN TEST on the title screen starts one right away. Quick test: `res://tests/invasion_test.tscn`.
- **Phone version** (`ui/touch_pad.gd`): on a phone or tablet the game shows a thumb stick (push past the ring to sprint) and round power buttons, moves the panels clear of thumbs and notches, and picks lighter graphics (`gfx.gd`). Buttons press the same actions as the keyboard, so new actions only need a line in `TouchPad.LAYOUT`. Wording for thumbs goes through `Game.say(keys, thumbs)`; `Game.fit()` sets how big each menu is. Try it on a computer with `godot --path . -- --phone`. Test: `res://tests/touch_test.tscn`. Export presets for iPhone and Android are in `export_presets.cfg` (iPhone needs your Apple Team ID in the Export window).
- **Smooth movement** (`hero.gd`): the camera and body move on every drawn frame, not 60 times a second. Run at a car, a bench or a planter and you hop over it.
- **Pick-me-ups** (keys 1 to 4), including 20 seconds of insurance. **Badges** double as titles.
- **Graphics** (`gfx.gd`): LOW, MEDIUM or HIGH in the pause menu; steps down by itself if the game runs slowly.
- **Arch-nemesis** (`nemesis.gd`): from level 5 (a second at 12). Throws invoices, frames you for wrecks, learns the power that beat them and returns with a gadget. Three defeats is jail. Win and the phony charges are torn up; let them leave and you keep the bill.
- **Crumbling concrete** (`crumble.gd`, `debris.gd`): hits knock out sub-meter blocks around the impact. Holes show the rooms inside and you can fly through them. A floor falls when under 42% of its walls stand.
- **More to break**: roof water towers and billboards (`roof_prop.gd`), street craters (`crater.gd`), and wrecks whose gas tanks go off.
- **A city that remembers** (`city_pulse.gd`): shops close, people end up in tents, mood moves prices, crowds and crime. Damage is still there tomorrow; night crews fix about a third of it.

## Co-op

Title screen → PLAY WITH FRIENDS. One player opens their city, others join from the list (same network) or by address (UDP port 24642). The host's machine runs villains and events; each player owns their hero, bill, debt and loot; damage and repairs are shared. See `scripts/autoload/net.gd` and `scripts/hero/remote_hero.gd`. Titans, arch-nemeses and alien invasions are shared fights; what a nemesis pins on you goes on your own bill. Indoor jobs are still solo, and traffic and residents are local to each player. Test: `tests/net_test.sh path/to/godot`.
