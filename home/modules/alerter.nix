{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.custom.alerter;

  /**
    `alerter` — macOS notifications from the command line that stay until
    clicked, and print the click (roadmap #79; MIT, not in nixpkgs).

    The upstream release zip holds one bare, signed and notarized arm64
    binary. Its Info.plist is embedded in the binary, and it posts as
    Terminal (`--sender` default `com.apple.Terminal`), so no app bundle is
    needed: macOS keys the notification permission and the alert style to
    Terminal, not to the store path, and an update keeps them. Fixup is off
    so the signed binary stays byte-identical. No build from source (it
    needs Swift and the Apple SDK).

    Update: bump `version` and `hash`. The upstream watch issue reminds of
    new releases (docs/usage/upstream-watch.md).
  */
  alerter = pkgs.stdenvNoCC.mkDerivation (finalAttrs: {
    pname = "alerter";
    version = "26.5";

    src = pkgs.fetchzip {
      name = "alerter-${finalAttrs.version}";
      url = "https://github.com/vjeantet/alerter/releases/download/v${finalAttrs.version}/alerter-${finalAttrs.version}.zip";
      hash = "sha256-JSqn8a1t3cWY/ZDynbqq7T+3Hm8XNOMGM9uhBv7RG2E=";
      stripRoot = false;
    };

    dontConfigure = true;
    dontBuild = true;
    dontFixup = true;

    installPhase = ''
      runHook preInstall
      install -Dm755 alerter "$out/bin/alerter"
      runHook postInstall
    '';

    meta = {
      description = "Send macOS user notifications from the command line and get the user's action";
      homepage = "https://github.com/vjeantet/alerter";
      license = lib.licenses.mit;
      sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
      # The release binary is arm64 only (no Intel build upstream).
      platforms = [ "aarch64-darwin" ];
      mainProgram = "alerter";
    };
  });
in
{
  options.custom.alerter = {
    enable = lib.mkEnableOption "alerter (persistent macOS notifications for zse-notify)";
    package = lib.mkOption {
      type = lib.types.package;
      default = alerter;
      description = "The alerter package (upstream release binary).";
    };
  };

  config = lib.mkIf cfg.enable {
    home.packages = [ cfg.package ];
  };
}
