{
  config,
  lib,
  pkgs,
  ...
}:
with lib; let
  cfg = config.modules.services.forgejo-runner;
in {
  options.modules.services.forgejo-runner = {
    enable = mkEnableOption "Forgejo Actions runner";

    package = mkPackageOption pkgs "forgejo-runner" {};

    name = mkOption {
      type = types.str;
      default = config.networking.hostName;
      description = "Identifier reported to the Forgejo instance.";
    };

    url = mkOption {
      type = types.str;
      description = "Base URL of the Forgejo instance to register against.";
    };

    uuid = mkOption {
      type = types.str;
      description = "UUID of the already registered runner (`uuid` in its `.runner` file).";
    };

    tokenFile = mkOption {
      type = types.path;
      description = ''
        Path to a file containing only the runner token (`token` in its
        `.runner` file). Registration tokens are no longer supported.
      '';
    };

    labels = mkOption {
      type = types.listOf types.str;
      default = [
        "native:host"
        "debian-latest:docker://node:20-bookworm"
        "ubuntu-latest:docker://node:20-bookworm"
        "nixos-latest:docker://nixos/nix"
      ];
      description = "Labels mapping job runtimes to execution environments.";
    };
  };

  config = mkIf cfg.enable {
    services.forgejo-runner = {
      package = cfg.package;
      instances.${cfg.name} = {
        enable = true;
        settings = {
          runner.labels = cfg.labels;
          server.connections.default = {
            inherit (cfg) url uuid;
          };
        };
        secrets.server.connections.default.token_url = cfg.tokenFile;
        hostPackages = with pkgs; [
          bash
          coreutils
          curl
          gawk
          gitMinimal
          gnused
          nodejs
          openssh
          wget
          nix
          attic-client
        ];
      };
    };
  };
}
