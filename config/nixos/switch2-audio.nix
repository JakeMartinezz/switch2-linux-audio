# NixOS module: Linux PC as a Bluetooth audio receiver for the Nintendo Switch 2.
#
# Import it from configuration.nix and set `switch2Audio.user`:
#
#   imports = [ /path/to/switch2-linux-audio/config/nixos/switch2-audio.nix ];
#   switch2Audio.user = "alice";
#
# Reads the scripts from this repository (../../scripts).
{ config, lib, pkgs, ... }:

let
  cfg = config.switch2Audio;
  script = name: pkgs.writeShellScriptBin name (builtins.readFile (../../scripts + "/${name}"));
in
{
  options.switch2Audio = {
    enable = lib.mkEnableOption "Nintendo Switch 2 Bluetooth audio receiver" // { default = true; };
    user = lib.mkOption {
      type = lib.types.str;
      description = "User allowed to run switch-wake without a password.";
    };
  };

  config = lib.mkIf cfg.enable {
    hardware.bluetooth = {
      enable = true;
      powerOnBoot = true;
      # The Switch 2 only lists audio devices: Audio/Video major class, headset minor class.
      settings.General.Class = "0x000404";
      # Otherwise every PC-initiated connection re-runs the SDP browse, which only finds
      # the console's PnP record and drops the injected AVRCP record from memory
      # (absolute volume gets rejected again). See docs/03-avrcp-volume.md.
      settings.General.RefreshDiscovery = false;
    };

    services.pulseaudio.enable = false;
    services.pipewire = {
      enable = true;
      pulse.enable = true;
      # The console drops the link right after AVDTP Discover when the PC exposes many
      # stream endpoints. Only offer an SBC sink.
      # Side effect: the PC can no longer send audio to Bluetooth headphones/speakers.
      wireplumber.extraConfig."90-switch2" = {
        "monitor.bluez.properties" = {
          "bluez5.roles" = [ "a2dp_sink" ];
          "bluez5.codecs" = [ "sbc" ];
        };
        # Low latency only while the console is streaming: quantum 128 (2.7 ms per cycle).
        "monitor.bluez.rules" = [{
          matches = [{ "node.name" = "~bluez_input.*"; }];
          actions.update-props."node.force-quantum" = 128;
        }];
      };
    };

    environment.systemPackages = with pkgs; [
      bluez bluez-tools
      (script "switch-audio")
      (script "switch-bond")
      (script "switch-wake")
      (script "switch-vol")
    ];

    # switch-audio wakes the console through switch-wake (raw HCI, needs root).
    security.sudo.extraRules = [{
      users = [ cfg.user ];
      commands = [{ command = "/run/current-system/sw/bin/switch-wake"; options = [ "NOPASSWD" ]; }];
    }];
  };
}
