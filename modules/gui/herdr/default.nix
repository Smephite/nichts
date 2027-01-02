{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:
with lib;
let
  cfg = config.modules.programs.herdr;
  username = config.modules.system.username;
  herdr = inputs.nichts-unfree.lib.herdr;
  machines = herdr.machines // cfg.extraMachines;

  # Link each source file, not the mod folders: herdr-app writes its own
  # editor files (gpui-kit.d.ts, jsconfig.json) into every mod folder.
  addonFiles = dir:
    map (path: removePrefix "${toString herdr.src}/" (toString path))
    (filesystem.listFilesRecursive (herdr.src + "/${dir}"));
  linked = addonFiles "mods" ++ addonFiles "layouts" ++ ["AGENTS.local.md"];

  # Adds each default machine that is missing. It never removes a machine, so
  # machines added at runtime stay. A machine removed with `hc machine rm`
  # comes back at the next login while it is in the defaults.
  ensureMachines = pkgs.writeShellScript "herdr-default-machines" ''
    export PATH=${makeBinPath [pkgs.herdr-core pkgs.jq pkgs.openssh pkgs.coreutils pkgs.gnugrep]}:$PATH
    known=$(hc machine ls --json | jq -r '.machines[].name')
    ${concatStringsSep "\n" (mapAttrsToList (name: m: ''
        if ! printf '%s\n' "$known" | grep -qx ${escapeShellArg name}; then
          hc machine add ${escapeShellArg m.target} --name ${escapeShellArg name} ${optionalString ((m.session or null) != null) "--session ${escapeShellArg m.session}"} \
            || echo "herdr: could not add ${name}" >&2
        fi
      '')
      machines)}
  '';
in {
  options.modules.programs.herdr = {
    enable = mkEnableOption "the herdr-app add-ons and default herdr-core machines from nichts-unfree";

    extraMachines = mkOption {
      type = types.attrsOf (types.submodule {
        options = {
          target = mkOption {
            type = types.str;
            description = "How ssh reaches the machine: a host from ~/.ssh/config or user@host.";
          };
          session = mkOption {
            type = types.nullOr types.str;
            default = null;
            description = "The hc session on that machine; null uses its default session.";
          };
        };
      });
      default = {};
      description = "Machines for this host in addition to the defaults from nichts-unfree.";
    };
  };

  config = mkIf cfg.enable {
    assertions = [
      {
        assertion = config.modules.system.nichtsUnfree.enable;
        message = "modules.programs.herdr needs modules.system.nichtsUnfree.enable, which supplies the add-ons.";
      }
    ];

    home-manager.users.${username} = mkIf config.modules.other.home-manager.enable ({lib, ...}: {
      # force replaces the hand-made copies from before this module.
      xdg.configFile = listToAttrs (map (rel:
          nameValuePair "herdr-app/${rel}" {
            source = herdr.src + "/${rel}";
            force = true;
          })
        linked);

      # herdr-app rewrites keys.json itself, so merge only the bindings that the
      # add-ons need and keep every other binding.
      home.activation.herdrKeys = lib.hm.dag.entryAfter ["writeBoundary"] ''
        keys="$HOME/.config/herdr-app/keys.json"
        mkdir -p "$(dirname "$keys")"
        if [ -f "$keys" ]; then
          tmp=$(mktemp)
          ${pkgs.jq}/bin/jq -s '.[0] * .[1]' "$keys" ${herdr.src}/keys.json > "$tmp" && mv "$tmp" "$keys"
        else
          install -m 644 ${herdr.src}/keys.json "$keys"
        fi
      '';

      # ssh needs the agent of the graphical session to reach the machines.
      systemd.user.services.herdr-default-machines = {
        Unit = {
          Description = "Add the default herdr-core machines";
          After = ["graphical-session.target"];
          PartOf = ["graphical-session.target"];
        };
        Service = {
          Type = "oneshot";
          ExecStart = "${ensureMachines}";
        };
        Install.WantedBy = ["graphical-session.target"];
      };
    });
  };
}
