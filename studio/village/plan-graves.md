# Graves dug by day, and the common grave

The human, 2026-12-28: "Could we get more graves being dug as the player watches? A person after the third dies -> two villagers the next day go dig up a new grave -> the burial happens and if more than one person died -> the additional ones are thrown in a common grave".

Today (LOOK-5, `BurialRules`, `BurialDirector`): one burial a morning (6.5 to 9.5 h) for all who died the day before, three plots whose pit is open in the morning, mourners who are set up behind the player's back, nothing after the third.

◆ = chosen here, open to change.

## Rules (`BurialRules`, pure: the same for the same save and hour)
- **Who counts** stays as it is: people the player killed, by day of death, a day beginning at 05:00. New in `ValleyState`: how many died on each day (`burial_counts`, saved; an old save without it counts one a day).
- **One a day has a grave of their own**, the one who is most of the village (a villager before a watchman or a stranger). All others of that day go into the common grave ◆ also in the first three days: today they simply vanish.
- **Graves 1 to 3**: the plots of today, open in the morning as today. **From the 4th**: the 13 free places of `content_src/world/graves.json` (`plots`), in an order in which no spoil heap or mourner needs an older grave's ground. When all 16 are taken, everybody goes into the common grave ◆.
- **The common grave** ◆: a long pit at the back of the church, inside the outer dry wall (about z -11 to -16 in the church's frame, the poor north side), away from every plot, window and walked way. It is dug like the others the first time it is needed, stays open with earth and lime over the last layer, and grows fuller by the number in it. It never closes.

## The morning after
| Hour | What |
|---|---|
| 6.0 | Two diggers leave home with spades: living grown men of the village, no named person, nobody of a dead one's house where others are free ◆; women if there are no men, one digger if there is only one, nobody if there is none (then all happens unseen) |
| about 6.4 to 9.0 | They dig, about 2 minutes: turf off, knee deep, waist deep, one in the pit and one above towards the end; the heap grows as the pit does; now and then one leans on the spade. They miss Mass |
| 9.0 | The bell lets Mass out; mourners walk over from church in their own bodies, the priest at the head if he lives. The dead lie wrapped in linen by the grave (their own one) and on a hand bier by the common grave (the others) |
| about 9.3 to 10.3 | The two lower the body; the mourners stand as today, heads down, turning to a player who stays |
| 10.3 | Mourners go back to their day; the diggers fill the grave, the cross is set |
| about 10.6 to 11.4 | The two take the others one after another by shoulders and feet and swing them into the common grave; earth and lime over them. More than four ◆: the rest are in when nobody looks |
| 11.5 | Done, before Sext: on the fourth day the Regola wants everybody at noon |

- The common grave being needed for the first time on a morning: the diggers of that morning dig it after the burial, shallower and faster, or it is there when the player has not looked; whichever fits before 11.5.
- **Everything is a function of the hour.** Who comes at 8.0 finds the pit at its 8.0 depth. While the player looks, only work done by a body changes it; what lagged behind (diggers driven off, killed, stuck) is made good when nobody looks (`unseen`). A diggers' death or flight sends a replacement once ◆; after that the work is done unseen.
- Struck, or a fight close by: all flee as today. A child never digs, carries or stands at the common grave. No infant is brought.
- Nothing of it runs during an ambush, the Regola or in the Dream; the light level and body limits of `VillageDirector` hold.
- A load in the middle resumes by the hour.

## Models and clips (seen by the human in pictures before they go in)
Pit stages for a single grave and the common grave with real depth, a growing heap, spade, linen-wrapped dead (two or three shapes, whole body, no face), hand bier; clips for two: dig above ground, dig in the pit, lean on the spade, climb out, lift, carry (front and back in step), lower, swing and let go, fill in. No blood, no bare dead: grim and plain, in the look of the film Werwulf. A wrapped child is never shown ◆: a child killed with that setting on lies in the grave of its own, wrapped like the others and not made small.
