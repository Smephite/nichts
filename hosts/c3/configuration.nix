{
  config,
  lib,
  pkgs,
  self,
  ...
}: {
  imports = [
    ./packages.nix
    ./dsa-lexicon.nix
  ];

  age.identityPaths = ["/etc/ssh/ssh_host_ed25519_key"];

  services.qemuGuest.enable = true;
  services.fstrim.enable = true;

  # TrueNAS shares (no mapall, root squashed) check the numeric IDs c3 sends.
  # Each share's top directory is 1017:1025 mode 2770, so services get in
  # through the c3 group (1025 on the NAS) and own the files they create.
  # UIDs are pinned because files on the NAS carry them.
  users.groups.nas.gid = 1025;
  users.users.atticd = {
    isSystemUser = true;
    uid = 994;
    group = "atticd";
    extraGroups = ["nas"];
  };
  users.groups.atticd.gid = 992;
  users.users.forgejo = {
    uid = 993;
    extraGroups = ["nas"];
  };
  users.groups.forgejo.gid = 991;
  # Browse and restore from the shares without sudo (root is squashed there).
  users.users.${config.modules.system.username}.extraGroups = ["nas"];

  # NAR chunks live on the TrueNAS; the SQLite db stays local (no SQLite over NFS).
  boot.supportedFilesystems = ["nfs"];
  fileSystems = let
    nas = path: {
      device = "10.32.0.2:/mnt/main/${path}";
      fsType = "nfs";
      options = ["nfsvers=4.2" "_netdev" "noatime" "x-systemd.automount" "x-systemd.mount-timeout=60"];
    };
  in {
    "/mnt/nas/attic" = nas "attic";
    "/mnt/nas/backup" = nas "backup/c3";
  };

  # Mounts go stale on a TrueNAS reboot and never recover. Relies on
  # x-systemd.automount to remount after the umount.
  systemd.services.nas-mount-watchdog = {
    description = "Remount stale NAS shares";
    serviceConfig.Type = "oneshot";
    path = [pkgs.coreutils pkgs.util-linux];
    script = ''
      for m in /mnt/nas/attic /mnt/nas/backup; do
        if ! timeout 20 stat -f "$m" >/dev/null 2>&1; then
          echo "$m unreadable, remounting"
          umount -l "$m" || true
          timeout 60 stat -f "$m" >/dev/null && echo "$m back" || echo "$m still unreadable"
        fi
      done
    '';
  };
  systemd.timers.nas-mount-watchdog = {
    wantedBy = ["timers.target"];
    timerConfig = {
      OnBootSec = "2min";
      OnUnitActiveSec = "1min";
    };
  };

  # Consistent dump (repos, DB, LFS, config) every 3h. forgejo dump does not
  # rotate: keep everything for 2 days, then the last dump of each day for 30.
  services.forgejo.dump = {
    enable = true;
    interval = "00/3:00";
    backupDir = "/mnt/nas/backup/forgejo";
    type = "tar.zst";
  };
  systemd.services.forgejo-dump = {
    unitConfig.RequiresMountsFor = ["/mnt/nas/backup"];
    # backupDir is created once by hand: it is the unit's WorkingDirectory, so
    # an ExecStartPre could not create it, and tmpfiles runs before the mount.
    serviceConfig.ExecStartPost = let
      prune = pkgs.writeShellScript "forgejo-dump-prune" ''
        set -eu
        PATH=${lib.makeBinPath [pkgs.coreutils]}
        now=$(date +%s)
        declare -A kept
        # Newest first, so the dump kept for a day is its last one. The time
        # comes from the name (forgejo-dump-<unix>.tar.zst), not the mtime.
        for f in $(ls -1 forgejo-dump-*.tar.zst 2>/dev/null | sort -r); do
          ts=''${f#forgejo-dump-}
          ts=''${ts%%.*}
          age=$((now - ts))
          if [ "$age" -lt $((2 * 86400)) ]; then continue; fi
          if [ "$age" -gt $((30 * 86400)) ]; then rm -- "$f"; continue; fi
          day=$(date -d "@$ts" +%F)
          if [ -n "''${kept[$day]:-}" ]; then rm -- "$f"; else kept[$day]=1; fi
        done
      '';
    in "${prune}";
  };

  age.secrets.attic-credentials = {
    file = self + "/secrets/attic.c3.age";
    owner = "atticd";
    group = "atticd";
    mode = "0400";
  };

  age.secrets.forgejo-runner-token = {
    file = self + "/secrets/c3-forgejo-runner-token.age";
  };

  virtualisation.docker.enable = true;

  systemd.services.atticd = {
    # Never fall back to writing chunks onto the small root disk.
    unitConfig.RequiresMountsFor = ["/mnt/nas/attic"];
    serviceConfig = {
      DynamicUser = lib.mkForce false;
      User = "atticd";
      Group = "atticd";
    };
  };

  services = {
    whoami = {
      enable = true;
      port = 8413;
    };

    atticd = {
      enable = true;
      environmentFile = config.age.secrets.attic-credentials.path;

      settings = {
        listen = "[::]:11974";
        api-endpoint = "https://cache.kai.run/";
        allowed-hosts = ["cache.kai.run"];
        database.url = "sqlite:///var/lib/atticd/db.sqlite";

        storage = {
          type = "local";
          path = "/mnt/nas/attic/storage";
        };

        # Each chunk is one new file on the NAS. One file create over NFS
        # waits approximately 35 ms for the HDDs. Large chunks thus give fewer
        # creates. This is more important than the better deduplication of
        # small chunks.
        chunking = let
          mib = 1024 * 1024;
        in {
          nar-size-threshold = 8 * mib;
          min-size = 2 * mib;
          avg-size = 8 * mib;
          max-size = 32 * mib;
        };

        garbage-collection = {
          interval = "12 hours";
          default-retention-period = "30 days";
        };
      };
    };
  };

  networking.firewall.allowedTCPPorts = [11974 5173];
  networking.firewall.interfaces.nylon.allowedTCPPorts = [31415 2222];

  modules = {
    services.caddy.enable = true;
    services.intServices = {
      enable = true;
      address = "192.168.32.161";
      interface = "ens18";
    };
    # Public at git.kai.run through starhaven's Caddy; HTTP (31415) and the
    # built-in git SSH server (2222) are only reachable over nylon.
    services.forgejo = {
      enable = true;
      rootUrl = "https://git.kai.run/";
      requireSignin = true;
      defaultPrivate = true;
      minRsaSize = 2047;
      lfs.enable = true;
      # Registration only through kanidm (OIDC auto-registration).
      allowSignups = true;
      settings = {
        DEFAULT = {
          APP_NAME = "Kai's Git";
          APP_SLOGAN = "";
        };
        server = {
          # Everything needs sign-in anyway; skip the marketing home page.
          LANDING_PAGE = "login";
          DOMAIN = "git.kai.run";
          SSH_DOMAIN = "git.kai.run";
          START_SSH_SERVER = true;
          BUILTIN_SSH_SERVER_USER = "git";
          SSH_PORT = 2222;
          SSH_LISTEN_PORT = 2222;
        };
        service.ALLOW_ONLY_EXTERNAL_REGISTRATION = true;
        oauth2_client = {
          ENABLE_AUTO_REGISTRATION = true;
          USERNAME = "preferred_username";
          ACCOUNT_LINKING = "auto";
        };
      };
    };
    services.forgejo-runner = {
      enable = true;
      name = "c3.wol.int.kai.run";
      url = "http://127.0.0.1:31415/";
      uuid = "4f1a753e-c9e5-48c2-ad4d-4739891ac46c";
      tokenFile = config.age.secrets.forgejo-runner-token.path;
    };
    other.home-manager.enable = true;
    system.nichtsUnfree = {
      enable = true;
      deployKey = true;
    };
    system.network.nylon-wg = {
      enable = true;
      node.key = config.age.secrets.nylon_key.path;
    };
  };

  networking = {
    hostName = "c3";
    domain = "aurora.core.kai.run";
    useDHCP = lib.mkDefault true;
    # Storage network to the TrueNAS (10.32.0.0/24). No gateway: only the subnet itself is reached.
    interfaces.ens19 = {
      useDHCP = false;
      ipv4.addresses = [
        {
          address = "10.32.0.9";
          prefixLength = 24;
        }
      ];
    };
  };

  system.stateVersion = "25.05";
}
