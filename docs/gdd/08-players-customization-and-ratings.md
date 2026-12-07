# Players: customization and ratings

Every player is a data record (bio + body + look + 18 ratings) rendered on one shared skeleton. Height and weight are real gameplay inputs, not just cosmetics: tall players catch higher, heavy players hit harder and accelerate slower.

**Bio and body**

| Field | Range / options | Gameplay effect |
| --- | --- | --- |
| First name, last name, nickname | Text (Steam on-screen keyboard on Deck) | Announcer uses nickname if set |
| Jersey number | 0 to 99, unique per team | Rendered live on the jersey by shader |
| Offense / defense position | QB, C, G, HB, WR, SL / DL, LB, CB, S | Sets play assignments and overall rating formula |
| Height | 5'6" to 6'10" | Catch reach, pass-deflection reach, hurdle clearance, QB vision over the line |
| Weight | 160 to 330 lb | Momentum in collisions, acceleration penalty, stamina drain |
| Throwing / dominant hand | Left / right | Throw animation mirroring |
| Age | 19 to 38 | Progression speed and decline in franchise |
| Archetype | Speedster, Possession, Bruiser, Field General, Scrambler, Ballhawk, Enforcer, Wall Runner | Sets starting rating shape |

**Look**

- Head presets (12 to 20 generated heads to start), skin tone slider, hair style and color, facial hair, eye black.
- Gear: helmet and face mask style, headband, sleeves, gloves, wristbands, visor, socks, shoe color, chains (street style).
- Body shape comes from height and weight: bone scaling for height, two blend shapes (lean and heavy) for weight.
- Celebration and taunt pick (from the animation set).
- Helmets: **randomized per player** (each generated player rolls helmet on or off; create-a-player has a toggle). Every head and hair style needs a helmet-on version, and helmets carry the team logo as a decal.

**Ratings** (40 to 99):

| Group | Ratings |
| --- | --- |
| Athletic | Speed, Acceleration, Agility, Strength, Jumping, Stamina |
| Ball skills | Catching, Carrying (fumble resistance), Throw Power, Throw Accuracy |
| Moves | Elusiveness (jukes, spins), Break Tackle (stiff arm, truck), Wall Game (wall moves success and height) |
| Line and defense | Blocking, Tackling, Hit Power, Coverage, Pass Rush |
| Mental | Awareness (AI decision quality when the human isn't controlling the player) |
| Flair | Style (Yeet Meter gain, style move success) |

**Overall rating** = weighted average of ratings by position, e.g. WR: 25% Speed, 25% Catching, 15% Agility, 15% Jumping, 10% Elusiveness, 10% Awareness. Weights live in a data table the Designer agent balances.

**Create-a-player rules:** a new player gets a budget of points to spread across ratings (by archetype), so nobody creates a 99-everything player. Height and weight shift the caps: a 6'8" WR has a higher Jumping cap and a lower Agility cap.
