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

  # The TrueNAS share maps all access to its own attic user, so these only
  # pin the IDs c3 already assigned.
  users.users.atticd = {
    isSystemUser = true;
    uid = 994;
    group = "atticd";
  };
  users.groups.atticd.gid = 992;

  # NAR chunks live on the TrueNAS; the SQLite db stays local (no SQLite over NFS).
  boot.supportedFilesystems = ["nfs"];
  fileSystems."/mnt/nas/attic" = {
    device = "10.32.0.2:/mnt/main/attic";
    fsType = "nfs";
    options = ["nfsvers=4.2" "_netdev" "noatime"];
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

        garbage-collection = {
          interval = "12 hours";
          default-retention-period = "30 days";
        };
      };
    };
  };

  networking.firewall.allowedTCPPorts = [11974 5173];

  modules = {
    services.caddy.enable = true;
    services.forgejo = {
      enable = true;
      rootUrl = "http://c3.wol.int.kai.run:31415/";
      openFirewall = true;
      requireSignin = true;
      defaultPrivate = true;
      minRsaSize = 2047;
      lfs.enable = true;
    };
    services.forgejo-runner = {
      enable = true;
      name = "c3.wol.int.kai.run";
      url = "http://c3.wol.int.kai.run:31415/";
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
