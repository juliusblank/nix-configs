# Lighting at home

| | |
|---|---|
| **Slug** | `home-lighting` |
| **Status** | active |
| **Started / last update** | 2027-01-01 / 2027-01-01 |
| **Budget** | one-room pilot first; the total is set after it |
| **Roadmap** | — (row when a step changes this repo) |

## Brief

- **Purpose** — good light without thinking about it, and light that goes with music.
- **Goal** — one system for all rooms: scenes and dimming, colour temperature that follows the day, lights that
  react to presence, and light that follows music.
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
  - the pilot room has scenes, daylight-dependent colour and presence, and works with the internet unplugged;
  - a guest can switch the light without an app;
  - ambient music light ran for one evening and I know if it is good enough;
  - the system for the other rooms is decided, with a parts list and a budget.

## Approach backlog

Scores 1–3: L = learning per effort, V = value toward the goal, T = time to first signal,
R = risk / reversibility (3 = safe), C = cost (3 = cheap), F = fit.

| Approach | L | V | T | R | C | F | Status |
|---|---|---|---|---|---|---|---|
| Home Assistant with the existing Hue lamps on a Hue Bridge in one room | 3 | 3 | 3 | 3 | 3 | 3 | open (I1) |
| Ambient music light through Home Assistant (or its Music Assistant) | 3 | 2 | 3 | 3 | 3 | 2 | open (I1) |
| One WLED strip, then LedFx for beat-exact light | 3 | 2 | 2 | 3 | 2 | 3 | open |
| Motion sensor and button on the Hue Bridge | 2 | 3 | 3 | 3 | 2 | 3 | open |
| Zigbee2MQTT with an own radio stick for other brands | 2 | 2 | 2 | 2 | 2 | 3 | open (when the bridge is not enough) |
| Smart modules behind the wall switches | 2 | 2 | 1 | 1 | 2 | 2 | open (mains work: electrician) |
| Matter over Thread | 1 | 1 | 1 | 2 | 1 | 2 | open (later) |
| DMX fixtures for DJ sets at home | 2 | 1 | 1 | 3 | 1 | 2 | open (later) |

## Iterations

### I1 — Is Home Assistant on top of the Hue Bridge enough for one room? (not started)

- **Selected approaches**:
  1. Home Assistant plus the Hue Bridge — done when scenes and daylight colour work without internet — budget
     2 evenings, €0.
  2. Ambient music light with the Hue lamps through Home Assistant — done after one evening of listening — budget 1 evening, €0.

## Decisions

- 2027-01-01 — Home Assistant from the start — several brands and functions, set up from this repo.
- 2027-01-01 — pilot room first, budget after it.
- 2027-01-01 — the pilot is the existing Hue lamp in the living room; the strip there is step 2.
- 2027-01-01 — music light comes from Home Assistant or WLED, not from Hue's fast music mode.
- 2027-01-01 — the Hue lamps stay on the square bridge for the pilot (proposed) — it is there, works locally and
  pushes changes at once. Zigbee2MQTT stays an option, because the music mode no longer needs the bridge.
- 2027-01-01 — Home Assistant on a Pi 4, not on placidity (proposed) — an agent with broad rights runs there.

## Open questions

- [ ] Which Hue lamps are there, and which can show colour?
- [x] Which room is the pilot? → living room, with the existing Hue lamp.
- [ ] The living-room strip: which make, and is it Hue, WLED or something else?
- [ ] How many lamps and strips per room?
- [ ] How do guests switch the light: normal switch, button, or both?
- [ ] Is control from outside needed? (Tailscale would cover it.)
- [x] Which Home Assistant version is safe? → 2026.12.2 or later: nixos-unstable has 2026.12.4, nixos-26.11 only 2026.11.3
  (2027-01-01). So take it from unstable.
- [ ] Which network do bridge, Home Assistant and WLED sit in, so that the phone reaches them? (`home-network`)
- [ ] How does the music reach LedFx or Music Assistant from the Spotify players (roadmap #96)?

## Summary (when closed)
