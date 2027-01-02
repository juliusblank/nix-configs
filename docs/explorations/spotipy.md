# Spotify Soloist on the DigiOne Pi (living room)

| | |
|---|---|
| **Slug** | `spotipy` |
| **Status** | done (go) |
| **Started / last update** | 2026-12-30 / 2026-12-30 |
| **Budget** | not set yet |
| **Roadmap** | #96 |

## Brief

- **Purpose** — Spotify in the living room without dropouts, for both of us, from iOS and Android.
- **Goal** — find out whether Spotify Soloist directly on the Pi (no Music Assistant, Snapcast
  or central server) sounds stable and covers our use cases A–E. The result is a go / no-go
  decision, not a finished setup.
- **Non-goals / scope** — synchronous multiroom; the Zero 2 W players for kitchen and bathroom
  (later); changes to the Nix configuration.
- **Context** — Raspberry Pi with Allo DigiOne Signature (S/PDIF) and Volumio. Earlier problems:
  dropouts with Spotify from the iPhone over AirPlay / Bluetooth, playback from the Volumio app
  does not start, Android does not pair over Bluetooth.
- **Constraints / risk tolerance** — phase 1 read only; every change on the Pi needs an OK first
  (command, purpose, way back); the user flashes cards; the old SD card stays unchanged; the
  Soloist API key is entered only by the user and never shown, logged or committed.
