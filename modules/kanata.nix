{ mkFeature, ... }@args:
mkFeature args {
  name = "kanata";
  system =
    {
      pkgs,
      config,
      lib,
      ...
    }:
    let
      unit = "kanata-internalKeyboard";
      allowedUsers = config.my.accounts;
    in
    {
      boot.kernelModules = [ "uinput" ];

      hardware.uinput.enable = true;

      systemd.services.${unit}.serviceConfig.SupplementaryGroups = [
        "input"
        "uinput"
      ];

      security.polkit = {
        enable = true;
        extraConfig = lib.optionalString (allowedUsers != [ ]) ''
          polkit.addRule(function(action, subject) {
            if (action.id !== "org.freedesktop.systemd1.manage-units")
              return;

            var unit = action.lookup("unit");
            if (unit !== "${unit}" && unit !== "${unit}.service")
              return;

            var allowed = ${builtins.toJSON allowedUsers};
            if (allowed.indexOf(subject.user) !== -1 && subject.local && subject.active)
              return polkit.Result.YES;
          });
        '';
      };

      services.kanata = {
        enable = true;
        keyboards = {
          internalKeyboard = {
            devices = [ "/dev/input/by-path/platform-i8042-serio-0-event-kbd" ];
            extraDefCfg = "process-unmapped-keys yes";
            config = ''
              (defsrc
                  `     1    2    3    4    5    6    7    8    9    0    -    =     bspc
                  tab     q    w    e    r    t    y    u    i    o    p    [    ]      \
                  caps     a    s    d    f    g    h    j    k    l    ;    '        ret
                  lshift     z    x    c    v    b    n    m    ,    .    /        rshift
              )
              (defalias
                  caps  (tap-hold       250    250     esc     (layer-toggle vi-mode))
                  a     (tap-hold       250    250     a       lalt   )
                  s     (tap-hold       250    250     s       lmeta  )
                  d     (tap-hold       250    250     d       lshift )
                  f     (tap-hold       250    250     f       lctrl  )

                  j     (tap-hold       250    250     j       rctrl  )
                  k     (tap-hold       250    250     k       rshift )
                  l     (tap-hold       250    250     l       rmeta  )
                  ;     (tap-hold       250    250     ;       ralt   )

                  up     (tap-hold       200    200     up     up     )
                  dwn    (tap-hold       200    200     down   down   )
                  lft    (tap-hold       200    200     left   left   )
                  rgt    (tap-hold       200    200     right  right  )
              )
              (deflayer default
                  _      _    _    _    _    _    _    _    _    _    _    _    _       _
                  _       _    _    _    _    _    _    _    _    _    _    _    _      _
                  @caps   @a   @s   @d   @f    _    _   @j   @k   @l   @;    _          _
                  _          _    _    _    _    _    _    _    _    _    _             _
              )
              (deflayer vi-mode
                  _     _    _    _    _    _    _    _    _    _    _    _    _        _
                  _      _    _    _    _    _    _    _    _    _    _    _    _       _
                  _       _    _    _    _    _ @lft @dwn  @up @rgt    _    _           _
                  _         _    _    _    _    _    _    _    _    _    _              _
              )
              (deflayer empty
                  _     _    _    _    _    _    _    _    _    _    _    _    _        _
                  _      _    _    _    _    _    _    _    _    _    _    _    _       _
                  _       _    _    _    _    _    _    _    _    _    _    _           _
                  _         _    _    _    _    _    _    _    _    _    _              _
              )
            '';
          };
        };
      };

      services.udev.extraRules = ''
        KERNEL=="uinput", MODE="0660", GROUP="uinput", OPTIONS+="static_node=uinput"
      '';
    };

  user = { pkgs, ... }: {
    packages = [
      pkgs.kanata

      (pkgs.writeShellScriptBin "kanata-toggle" ''
        set -e

        unit=kanata-internalKeyboard.service
        action=$1
        [ -n "$action" ] || action=toggle

        case "$action" in
          on | start)
            systemctl start "$unit"
            ;;
          off | stop)
            systemctl stop "$unit"
            ;;
          toggle)
            if systemctl is-active --quiet "$unit"; then
              systemctl stop "$unit"
            else
              systemctl start "$unit"
            fi
            ;;
          status)
            systemctl status "$unit"
            ;;
          *)
            echo "usage: kanata-toggle [on|off|toggle|status]" >&2
            exit 2
            ;;
        esac
      '')
    ];
  };
}
