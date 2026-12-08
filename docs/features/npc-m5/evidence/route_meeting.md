# Mrs. Wilson on the house-to-park walk (SIMULATED timeline, player parked away in the sim; scripted player, 0.15 s steps)

Player walk (modelled): spawn (5, 6) -> north sidewalk -> west crosswalk -> park gate (10, 13) (12 steps outbound), and back. Screen = 30x17 cell window ESTIMATE; notice = Manhattan <= 2; reach = static path <= 5 steps to a cell beside her.

| walk | start t (s) | she on screen | in notice range | within reach (<=5) | best reach (steps) | first reach at t (s) | Emma within reach |
|---|---|---|---|---|---|---|---|
| outbound | 3 | true | false | true | 3 | 4.0 | false |
| outbound | 20 | true | false | true | 5 | 21.2 | true |
| outbound | 45 | true | false | false | 13 | - | false |
| outbound | 75 | true | false | true | 5 | 76.2 | true |
| return | 120 | true | false | true | 3 | 120.3 | true |
| return | 240 | true | true | true | 1 | 240.0 | true |
| return | 360 | true | true | true | 1 | 360.0 | true |
| return | 480 | true | true | true | 1 | 480.1 | true |

Met (within reach at some step): outbound 3 of 4, return 4 of 4 (required: >= 3 each).

Revisit (within 5 cells of the outbound corridor, per 60 s window): 10 of 10 windows.
| window (s) | first moment (s) |
|---|---|
| 0-60 | 3.0 |
| 60-120 | 60.1 |
| 120-180 | 120.1 |
| 180-240 | 180.1 |
| 240-300 | 240.1 |
| 300-360 | 301.4 |
| 360-420 | 360.1 |
| 420-480 | 422.8 |
| 480-540 | 480.1 |
| 540-600 | 540.1 |
