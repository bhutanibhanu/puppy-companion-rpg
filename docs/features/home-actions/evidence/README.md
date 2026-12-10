# home-actions evidence (T3 to T12)

Every capture is a real window run (`--write-movie`, 30 fps, no `--headless`), production data, the real driver at **normal pace** (the real-keyboard tests, `home_tick_scale` 4, are ACCELERATED integration tests: the scaled clock also drives the prop glide, the nudges and the facing timing, only the grid steps stay real; these
captures run at the normal clock), judged frame by frame. `frame_check.gd` on the capture folders of T7 to T12: `frame_check: OK` (every last frame has content). Sheets are crops of the game's viewport (480 wide; the height follows the window, project `expand` behaviour, so 270 at the default window and more when stretched, camera-fix measured 480x301 fullscreen).
Anything not clearly shown is listed under "Not clearly shown".

| File | Run | Beats shown (what a reader can see in the frames) |
|---|---|---|
| `t3-props.png`, `t3-props-hook.png` | prop swaps | bowl empty/full, hook hanging/empty |
| `t5-feed-contact.png` | breakfast | the player steps back, the bowl is full, the puppy walks over on real steps and bobs at it, the bowl is empty, the player returns |
| `t6-leash-contact.png` | leash | red ring on the hook, the hook empty, `?` then `!`, the line from the collar to the player's hand (preview) during the clip, gone with the result text |
| `t7-kneel-cautious-contact.png` | meeting, Stay still, cautious | the player makes room, `...`, the puppy steps closer, steps back, comes again, heart at contact |
| `t7-call-playful-contact.png` | meeting, Call over, playful | "Biscuit!" bubble, the puppy hops, walks over, sits by the feet, heart |
| `t7-space-curious-contact.png` | meeting, Give space, curious | the puppy wanders to the far side, returns, heart |
| `t8-ball-contact.png` | ball | the ball appears at the player's side, rolls east along the rug (a small sprite), the puppy walks after it and stops with `?` on it, the ball rolls back, the puppy follows |
| `t8-tug-contact.png` | tug | the bone sprite beside the player, the puppy comes next to it and sits with `?`; the one-pixel nudge is **not visible in stills** (asserted in `test_home_toy.gd`) |
| `t9-rest-contact.png`, `t9-rest-bed-contact.png` | rest | the player steps aside, the puppy walks to the cell beside the bed (bed in the second sheet), `?`, sits, lies down with the `z` mark, stands up |
| `t10-guide-0.png`, `-1.png`, `-2.png` | checklist | none done, leash only, all three plus "Ready: the front door", on a faint plum backing in the top-left corner |
| `t12-second-new-game-contact.png` | a second New Game after a return to the title | the checklist unticked again, "Biscuit!" bubble, the puppy hops over and sits by the feet, heart, result text |

## Not clearly shown (reported, not claimed)

- The **hesitation** of the playful and default variants, and the **temperament differences** of every sequence beyond the three sampled for the meeting, the curious ball and tug and the curious rest:
  the other variants are pinned by data tests (four different step lists per sequence) but were not captured one by one.
- The tug's **nudge** and the puppy's **one-pixel jiggle** (too small for a still; the tests assert the sprite offset and the motion).
- The ball is small at this scale; it reads as a moving dot, which is the existing `prop_draft_ball.png`.
- The player sprite has no nudge, so the tug moves only the bone and the puppy; the text says so ("You and {puppy} pull on the bone toy").
- Other window sizes: not captured. The viewport height follows the window (project `expand`; 480x301 fullscreen was measured by camera-fix), so framing at another size is not claimed. The native display/fullscreen
  gap and a full normal-pace outing remain separate open items.
- The tug stills show the bone on the floor and a stationary player: they do not by themselves show two-party pulling. The motion claim rests on the bone nudge and the puppy's jiggle (asserted by tests as offsets),
  and a short normal-pace motion check is still part of visual acceptance.

## Tests that pin the same beats

`tests/opening/test_home_feeding.gd`, `test_home_leash.gd`, `test_home_first_meeting.gd`, `test_home_toy.gd`, `test_home_rest.gd`, `test_home_guidance.gd`, `test_home_outdoor_readability.gd` and the
production-path `test_home_prep_flow.gd` (three orders through real keys: meet, feed, leash; leash, feed, meet; feed, play, rest, leash, meet).
