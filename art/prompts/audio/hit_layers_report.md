# Hit layers: measurements (#250)

Measured from the generated files; nobody has listened to them yet. A tier
step is only accepted when the net RMS (file plus catalog volume) rises by 1.5 dB or more, the
spectral centroid falls and the tail (to -24 dB below the loudest 20 ms)
gets longer.

| cue | variant | peak dBFS | RMS dBFS | net RMS (with catalog dB) | <150 Hz dB | 150-1500 Hz dB | >1500 Hz dB | centroid Hz | tail s (to -24 dB) |
|---|---|---|---|---|---|---|---|---|---|
| tackle_light | a | -9.0 | -16.1 | -22.1 | -2.5 | -9.8 | -4.8 | 1663 | 0.30 |
| tackle_light | b | -9.0 | -16.2 | -22.2 | -6.8 | -7.0 | -2.3 | 3230 | 0.32 |
| tackle_light | c | -9.0 | -14.7 | -20.7 | -1.0 | -10.3 | -9.3 | 517 | 0.32 |
| tackle | a | -8.0 | -15.0 | -20.0 | -2.3 | -7.9 | -6.0 | 981 | 0.44 |
| tackle | b | -8.0 | -14.9 | -19.9 | -6.2 | -8.6 | -2.1 | 2730 | 0.45 |
| tackle | c | -8.0 | -13.5 | -18.5 | -0.8 | -10.6 | -10.6 | 353 | 0.48 |
| big_hit | a | -7.0 | -14.0 | -17.0 | -2.2 | -7.5 | -6.6 | 838 | 0.62 |
| big_hit | b | -7.0 | -14.5 | -17.5 | -4.9 | -7.0 | -3.2 | 1827 | 0.61 |
| big_hit | c | -7.0 | -12.7 | -15.7 | -0.6 | -11.6 | -12.1 | 255 | 0.75 |
| big_hit_monster | a | -6.3 | -13.1 | -14.1 | -1.9 | -6.2 | -9.5 | 494 | 1.12 |
| big_hit_monster | b | -6.3 | -13.5 | -14.5 | -4.6 | -6.2 | -3.9 | 1440 | 1.00 |
| big_hit_monster | c | -6.3 | -11.6 | -12.6 | -0.6 | -10.3 | -13.4 | 212 | 1.14 |
| block_hit | a | -12.0 | -19.3 | -28.3 | -4.8 | -4.3 | -5.2 | 1210 | 0.26 |
| block_hit | b | -12.0 | -19.1 | -28.1 | -13.7 | -4.2 | -2.4 | 2869 | 0.26 |
| block_hit | c | -12.0 | -18.1 | -27.1 | -1.2 | -8.5 | -10.1 | 475 | 0.26 |

Tier steps all pass.
