# Home network: separate networks, cabling and hardware

| | |
|---|---|
| **Slug** | `home-network` |
| **Status** | active |
| **Started / last update** | 2026-12-30 / 2026-12-30 |
| **Budget** | Steps over the next months up to a year. Money: open (see Open questions). |
| **Roadmap** | — (ask before adding a row) |

## Brief

- **Purpose** — Today the network is one flat LAN behind the Fritzbox. I want separate
  networks for different kinds of devices, a wired work machine apart from the rest,
  cables to the rooms where I work and listen, and a DNS filter that keeps working when
  one server is down.
- **Goal** — A planned target layout (physical and logical) and the hardware for it,
  built in steps, each step usable on its own.
- **Non-goals / scope** — Buying hardware before the plan says what is needed. Work
  network policy beyond "separate and wired". Internet uplink or provider change.
- **Context** — Fritzbox as router, a few simple (unmanaged) Netgear switches.
  placidity (NixOS, always on) and a few Pi 3 / Pi 4 and a Pi 2 are available. Tailscale
  on serenity and placidity (roadmap #92).
- **Constraints / risk tolerance** — Others live here: the internet must keep working
  during every step, with a way back. Work machine: wired only, separate.
- **Prior knowledge / research** — DNS filter planned on placidity (*placidity*, roadmap
  #91 → "Later"); tailnet rules (*Tailscale*, #92) list the ports of new services.
- **References** — see Scrutiny.

### Planned hardware (not bought yet)

| When | What | Status |
|---|---|---|
| January | 1–2 × Cisco SG300-10 (managed switch, VLANs) | likely |
| March / April | 2 × UniFi Wi-Fi access points | hoped for |
| later | a UniFi switch | maybe |

If these do not come, the plan says what to buy instead.

### Cabling wanted

- Small room → office (Ethernet).
- Small room → living room (Ethernet).
- A separate wire for the work machine.

## Scrutiny and verdict

- **Exists already?** No exploration or roadmap row for the network. A DNS filter is
  planned on placidity (#91, "Later": Blocky or AdGuard Home); the idea of a Pi 2 DNS
  filter is folded into this exploration.
- **Makes sense?** Yes. The DNS filter design depends on the layout (which networks are
  filtered, where the servers sit), so the layout comes first; the filter is a step in it.
- **Knowledge level** — medium (to be confirmed).
- **Greenfield or researched before?** Greenfield in this repo.
- **Findings so far** (web, 2026-12-30; to verify against my own models):
  - **Fritzbox is not VLAN-aware** (inferred from forums): it offers one guest network
    (guest Wi-Fi, and LAN 4 as an untagged guest port), not tagged VLANs. Known pattern:
    a managed switch puts LAN 4 untagged into a guest VLAN, which goes tagged to the APs,
    where a guest SSID maps to it
    ([Netgear community](https://community.netgear.com/discussions/de-business-wlan-management/wac540-gast-ssid-%C3%BCber-gastzugang-fritzboxlan4/2209999),
    [administrator.de](https://administrator.de/forum/fritzbox-switch-ap-probleme-mit-vlan-3882346948.html),
    [AVM help, guest access](https://service.avm.de/help/en/FRITZ-Box-7590/015/hilfe_netzwerk_ip)).
    So the Fritzbox alone gives **two** networks (home, guest). Four networks (home,
    guest, work, IoT) need a router or firewall that routes between VLANs.
  - **Cisco SG300-10:** managed, VLAN-capable; end of sale and end of support, last
    hardware support around 2023 per third-party trackers
    ([Cisco EoL notice](https://cisco.com/c/en/us/products/collateral/switches/small-business-300-series-managed-switches/eos-eol-notice-c51-739441.html),
    [tracker](https://www.router-switch.com/eol-eosl-checker/cisco/sg300-10_218.html)).
    Fine for VLANs at home; no more firmware fixes.
  - **Pi 2 for DNS:** NixOS has no binary cache for 32-bit ARM; Pi 3 / Pi 4 (64-bit) are
    supported ([NixOS on ARM](https://wiki.nixos.org/wiki/NixOS_on_ARM)). The Pi 2 drops
    out as a DNS server.
- **Verdict** — **pursue**: the network layout first (physical and logical, and the
  hardware for it); the DNS filter as a later step on placidity + a Pi 3/4.

## Goal and definition of done

- **Goal** — A target layout and a step plan: which networks (home, guest, work, IoT, …),
  which device is in which, who may reach what, the cables, and the hardware (router /
  firewall, switches, APs) with what I have, get, or must buy. Then the steps are built.
- **Non-goals** — Enterprise extras (RADIUS, 802.1X, IDS) unless a step needs them.
- **Done when** —
  1. A layout document: networks with purpose and rules, a diagram, device list.
  2. The cables to office and living room are in, and the work machine has its wire.
  3. The networks run as planned, with Wi-Fi SSIDs per network.
  4. Two DNS filter servers serve the networks that should be filtered; one can be off
     without an outage.
  5. Each step had a way back, and the internet stayed up for the others.

## Approach backlog

Scores 1–3: L = learning per effort, V = value toward the goal, T = time to first signal,
R = risk / reversibility (3 = safe), C = cost (3 = cheap), F = fit.

| Approach | L | V | T | R | C | F | Status |
|---|---|---|---|---|---|---|---|
| Inventory: Fritzbox model and FritzOS, switches, rooms, devices, current cabling | 3 | 3 | 3 | 3 | 3 | 3 | open |
| Network list: which networks, purpose, rules (who reaches what) | 3 | 3 | 3 | 3 | 3 | 3 | open |
| Router options for VLAN routing: Fritzbox stays modem + OPNsense box / UniFi gateway / SG300 layer 3 mode (no stateful firewall) / Linux router on NixOS | 3 | 3 | 2 | 2 | 2 | 2 | open |
| Two networks with the Fritzbox only (home + guest via LAN 4) as a first step | 2 | 2 | 3 | 3 | 3 | 3 | open |
| UniFi controller: where it runs (placidity, a Pi, a UniFi console) | 2 | 2 | 2 | 3 | 3 | 3 | open |
| Cabling: routes, cable type (Cat 6 / 6a), sockets or patch, who installs | 2 | 3 | 2 | 2 | 2 | 3 | open |
| DNS filter: Blocky vs AdGuard Home vs Pi-hole, on placidity + Pi 3/4, synced from this repo | 2 | 2 | 2 | 3 | 3 | 3 | open |

## Iterations

### I1 — What networks do I need, and what do the devices allow? (2026-12-30, open)

- **Selected approaches:** inventory + network list (interview), router options
  (desk research). Done when: a network table with purpose and rules, and for each
  network whether the Fritzbox alone can do it. Budget: 2 sessions.
- **Results so far**
  - Fritzbox **7582**, also the DSL modem. LAN 4 as guest port: to verify for this model.
  - Wanted networks (my words):
    a) separate work line, on the Fritzbox guest port (LAN 4); wanted, not required;
    b) internal / home network: the wired network (living room, office, small room);
    c) Wi-Fi for friends / guests and also me: Spotify clients, internet, more?;
    d) maybe a second, private Wi-Fi (unsure);
    e) Wi-Fi for IoT (lamps), controllable from my phone.
  - Money: about €200 if the planned devices come, up to about €500 if not.
- **Analysis (inferred, to check in I2)**
  - **The Fritzbox has one guest network.** Guest Wi-Fi and LAN 4 are the same network,
    so a) and c) would share it: the work machine next to guests' phones. Acceptable
    only with client isolation (to verify for LAN 4 vs Wi-Fi), or a) gets its own
    network from a router.
  - **Guests and Spotify:** Spotify Connect finds speakers in the same network (mDNS).
    A speaker on the home network is invisible from guest Wi-Fi unless a router
    reflects mDNS between them, or the speaker sits in the guest network.
  - **IoT from the phone:** the phone sits in one network, the lamps in another. Works
    when (1) a router allows home → IoT and blocks IoT → home, plus mDNS / SSDP
    reflection for discovery; or (2) a hub on the home side talks to the lamps
    (Hue bridge, Home Assistant); or (3) the lamps are cloud-controlled (works from
    anywhere, but the lamps need internet). The Fritzbox can do none of (1).
  - **Fritzbox alone = two networks:** home (wired + private Wi-Fi + IoT together) and
    guest (LAN 4 work + guest Wi-Fi). That is a fine **first step**.
  - **Four networks need a router between VLANs.** Candidates in budget: a Pi 4 I
    already have as "router on a stick" (one NIC, VLANs over the SG300; NixOS, managed
    from this repo), or a small OPNsense box (≈ €150–250, inferred), or a UniFi gateway.
    The Fritzbox stays as DSL modem and internet router in front.
- **Draft network table** (to confirm)

  | Network | Medium | Who | May reach |
  |---|---|---|---|
  | Home | wired + private Wi-Fi | my devices, placidity, Pis, speakers | internet, IoT |
  | Guest | Wi-Fi | friends, visitors | internet; speakers via mDNS (optional) |
  | Work | wired (LAN 4 or own VLAN) | work machine | internet only |
  | IoT | Wi-Fi (2.4 GHz) | lamps, plugs | nothing, or vendor cloud only |

- **More answers (2026-12-30)**
  - IoT devices: not decided yet.
  - Spotify: one client per room (laptop app, or a Pi with NixOS) that drives the room's
    speakers (active or passive). **Guests must be able to use them.**
  - Cables: I lay them myself, through two walls; route and method still open.
  - Step 1: the work machine goes on the guest network (LAN 4), so it moves least later.
    No guest / home Wi-Fi split in step 1 (unless a Pi router comes early).
- **Conclusions**
  - **Step 1 = two networks:** *Home* (wired, one Wi-Fi for everyone incl. guests,
    the Spotify clients, IoT) and *Work* (Fritzbox guest network on LAN 4, guest Wi-Fi
    off, so the work machine is alone in it). Guests reach the Spotify clients because
    they are in Home.
  - **VLANs from day one on the SG300s:** Home = VLAN 1 (untagged, Fritzbox LAN 1),
    Work = VLAN 20 (Fritzbox LAN 4 into an access port of VLAN 20). One cable per room
    then carries both networks (tagged trunk), so the work machine needs **no separate
    wire** through the walls; the desk switch gives it a VLAN 20 port. Step 2 adds
    VLANs (guest, IoT) on the same cables, without new wiring.
  - **Switch places:** SG300 #1 in the small room (core: Fritzbox, trunks to office and
    living room), SG300 #2 at the desk (work port, home ports, later an AP). Only one
    SG300 → it goes to the small room, and the work machine gets the separate wire after
    all. Simple Netgear switches only on ports with Home alone (untagged): unmanaged
    switches pass or drop tagged frames unpredictably.
  - **APs** need a trunk port (one SSID per VLAN later) and power: plain SG300-10 has no
    PoE (the -10P / -10MP do) → PoE injector per AP, to check what comes with the APs.
- **Placement (2026-12-30):** Fritzbox and DSL socket are in the small room → it is the
  core. AP spots are free: proposal one AP at each end of the two new cables (office,
  living room), wall or ceiling, fed by the desk switch / a living-room port; check
  coverage of the small room and the rest with a Wi-Fi survey app before fixing them.
- **Consequences applied** — Decisions and Open questions updated; Spotify-for-guests is a
  requirement for every later guest network (mDNS across networks, or clients in Guest).

## Decisions

- 2026-12-30 — One exploration for layout and DNS filter, not two — the DNS questions
  are steps in the network plan.
- 2026-12-30 — Layout first (physical and logical, hardware); DNS filter later.
- 2026-12-30 — DNS filter on placidity + a Pi 3/4 (redundancy), not the Pi 2 — no
  NixOS binary cache for 32-bit ARM.
- 2026-12-30 — Step 1: two networks (Home, Work on the Fritzbox guest port); one Wi-Fi
  for everyone — least change now, the work machine stays put in step 2.
- 2026-12-30 — VLAN-capable switches at both ends of each room cable (trunks), so new
  networks need no new wires.
- 2026-12-30 — Guests must reach the per-room Spotify clients in every layout.
- 2026-12-30 — Small room = core (Fritzbox, SG300 #1); APs at the office and
  living-room ends of the new cables (proposal, to confirm with a coverage check).

## Open questions

- AP coverage: does one AP each in office and living room cover the small room and the
  rest? (survey app, phone)
- Fritzbox 7582: does LAN 4 work as guest port, and does guest isolation cover LAN 4 vs guest Wi-Fi?
- Which SG300 variant comes (PoE or not), and do the UniFi APs ship with injectors?
- IoT devices: which (Hue with bridge, Wi-Fi lamps, plugs)? Controlled by cloud app, hub or Home Assistant?
  → lighting is planned in [`home-lighting`](home-lighting.md): Hue lamps and a Hue strip on the Hue Bridge (wired),
  Home Assistant on a Pi 4 (wired). No Wi-Fi lamps for now (2027-01-01). That Pi 4 is taken; check how many are left
  for the DNS filter and a Pi router.
- Cable route through the two walls: method, cable type (Cat 6 / 6a), sockets or patch.
  (Money: about €200 with the planned devices, up to €500 without.)
- What runs the routing between VLANs and the firewall rules, if not the Fritzbox?
- Should the DNS filter also work on the road (through Tailscale)?
