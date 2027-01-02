# Lighting at home

| | |
|---|---|
| **Slug** | `home-lighting` |
| **Status** | active |
| **Started / last update** | 2027-01-01 / 2027-01-02 |
| **Budget** | one-room pilot first; the total is set after it |
| **Roadmap** | #97 |

## Brief

- **Purpose** — good light without thinking about it, and light that goes with music.
- **Goal** — one system for all rooms: scenes and dimming, lights that react to presence, and light that follows music.
- **Non-goals / scope** — no general home automation (heating, locks, cameras) for now.
- **Context** — Philips Hue lamps and a square Hue Bridge exist. Wanted: bulbs in lamps, LED strips, plugs. The wiring may be changed.
  Networks are planned in [`home-network`](home-network.md); music plays from one Spotify client per room.
- **Constraints / risk tolerance** — local control, must work without internet. Home Assistant from the start, set
  up with NixOS from this repo where possible. Guests must be able to use the light without an app.
- **Music** — ambient first (roughly in time), with a path to light that is tight to the beat.

## Scrutiny and verdict

Web findings from 2027-01-01, one search each, mostly not from vendors.

- **Exists already?** Yes, all parts exist. The work is choosing and connecting them.
- **The Hue lamps run on the existing square bridge.** Not in focus: Hue's fast music mode (Entertainment API) streams through the bridge
  ([Hyperion docs](https://deploy-preview-32--hyperiondocs.netlify.app/user/leddevices/network/philipshue): an
  entertainment area is required, one active at a time, up to 10 lamps). I found no way to use it without a bridge.
  Home Assistant controls the bridge locally, and the square bridge pushes changes at once
  ([integration](https://home-assistant.io/integrations/hue)).
- **Strips: WLED.** Local, with a built-in Home Assistant integration
  ([WLED](https://home-assistant.io/integrations/wled/)). It is Wi-Fi, so strips do need the IoT network.
- **Music:** Music Assistant is reported to have plugins that sync WLED and Hue
  ([article](https://www.matteralpha.com/explainer/music-assistant-wled-audio-sync-sendspin)); not verified.
  [LedFx](https://www.github.com/LedFx/LedFx) drives strips from live audio and is in nixpkgs.
- **Sensors and plugs:** Zigbee, either on the Hue Bridge or on an own radio stick with Zigbee2MQTT.
- **NixOS 26.05** has modules for Home Assistant, Zigbee2MQTT, Matter server and OpenThread border router, and the
  `adaptive_lighting` component.
- **Security:** Home Assistant's site asks for an update to 2026.12.2 or later (critical); nixpkgs 26.05 had 2026.5.4
  on 2027-01-01. Check this before anything is installed.
- **Knowledge level** — low on lighting, high on NixOS.
- **Verdict** — **pursue**, with a one-room pilot.

## Goal and definition of done

- **Done when**
  - the pilot room has scenes and presence, and works with the internet unplugged;
  - a guest can switch the light without an app;
  - ambient music light ran for one evening and I know if it is good enough;
  - the system for the other rooms is decided, with a parts list and a budget.

## Approach backlog

Scores 1–3: L = learning per effort, V = value toward the goal, T = time to first signal,
R = risk / reversibility (3 = safe), C = cost (3 = cheap), F = fit.

| Approach | L | V | T | R | C | F | Status |
|---|---|---|---|---|---|---|---|
| Home Assistant with the existing Hue lamps on a Hue Bridge in one room | 3 | 3 | 3 | 3 | 3 | 3 | running (I1) |
| Sound-to-light: own controller per light (for example an ESP32 with a microphone) | 2 | 2 | 2 | 3 | 2 | 3 | open (later) |
| Sound-to-light: one sound host in the living room, line-in from the DAC | 2 | 2 | 1 | 3 | 2 | 2 | open (later) |
| Music light with Music Assistant and a Hue Entertainment area | 2 | 3 | 1 | 2 | 3 | 1 | open (against two decisions: no Entertainment mode, no Music Assistant in #96) |
| Hue Flux strip (3 m or 5 m) on the bridge | 2 | 3 | 3 | 3 | 2 | 3 | open (step 2, after the pilot) |
| One WLED strip, then LedFx for beat-exact light | 3 | 2 | 2 | 3 | 2 | 2 | open (only if beat-exact light is still wanted; not for the living-room strip) |
| Motion sensor and button on the Hue Bridge | 2 | 3 | 3 | 3 | 2 | 3 | open |
| Zigbee2MQTT with an own radio stick for other brands | 2 | 2 | 2 | 2 | 2 | 3 | open (when the bridge is not enough) |
| Smart modules behind the wall switches | 2 | 2 | 1 | 1 | 2 | 2 | open (mains work: electrician) |
| Matter over Thread | 1 | 1 | 1 | 2 | 1 | 2 | open (later) |
| DMX fixtures for DJ sets at home | 2 | 1 | 1 | 3 | 1 | 2 | open (later) |

## Iterations

### I1 — Is Home Assistant on top of the Hue Bridge enough for one room? (started 2027-01-01)

- **Pilot** — the living-room Hue lamp (can show colours) on the square bridge; Home Assistant on a spare Pi 4.
- **Selected approaches**:
  1. Home Assistant plus the Hue Bridge — budget 2 evenings, €0. Done when, for the pilot lamp:
     - a scene can be switched from the phone through Home Assistant;
     - ~~the colour temperature follows the day, and a change by hand is not overwritten at once~~ (dropped 2027-01-02);
     - both still work with the internet blocked for the Pi and the bridge (block them in the Fritzbox; do not
       unplug the DSL line, others live here);
     - the lamp still works from the Hue app and the wall switch when the Pi is off.
  2. ~~Ambient music light~~ — taken out of I1 on 2027-01-02: the strip needs no sound reaction, and the sound path
     is decided later.
- **Results so far (desk work, 2027-01-01; nothing is installed)**
  - **Versions** (evaluated): nixos-unstable has Home Assistant 2026.12.4, above the 2026.12.2 of the
    [security notice](https://www.home-assistant.io/blog/2026/12/11/critical-security-update-in-home-assistant-2026-12-2/);
    nixos-26.05 has 2026.5.4.
  - **The combination evaluates:** NixOS 26.05 (aarch64 SD image) with the 26.05 module, the Home Assistant package
    from unstable, the `hue` component and `adaptive_lighting` 1.35.1. Not built or started yet.
  - **No long compile for Home Assistant:** it and `adaptive_lighting` are in cache.nixos.org for aarch64.
  - **Pi 4:** the generic aarch64 image supports it ([wiki](https://wiki.nixos.org/wiki/NixOS_on_ARM/Raspberry_Pi_4)),
    so the vendor kernel input of #96 is not needed here. serenity's OrbStack machine already builds Pi images (#96).
  - **Hue scenes** show up in Home Assistant by themselves, but cannot be edited there
    ([integration](https://home-assistant.io/integrations/hue)).
  - **Music: no ready-made path fits our decisions.** Music Assistant's
    [Hue Lights Sync](https://www.music-assistant.io/plugins/hue-entertainment/) is experimental, needs a Hue
    Entertainment area (the fast music mode we ruled out) and follows only Sendspin players. Our living-room player is
    Soloist without Music Assistant (#96). I found no Home Assistant integration that does it another way.
  - **The Flux strip is a Hue product**, so the WLED / LedFx path to beat-exact light does not apply to it. Inferred:
    beat-exact light on Hue needs the Entertainment mode.
  - **Names:** Home Assistant builds the entity ID from the room and the device name, so a short name is enough. Scheme
    and examples: `docs/SPEC.md`, *luminosity* → *Names of lights and devices*.
- **Consequences applied**
  - backlog: WLED strip re-scored, Flux strip and two music paths added;
  - decisions and open questions updated; spec section and roadmap row #97 drafted;
  - `home-network`: with Hue strips, no lamp needs the IoT Wi-Fi for now.
- **Installed (2027-01-02)** — `luminosity` runs from its SD card: Home Assistant 2026.12.3 (the version in `flake.lock`;
  2026.12.4 above was the newest in nixos-unstable) is active, the web UI answers and the account exists. 30 GB card with
  19 % used, about 680 MB of 1.8 GB memory used.
- **Paired (2027-01-02)** — the bridge brings three colour lamps (living room two, bedroom one; 2000–6535 K), the rooms and
  the Hue scenes. The pilot lamp is `light.wohnzimmer_stock`, as planned. There is also a Hue dimmer switch (4 buttons, each
  an event in Home Assistant): an option for guests without buying anything.
- **Daylight colour (tried 2027-01-02, then removed from the config: not needed)** — `adaptive_lighting` for the pilot lamp, 2200–5500 K, colour
  only; brightness stays as set. A change by hand, also from the Hue app, pauses only what was changed.
- **Checks (2027-01-02)**
  - [ ] A scene switched from the phone shows the right colour with the lamp on. From off it was right at first, but
    `adaptive_lighting` replaced it with the daylight colour a little later. Test again after the deploy without it.
  - [x] A change by hand (pink) stayed; after off and on, the lamp was back at the daylight colour.
  - [ ] A scene works with the internet blocked for the Pi and the bridge.
  - [ ] The Hue app and the wall switch work with the Pi off.
- **Hardware for the new stick lamp (web research 2027-01-02; prices from shops, nothing bought or tested)**
  - Need: stick 130 cm, 100 cm of light is enough, warm white only, evening use. So a 24 V COB strip, 2700 K, one channel.
  - Strip 1 m, 14 W/m, 1110 lm: about €9 ([shop](https://www.mslicht-onlineshop.de/de/cob.html)). Hue Flux starts at 3 m, about €60.

  | Controller | Radio | Price | Note |
  |---|---|---|---|
  | [Gledopto GL-C-009P](https://ledlumi-shop.de/Gledopto-1-Kanal-Einfarbig-LED-Controller-ZigBee-30-Pro-Steuergeraet-Controller-Dimmer-GL-C-009P) | Zigbee, Hue Bridge | €19–22 | recommended; Hue support is a seller claim |
  | [IKEA TRÅDFRI driver 30 W](https://www.ikea.com/de/de/p/tradfri-treiber-fuer-kabellose-steuerung-smart-grau-60342656/) | Zigbee | €25 | with power supply; being sold off |
  | [Athom WLED High Power](https://www.athom.tech/blank-1/wled-high-power-led-strip-controller) | Wi-Fi, WLED | $15 | ESP32-C3, analog outputs |
  | [Athom LS11PDual](https://www.athom.tech/blank-1/ethernet-wled-esp32-address-and-pwm-strip-controller) | Wi-Fi or Ethernet, WLED | $24 | analog and addressable, microphone |
  | [Gledopto GL-C-015WL-D](https://www.ledbe.com/gledopto-wled-led-esp32-controller) | Wi-Fi, WLED | $15–17 | addressable strips only; microphone version |
  | [QuinLED An-Penta-Mini](https://quinled.shop/product/an-penta-mini/) | Wi-Fi, WLED or ESPHome | €45 | analog dimmer, 5 channels |
- **Next** — the open checks; buy the parts for the stick lamp.

## Decisions

- 2027-01-01 — Home Assistant from the start — several brands and functions, set up from this repo.
- 2027-01-01 — pilot room first, budget after it.
- 2027-01-01 — the pilot is the existing Hue lamp in the living room; the strip there is step 2.
- 2027-01-01 — music light comes from Home Assistant or WLED, not from Hue's fast music mode.
- 2027-01-01 — the Hue lamps stay on the square bridge for the pilot — it is there, works locally and
  pushes changes at once. Zigbee2MQTT stays an option, because the music mode no longer needs the bridge.
- 2027-01-01 — Home Assistant on a spare Pi 4 with NixOS, not on placidity — an agent with broad rights runs there.
- 2027-01-01 — Home Assistant from nixos-unstable, the system from nixos-26.05 (like placidity, same base module).
- 2027-01-01 — the living-room strip is a Hue Flux, 3 m or 5 m depending on where it goes; bought after the pilot works.
- 2027-01-02 — a light gets a short German name and a room; Home Assistant makes the ID from both. The pilot lamp is
  `light.wohnzimmer_stock`. No control and no room code in the name (`docs/SPEC.md`, *luminosity*).
- 2027-01-02 — the Home Assistant Pi stands in the small room, so it never hears the music.
- 2027-01-02 — no sound reaction for the strip. A light that needs it gets its own controller (for example an ESP32 with
  a microphone), or one sound host takes the line-in from the DAC in the living room; decided later.
- 2027-01-02 — daylight colour is not needed: the lamps are used only in the evening. Out of the goal and the definition of done.
- 2027-01-02 — normal lamps use Zigbee on the Hue Bridge; WLED (Wi-Fi) only for light that reacts to sound.
- 2027-01-02 — a self-built warm-white stick lamp (100 cm) replaces the lamp `Stock` and takes over its name.
- 2027-01-02 — parts for it: Gledopto GL-C-009P Mini, BTF-Lighting COB strip 24 V, 1 m, 14 W/m, and a 24 V supply (strip and
  supply must have the same voltage; the controller passes it through).
- 2027-01-02 — the strip on the wardrobe, with colour and sound reaction, is its own exploration: `wardrobe-light`.

## Open questions

- [x] Which Hue lamps are there, and which can show colour? → pilot: the living-room lamp, it can. Other rooms: later.
- [x] Which room is the pilot? → living room, with the existing Hue lamp.
- [x] The living-room strip: which make? → Hue Flux.
- [x] Where does the strip go: 3 m or 5 m? → a 1 m strip in the stick lamp, so no Hue Flux for it.
- [x] What is the strip called? → `Stock`; it replaces the lamp that has the name now.
- [x] Does the strip need beat-exact light? → no sound reaction at all, so a Hue strip is fine.
- [x] Is there a light that should follow music at all? → yes, the strip on the wardrobe: own exploration `wardrobe-light`.
- [ ] How many lamps and strips per room?
- [ ] How do guests switch the light: normal switch, button, or both?
- [ ] Is control from outside needed? (Tailscale would cover it.)
- [x] Which Home Assistant version is safe? → 2026.12.2 or later: nixos-unstable has 2026.12.4, nixos-26.11 only 2026.11.3
  (2027-01-01). So take it from unstable.
- [x] Which network do bridge and Home Assistant sit in? → Home, for the pilot: step 1 of `home-network` has one
  network for phones and lamps. Look again when the IoT network comes.
- [ ] Sound-to-light: own controller per light, or one sound host with a line-in? (later)

## Summary (when closed)
