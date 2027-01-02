# Light on the wardrobe

| | |
|---|---|
| **Slug** | `wardrobe-light` |
| **Status** | active |
| **Started / last update** | 2027-01-02 / 2027-01-02 |
| **Budget** | 2 evenings, ≤ €120 |
| **Roadmap** | #98 |

## Brief

- **Purpose** — indirect light in the living room that can also go with the music.
- **Goal** — an LED strip on top of the wardrobe lights the ceiling: warm white for every day, colour and effects that
  react to sound when wanted.
- **Non-goals / scope** — only this one light. Home Assistant, names and the other lamps belong to
  [`home-lighting`](home-lighting.md).
- **Context** — the wardrobe is 300 cm wide, with 15 cm to the ceiling. The living room plays music from `wohnzimmer`
  ([`spotipy`](spotipy.md)). Home Assistant runs on `luminosity`.
- **Constraints / risk tolerance** — local control, must work without internet. 230 V side closed, strain-relieved and
  double-insulated.
- **Prior knowledge / research** — `home-lighting`: normal lamps use Zigbee on the Hue Bridge, WLED (Wi-Fi) only for
  light that reacts to sound; such a light gets its own controller with a microphone. Name in the scheme of
  `docs/SPEC.md`: `light.wohnzimmer_schrank`, hostname `wohnzimmer-schrank`.

## Scrutiny and verdict

Web findings from 2027-01-02, mostly from shops and forums; nothing is bought or tested.

- **Exists already?** Yes, all parts exist. WLED has sound-reactive effects
  ([docs](https://kno.wled.ge/advanced/audio-reactive/)) and a Home Assistant integration
  ([docs](https://home-assistant.io/integrations/wled/)).
- **Strip:** BTF COB WS2814 RGBW, 24 V, 784 LEDs/m, warm white
  ([shop](https://www.btf-lighting.com/products/fcob-ws2814-rgbw-addressable-led-strip-784leds)). One controllable
  section per 49.6 mm, so about 60 on 3 m. Power:
  sources differ, 15 W/m (76.8 W for 5 m, [manual](https://manuals.plus/asin/B0CFY4M89V)) to 21 W/m
  ([shop](https://www.btf-lighting.com/products/fcob-spi-rgbwic-784)), so 46–63 W for 3 m. No lumen figure found for the white.
- **Controller:** Gledopto GL-C-015WL-D, ESP32 with WLED, 5–24 V, one version with microphone
  ([shop](https://www.ledbe.com/gledopto-wled-led-esp32-controller)).
- **WS2814 in WLED:** reported as SK6812 type, colour order BRG, W and G swapped
  ([forum](https://wled.discourse.group/t/ws2814-settings/14344)).
- **Knowledge level** — low on LED strips, high on NixOS.
- **Verdict** — **pursue**: about the same price as white only, and the only light planned to react to sound.

## Goal and definition of done

- **Done when**
  - the strip gives an even warm-white light on the ceiling, without a visible strip or a hard bright stripe;
  - white and colour can be switched and dimmed in Home Assistant, also without internet;
  - a sound-reactive effect ran for one evening with music from `wohnzimmer`, and I know if it is good enough;
  - how the light is switched, also by guests, is decided here and works.

## Approach backlog

Scores 1–3: L = learning per effort, V = value toward the goal, T = time to first signal,
R = risk / reversibility (3 = safe), C = cost (3 = cheap), F = fit.

| Approach | L | V | T | R | C | F | Status |
|---|---|---|---|---|---|---|---|
| WS2814 RGBW COB strip with a ready-made WLED controller and microphone | 3 | 3 | 3 | 3 | 2 | 3 | selected (I1) |
| White-only COB strip with a Gledopto GL-C-009P on the Hue Bridge | 1 | 2 | 3 | 3 | 2 | 3 | open (way back if sound light is not wanted) |
| Own ESP32 with WLED and a microphone module | 2 | 3 | 2 | 2 | 3 | 2 | open |
| Athom LS11PDual: WLED, microphone, Ethernet | 2 | 3 | 3 | 3 | 2 | 2 | open (if Wi-Fi is the problem) |
| Hue Flux strip on the bridge | 1 | 2 | 3 | 3 | 2 | 1 | dropped (sound light needs Hue's music mode, ruled out in `home-lighting`) |

## Iterations

### I1 — Is a WLED strip on the wardrobe good as daily white light and as sound-reactive light? (started 2027-01-02)

- **Selected approach** — WS2814 RGBW strip with the Gledopto GL-C-015WL-D. Done when each point of the definition of
  done is checked.
- **Shopping list** (rough prices)

  | Part | Price |
  |---|---|
  | BTF COB WS2814 RGBW, 24 V, warm white, 5 m (cut to 3 m) | $40 |
  | Gledopto GL-C-015WL-D, version with microphone | $17 |
  | 24 V supply, 100 W, e.g. Mean Well LPV-100-24 (60 W is too small at 21 W/m) | €25–29 |
  | 3 m aluminium profile, 45°, milky cover | €20 (estimate) |
  | Mains lead with Euro plug, enclosure, 2 × 0.75 mm² (supply to controller), 3 × 0.75 mm² (controller to strip, under 50 cm) | €15 (estimate) |

- **Plan**
  1. Table test: power supply, controller, strip, WLED settings. Current limit 3.5 A. Measure the power and judge the white.
  2. Lay the strip on the wardrobe in the evening and find the position: behind the front edge, aimed into the room,
     not straight up; 5–10 cm away from a side wall.
  3. Home Assistant: WLED integration on `luminosity`.
  4. Music evening, then decide.
- **Results** — none yet.

## Decisions

- 2027-01-02 — own exploration, separate from `home-lighting`.
- 2027-01-02 — start with colour plus white and sound reaction; white only is the way back.
- 2027-01-02 — budget 2 evenings, up to €120.
- 2027-01-02 — how to switch the light is part of this exploration, not fixed up front.

## Open questions

- [ ] Is the white of the WS2814 strip bright and warm enough for every day?
- [ ] How much power does the strip need per metre? Sources say 15–21 W; measure it in the table test.
- [ ] Does the microphone hear the music well enough from the top of the wardrobe?
- [ ] Is the Wi-Fi good enough there, and which network does the controller use? ([`home-network`](home-network.md))
- [ ] How is the light switched, also by guests? Ideas: a free button of the Hue dimmer through a Home Assistant automation (works
  only while the Pi runs), a button on the controller, a switchable socket.

## Summary (when closed)
