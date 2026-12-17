{
  lib,
  pkgs,
  config,
  modulesPath,
  ...
}:
let
  # See the headphone-jack note below `hardware.*` for why this exists.
  #
  # Order is load-bearing: `Auto-Mute Mode` has to go first. While it is
  # enabled the driver owns the headphone switch and mutes it to match a jack
  # that always reads "unplugged", so unmuting first just gets undone.
  headphoneQuirk = pkgs.writeShellScript "alc236-headphone-quirk" ''
    set -eu
    amixer=${pkgs.alsa-utils}/bin/amixer

    # sound.target is not a promise that the mixer is up yet.
    for _ in $(seq 1 30); do
      if "$amixer" -c sofhdadsp scontrols > /dev/null 2>&1; then break; fi
      sleep 1
    done

    "$amixer" -c sofhdadsp sset 'Auto-Mute Mode' Disabled
    "$amixer" -c sofhdadsp sset 'Headphone' unmute
  '';
in
{
  imports = [
    (modulesPath + "/installer/scan/not-detected.nix")
  ];

  boot = {
    initrd = {
      availableKernelModules = [
        "vmd"
        "nvme"
        "xhci_pci"
      ];
      kernelModules = [ "dm-snapshot" ];
    };
    kernelModules = [ "kvm-intel" ];
    loader = {
      efi = {
        canTouchEfiVariables = true;
        efiSysMountPoint = "/boot/efi";
      };
      grub = {
        device = "nodev";
        efiSupport = true;
        configurationLimit = 5;
      };
    };
  };

  hardware.cpu.intel.updateMicrocode = lib.mkDefault config.hardware.enableRedistributableFirmware;
  hardware.opentabletdriver.enable = true;
  hardware.graphics.enable = lib.mkDefault true;

  # The headphone jack on this board never announces itself, so nothing
  # downstream ever learns that earphones went in.
  #
  # The codec is a Realtek ALC236 sitting behind SOF's generic
  # `skl_hda_dsp_generic` machine driver, and Realtek's quirk table is keyed on
  # PCI subsystem ID. SOF presents `103c:0000` where this board is actually
  # `103c:89bc`, so the boot log reads
  #
  #   snd_hda_codec_alc269 ehdaudio0D0: ALC236: picked fixup  for PCI SSID 103c:0000
  #
  # with an empty fixup name: none of HP's ALC236 quirks are applied. The
  # `Headphone Jack` kcontrol then never flips, which means `Auto-Mute Mode`
  # keeps the headphone amp muted — it mutes whatever is "not plugged in" — the
  # ACP headphone port never becomes available, and PipeWire never grows a
  # Headphones sink. Plugging earphones in does nothing whatsoever.
  #
  # This is an upstream bug rather than anything local: the same empty fixup is
  # reported for the sibling 15-dy2xxx as thesofproject/linux#5922 and for this
  # exact 89BC board, unfixed as of 6.18.
  #
  # The output path itself is intact. Unmute the headphone amp by hand and
  # sound comes out of the earphones, which is all this does — take the
  # decision away from a jack detection that cannot make it.
  #
  # Two consequences, both of which show up daily:
  #
  #   * The speakers no longer go quiet on their own. `Master` is the speaker
  #     and `Headphone` is the jack, and PipeWire maps the sink's mute onto
  #     `Master`, so the mute key is now "speakers off, earphones keep
  #     playing". That is the switch to reach for when the earphones go in —
  #     and the reason mute no longer silences everything.
  #   * Volume still covers both, because PipeWire applies it in software
  #     rather than through the hardware `Master`.
  systemd.services.alc236-headphone-quirk = {
    description = "Force the ALC236 headphone amp on (jack detection is broken)";
    wantedBy = [ "multi-user.target" ];
    after = [ "sound.target" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = headphoneQuirk;
    };
  };

  # The codec restores its own mixer state across a suspend, which would put
  # the amp back under auto-mute's control.
  powerManagement.resumeCommands = "${headphoneQuirk}";

  nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";

  disko.devices = {
    disk.main = {
      type = "disk";
      device = "/dev/nvme0n1";
      content = {
        type = "gpt";
        partitions = {
          boot = {
            size = "1G";
            type = "EF00";
            content = {
              type = "filesystem";
              format = "vfat";
              mountpoint = "/boot/efi";
              mountOptions = [ "umask=0077" ];
            };
          };
          lvm = {
            size = "100%";
            type = "8E00";
            content = {
              type = "lvm_pv";
              vg = "main_vg";
            };
          };
        };
      };
    };

    lvm_vg.main_vg = {
      type = "lvm_vg";
      lvs = {
        root = {
          size = "20G";
          content = {
            type = "filesystem";
            format = "ext4";
            mountpoint = "/";
            mountOptions = [
              "defaults"
              "noatime"
            ];
          };
        };
        nix = {
          size = "100G";
          content = {
            type = "filesystem";
            format = "ext4";
            mountpoint = "/nix";
            mountOptions = [
              "defaults"
              "noatime"
            ];
          };
        };
        home = {
          size = "100G";
          content = {
            type = "filesystem";
            format = "ext4";
            mountpoint = "/home";
            mountOptions = [
              "defaults"
              "noatime"
            ];
          };
        };
      };
    };
  };

  swapDevices = [
    {
      device = "/var/lib/swapfile";
      size = 12 * 1024;
    }
  ];
}
