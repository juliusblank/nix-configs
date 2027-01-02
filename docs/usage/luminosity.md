# luminosity — Home Assistant on a Raspberry Pi 4 (NixOS)

Runbook for `luminosity`, the Pi in the small room that runs Home Assistant for the lights. Spec: `docs/SPEC.md`,
*luminosity: Home Assistant on a Raspberry Pi (roadmap #97)*. Pilot:
[`home-lighting`](../explorations/home-lighting.md).

The Pi never builds. serenity builds in its OrbStack machine `nixbuild`.

## Build the image

On serenity, in the repo root:

```bash
orb -m nixbuild bash -lc "cd '$PWD' && nix --extra-experimental-features 'nix-command flakes' build \
  --out-link ~/luminosity-image .#nixosConfigurations.luminosity.config.system.build.sdImage"
```

## Write the card

**This erases the card.** `diskutil list` shows its number N; check the size twice.

```bash
orb -m nixbuild bash -lc 'zstd -dc ~/luminosity-image/sd-image/*.img.zst' > /tmp/luminosity.img
diskutil unmountDisk /dev/diskN
sudo dd if=/tmp/luminosity.img of=/dev/rdiskN bs=4194304
diskutil eject /dev/diskN
```

macOS may say that it cannot read the card: choose **Eject** or **Ignore**, never **Initialise**.

## First start

1. In the Hue app: name the pilot lamp `Stock` and put it in the room `Wohnzimmer`. Home Assistant makes the entity ID
   once, from both.
2. Card into the Pi, Ethernet cable, power. The first start takes a few minutes: the root partition grows to the card.
3. In the Fritzbox: give `luminosity` a fixed IPv4 address.
4. `ssh jbl@luminosity` (or `luminosity.fritz.box`), then `systemctl status home-assistant`.
5. Open `http://luminosity:8123`: make the account, set the location (needed for sunrise and sunset) and the time zone
   `Europe/Berlin`. Do this right after the first start: until then, anyone in the network can make the first account.
6. **Settings → Devices & services → Philips Hue:** add the bridge and press its round button when asked.
7. Check the entity ID of the lamp: `light.wohnzimmer_stock`.
8. Second deploy: daylight colour for that lamp (`adaptive_lighting` in `nixos/modules/home-assistant.nix`).

## Deploy a change

The build machine uses serenity's SSH agent (1Password). Tried on 2027-01-02. In a new build machine, log in to the Pi
once first to accept its host key.

```bash
orb -m nixbuild bash -lc "cd '$PWD' && nixos-rebuild switch --flake .#luminosity \
  --target-host jbl@luminosity --sudo"
```

A change of the Home Assistant configuration only reloads the service. A new integration needs a restart:
`ssh jbl@luminosity sudo systemctl restart home-assistant`.

## Update

`nix flake update nixpkgs-unstable` brings a new Home Assistant. It also moves Soloist for wohnzimmer and kueche, so
build those before their next deploy. A Home Assistant security release must not wait for the next routine update.

## Way back

- **Bad update:** `sudo nixos-rebuild switch --rollback` on the Pi.
- **Pi off or broken:** the Hue app and the wall switch work without it.
- **From zero:** write the card again and repeat *First start*. The pairing and the account are not backed up.