- **References** — [Soloist](https://github.com/spotify/soloist) ·
  [plugin source](https://github.com/volumio/volumio-plugins-sources-bookworm) (`soloist_connect`) ·
  [plugin history and Volumio 3 build](https://github.com/foonerd/volumio_soloist_connect) ·
  [Pulse shim](https://github.com/foonerd/alsa_soloist_connect)

## Scrutiny and verdict

- **Exists already?** — the plugin exists; nothing about it in our own docs.
- **Makes sense?** — yes: since 2026-12-24 it is the Spotify plugin Volumio recommends.
- **Knowledge level** — medium.
- **Greenfield or researched before?** — greenfield.
- **Verdict** — pursue.

## Goal and definition of done

- **Go when** —
  - 60 minutes without an audible dropout and without a service restart;
  - the device is visible again within 2 minutes after a reboot;
  - use cases A–E work without SSH and without a restart;
  - iOS and Android behave the same.
- **Use cases** — A: Jam on my Premium account, iPhone and Android join and add tracks.
  B: Jam on another person's Premium account on the same device. C: account change me → her →
  me without restart or new pairing. D: two accounts at the same time on two devices.
  E: move playing music to a second Connect device and back.
- **Done when** — a report with environment, test / result / evidence table, open points,
  go / no-go and the next step for the first Zero 2 W is in a PR.

## Approach backlog

Scores 1–3: L = learning per effort, V = value toward the goal, T = time to first signal,
R = risk / reversibility (3 = safe), C = cost (3 = cheap), F = fit.

| Approach | L | V | T | R | C | F | Status |
|---|---|---|---|---|---|---|---|
| NixOS on a second SD card: `services.soloist` from nixpkgs, system-wide PipeWire | 3 | 3 | 2 | 3 | 2 | 3 | done (go) |
| Volumio 4 on a second SD card, plugin from the store | 3 | 3 | 2 | 3 | 2 | 3 | not needed |
| Volumio 3 build of the plugin (0.9.11, best effort, unsupported, frozen) | 2 | 1 | 3 | 2 | 3 | 1 | dropped |

## Iterations

### I1 — What is installed, and what explains the old problems? (2026-12-30)

- **Results (verified)** —

  | Item | Value |
  |---|---|
  | Model | Raspberry Pi 4 Model B Rev 1.1, 4 GB RAM (3.2 GB available) |
  | OS | Volumio 3.912 (Debian 10), kernel 6.6.62 32-bit |
  | Audio | Allo DigiOne detected (`wm8804-spdif`) |
  | Network | Wi-Fi, 2.4 GHz, −58 dBm, 21.6 Mbit/s; 20 pings without loss, 3–29 ms |
  | LAN | link up at 100 Mbit/s, no IPv4 address |
  | Temperature | 67.7 °C with load 0.00 |
  | Undervoltage | alarm 0 now, no message since boot (`vcgencmd` does not work here) |
  | Storage | SD card 7.4 GB, 3.2 GB free on the data partition |
  | USB stick | 233 GB, I/O errors when read |
  | Plugins | `spop` 4.4.2 (go-librespot), SoundCloud, Now Playing, Touch Display |

  - The log covers only the time since boot (2026-12-29 20:55).
  - "audio key": 0 hits. No Spotify playback is known for that time, so this proves nothing.
  - AirPlay: `Very large sync error` at 21:44, 21:56–21:58 and 22:01, about 3–8 s off (one
    burst at 22:01 is a counter wrap-around value).
  - Volumio reported AirPlay as `play` more than 3 h later, while the DigiOne output was closed.
  - The Wi-Fi interface restarted at 2026-12-30 01:20.
- **Conclusions** —
  - AirPlay had real timing problems on this device. Cause (Wi-Fi, sender or shairport-sync): open.
  - Inferred: the stale AirPlay state may keep the Volumio app from starting playback. The
    sound card itself was not blocked.
  - The "audio key error" suspicion is neither proven nor disproven.
  - The supported plugin needs Volumio 4, so phase 2 waits for the second SD card.
- **Findings from the web (2026-12-30)** —
  - Volumio maintains the plugin since 2026-12-23; source version 0.9.15. Install it from the
    plugin store, no longer from the GitHub repo.
  - Only one Spotify plugin can be on. Turning Soloist on turns the others off.
  - Builds expire after 90 days; the plugin updates Soloist by itself (on by default).
  - Open Soloist issues that matter here:
    [#51](https://github.com/spotify/soloist/issues/51) (state out of sync, "connecting"),
    [#46](https://github.com/spotify/soloist/issues/46) (Next stalls on a Raspberry Pi),
    [#58](https://github.com/spotify/soloist/issues/58) (endless buffering),
    [#40](https://github.com/spotify/soloist/issues/40) (skips several tracks).
- **Consequences applied** — phase 2 installs from the store; phase 3 watches #46 and #40
  during the 20 track changes.
- **Goal check** — goal unchanged; next question: does NixOS play through the DigiOne?

### I2 — Does NixOS play Spotify through the DigiOne? (2026-12-30)

- **Answer** — yes, with an iPhone, over Ethernet. Android is not tested yet.
- **Setup** — NixOS 26.11, kernel 6.18.65, PipeWire 1.6.12, Soloist 2.1.1.20 (built 2026-12-29,
  expires after 89 days), Ethernet, no USB stick, 8 GB card.

  | Test | Result | Evidence |
  |---|---|---|
  | Image on the 8 GB card | OK | closure 2.6 GiB; 3.0 GB free after the first start |
  | DigiOne detected | OK | `aplay -l` shows `sndallodigione`; `wm8804: revision E` |
  | Test tone | OK | `speaker-test` without error, heard by the user |
  | Back after a reboot | SSH after 50 s | before Soloist had its key; "Wohnzimmer" itself not timed |
  | iPhone sees and plays "Wohnzimmer" | OK after fix 2 | clean sound, also at normal volume |
  | Sample rate | 44.1 kHz, no resampling | ALSA `hw_params`: S24_LE, 44100 |

- **Problems found and fixed** —
  1. The headphone jack stayed active with `audio=off`: driver `snd_bcm2835` blocked.
  2. Play did nothing: Soloist looks for PipeWire's `client.conf` only in `/etc/pipewire` and
     `/usr/share/pipewire`, skips PipeWire and tries PulseAudio. `PIPEWIRE_CONFIG_DIR` on the
     service fixes it. The nixpkgs module does not set it (26.11 and unstable, 2026-12-30).
  3. Very quiet: WirePlumber starts the output at 0.4 (about −24 dB). Set to 1.0.
- **Seen, not explained** — the Ethernet link went down several times on the first start and fell
  back to 100 Mbit/s; after the reboot it came up at 1 Gbit/s.
- **Consequences applied** — all three fixes are in `nixos/modules/soloist-player.nix`; all are on
  the Pi since 03:52 (system generation 4).
- **Goal check** — goal unchanged; next question: is it stable for 60 minutes (phase 3)?

### I3 — Is it stable? (phase 3, started 2026-12-30)

| Test | Result | Evidence |
|---|---|---|
| 60 min playback, iPhone, Ethernet | technically clean | 02:35:54–03:36:53, 607 samples: 0 PipeWire errors, 0 service restarts, 0 lost pings, output always running, 53–56 °C, load up to 0.53, 3.3 GB RAM free, no undervoltage |
| 60 min without an audible dropout | OK | none heard (user) |
| 10 track changes, 10 seeks | OK | 9 changes in the log, each from 0:00; seeks not logged one by one, count from the user; no errors |
| Pause/resume | OK | 14 short pauses and one of 31 s, sound back at once (user); no errors, no restart |
| Reboot: "Wohnzimmer" back within 2 min | OK after fix 4 | Soloist ready 23 s after kernel start, SSH after 42 s; login and volume kept; discovery answers (`getInfo`: status 101) |
| Network interruption | OK | cable out 04:07:10–04:12:06 (almost 5 min): playback never stopped, next track started offline from the cache, IPv4 lease 6 s after plugging in, 0 PipeWire errors, 0 restarts. The app lost the state while offline and showed it correctly again after the cable was back (user) |
| Cable pulled while Wi-Fi is up | app loses the player | 2026-12-30 04:36:32: music goes on and loads over Wi-Fi, but the control connections keep the old address and hang in TCP retransmits (still after 4 min). Not a normal case; without a second interface the 5 min outage above recovered |
| Wi-Fi only (5 GHz) compared to cable | technically clean, slower start of tracks | 04:47–05:09, 226 samples: 0 PipeWire errors, 0 restarts, never stopped; 1.7 % lost pings, 10 ms on average, up to 263 ms, −53 to −79 dBm (cable: 0 %, about 1 ms). New tracks start after 1–2 s (user). Boot without cable: ready after 24 s, discovery works. Power save off. Audible dropouts: open |

- **Problem found and fixed** —
  4. After the first reboot test Soloist logged "discovery is unavailable (error: 18)": IPv6 was up,
     so `network-online.target` was reached before the IPv4 lease. Other accounts would probably not
     find the player. Fix: `networking.dhcpcd.wait = "ipv4"` in the host config.
- **Seen** — `bcm2835-i2s: FIFO clear timed out: no PCM clock` when the output opens again after
  it was closed (02:35:30, and 03:44:05 after the 31 s pause). No audible effect.

### I4 — Does Soloist run on a Zero 2 W with the ULTRA++? (started 2026-12-30)

- **Answer so far** — yes, with an iPhone, over Ethernet and 2.4 GHz Wi-Fi (67 min).
- **Setup** — host `kueche`: Zero 2 W Rev 1.0, RaspiAudio ULTRA++, Waveshare ETH/USB HUB HAT (B),
  small passive speakers on the terminals, NixOS 26.11, Soloist 2.1.1.20, 8 GB card.

  | Test | Result | Evidence |
  |---|---|---|
  | First start | OK | Ethernet over the HAT, 3.0 GB free, 40 °C, no undervoltage |
  | ULTRA++ detected | OK | card `wm8960soundcard`, overlay `wm8960-soundcard` |
  | Test tone | OK | heard (user) |
  | Same API key as wohnzimmer | works | "Küche" shows up and plays; both players at once: not tested |
  | Spotify playback | OK, clean (user) | S32_LE, 44.1 kHz, 2 channels, 0 PipeWire errors |
  | RAM while playing | enough | 268 of 430 MB available, zram swap unused; Soloist 93 MB, PipeWire 12 MB, WirePlumber 5 MB |
  | Reboot on 2.4 GHz Wi-Fi only | OK | SSH after 51 s, Soloist logged in after 31 s, discovery works, power save off |
  | Playback over 2.4 GHz Wi-Fi | works, starts tracks a bit slower than the Pi 4 (user) | 67 min without a break (05:40–06:47): 0 PipeWire errors, 0 restarts, 0.05 % ping loss, 4 ms average (max 228 ms), at least 253 MB RAM available, zram unused, max 50 °C, no undervoltage; no dropout reported (user); #51 not seen |

- **Problem found and fixed** — WirePlumber's card profile (ACP) treats headphones and speakers as
  either/or and muted the headphones. The WM8960 now runs without ACP
  (`api.alsa.use-acp = false`); `wm8960-mixer` sets the levels: headphones −17 dB, speakers off (user: the small speakers
  sound bad, the headphones are fine).
- **Second problem** — with the speakers at volume 0 the amplifier stayed on and hissed. Own overlay
  `wm8960-soundcard-pins` adds a "Speaker Switch"; off at boot. Silent (user).
- **Third problem (both players)** — wohnzimmer moved to a new place with a cable that led to a powerline
  adapter without a peer: link up, no DHCP. dhcpcd gave itself a 169.254 address, which counted as
  "online"; Soloist started before the Wi-Fi was up, logged "login failed: make sure the API key is
  valid" and did not log a retry in the next 28 min. Fix: `noipv4ll`, and `soloist-network.service` holds Soloist
  back until there is an IPv4 default route and `api.spotify.com` resolves. Verified by a reboot of
  wohnzimmer with the dead cable plugged in; kueche rebooted fine with it too. Not tested: a real
  power cut with a slow router.
- **Next** — reception at the real place in the kitchen, both players at once, active speakers on
  HEADSET.

### I5 — Do the use cases work with two accounts and two players? (2026-12-30)

| Use case | Result | Evidence |
|---|---|---|
| A Jam, iPhone and Android | OK (user) | hosted on account B; not run separately on account A |
| B Jam on another person's account | OK (user) | hosted on her account |
| C Account change on one player | OK | wohnzimmer, log: account A → B (06:50:52) → A (06:59:18); no restart, no pairing |
| D Two accounts at once | OK, short | log: B on wohnzimmer and A on kueche in parallel for 2 min 18 s (06:53:56–06:56:14); both use the same API key |
| E Moving between rooms | OK (user) | between wohnzimmer and kueche |

- **iOS and Android** — her Android phone worked without problems, like the iPhone (user).
- **Seen** — the volume jumped to 100 % when account B took over wohnzimmer and when kueche became
  active (log). `initialVolume = 30` does not prevent it. Maybe related to soloist#23; cause not checked.

### I6 — Cable or Wi-Fi for wohnzimmer at its new place? (2026-12-30)

The cable goes over powerline adapters (linked again by the user).

| Measured | Cable (powerline) | Wi-Fi (5 GHz, −68 to −74 dBm) |
|---|---|---|
| Ping loss, alternating | 0 of 180 | 1 of 180 |
| Ping loss, first run at 10 per second | 0 of 150 | 50 of 150, not seen again, cause unknown |
| Round trip | 4.1 ms average, max 26 ms | 4.6 ms average, max 7 ms |
| Download, 25 MB, twice | 27 Mbit/s | 81 Mbit/s |

- **Conclusion** — both are enough for Spotify; stay on the cable (no loss in any run). After a reboot
  Soloist connects over the cable; tracks start faster than over Wi-Fi and the sound is clean (user).
- **Not tested** — a long run over powerline, and with large appliances running.

## Decisions

- 2026-12-30 — start with a NixOS client, not Volumio 4 — user decision. nixpkgs has the package
  and the module `services.soloist` (from 26.11; not in 26.05).
- 2026-12-30 — go: all criteria met (see Summary).

## Open questions

- [x] Does the DigiOne Signature work under NixOS? Yes (I2).
- [x] May this exploration add a Nix host? Yes, `wohnzimmer` only (user, 2026-12-30).
- [x] Which Soloist version? 2.1.1 (package from unstable, archive from Spotify): 1.3.10 in
      nixos-26.11 expires by 2027-01-28.
- [x] Does an OrbStack NixOS machine build the SD image, and does it fit an 8 GB card? Yes (I2).
- [ ] Now-playing screen on the external display (idea, only after go / no-go).
- [ ] Is the network cable or port bad? The link was unstable on the first start (I2).
- [ ] Does `spop` fail with "audio key error" for one of our accounts? Test on the old card.
- [ ] Is the USB stick broken, or its file system?
- [x] Can a Zero 2 W with the ULTRA++ run Soloist? Yes (I4). Three more Zero 2 W are there; the old Zero
      (first generation) cannot: Spotify has no 32-bit ARM build.

## Summary

**Outcome: go (2026-12-30).** Spotify Soloist runs directly on the Pis under NixOS, without Volumio or a
central server. All go criteria are met.

**Environment.** NixOS 26.11, kernel 6.18.65, Soloist 2.1.1.20 (built 2026-12-29), system-wide PipeWire.
wohnzimmer: Raspberry Pi 4 B, Allo DigiOne Signature. kueche: Raspberry Pi Zero 2 W, RaspiAudio ULTRA++.

| Go criterion | wohnzimmer | kueche | Evidence |
|---|---|---|---|
| 60 min without a dropout or service restart | OK (Ethernet) | OK (2.4 GHz Wi-Fi, 67 min) | I3, I4 |
| Visible within 2 min after a reboot | OK | OK | I3, I4: logged in about 25–30 s after kernel start |
| Use cases A–E without SSH and restart | OK | OK (D and E) | I5 |
| iOS and Android behave the same | OK (user) | not noted separately | I5 |

**Limits of the evidence.** The Jam ran on her account, not separately on mine. Two accounts in parallel
are proven for about 2 minutes. wohnzimmer has moved since its 60-minute run and now has its cable over
powerline adapters (I6): short checks only. All of this was one night: there is no result over days yet.

**Learnings.** Soloist on NixOS needs `PIPEWIRE_CONFIG_DIR`, and it logs in only at its start, so it has to
wait for the internet. 512 MB are enough. A cable starts new tracks faster than Wi-Fi.

**Before everyday use (follow-ups).**

1. Automatic Soloist update: the current build stops around 2027-03-29 (reminder on 2027-03-01: #390).
2. Narrow the firewall: the LAN interfaces are fully trusted. Until then no port forwarding to the players.
3. Volume jumps to 100 % when an account or a room takes over (I5).
4. A `just` recipe for build and deploy.
5. Done (I6): wohnzimmer is on the cable at its new place. Watch powerline in everyday use.

**Next step for the first Zero 2 W.** It runs already: active speakers on HEADSET, then a check at its final
place. Buy sound cards for more rooms after a week without trouble.

**Artifacts.** Hosts `wohnzimmer` and `kueche`, modules `soloist-host.nix` and `soloist-player.nix`, PR #389.
