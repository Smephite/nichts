{
  config,
  lib,
  pkgs,
  self,
  ...
}: {
  imports = [
    ./packages.nix
    ./wireguard.nix
    ./amp-sftp.nix
    ./git-ssh.nix
    ./backup.nix
  ];

  age.secrets.nylon_key.file = self + "/secrets/nylon." + config.networking.hostName + ".age";

  age.secrets.radicle_secret.file = self + "/secrets/radicle.${config.networking.hostName}.age";

  services = {
    whoami = {
      enable = true;
      port = 8413;
    };

    logrotate.checkConfig = false;
    glusterfs = {
      enable = true;
    };
    #    radicle = {
    #      enable = true;
    #      publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIDj2PdPzTSfMumaS+6eFvPkEi3+rRr+727EsPt9adxx1 radicle";
    #      privateKeyFile = config.age.secrets.radicle_secret.path;
    #
    #      settings = {
    #        node = {
    #          alias = "starhaven.ext.kai.run";
    #          peers = {type = "dynamic"; };
    #          externalAddresses = [ "starhaven.ext.kai.run:${builtins.toString config.services.radicle.node.listenPort}" ];
    #          network = "main";
    #          seedingPolicy = { default = "block"; };
    #        };
    #      };
    #
    #      node = {
    #        openFirewall = true;
    #        listenPort = 8776;
    #      };
    #
    #      httpd = {
    #        enable = true;
    #        listenAddress = "0.0.0.0"; # for now...
    #        listenPort = 8081;
    #      };
    #    };
  };

  # Public-facing: keys and SSH-CA certificates only.
  services.openssh.settings = {
    PasswordAuthentication = false;
    KbdInteractiveAuthentication = false;
  };

  networking = {
    firewall = {
      allowedTCPPorts = [
        8081
        25
        465
        587
        143
        993
        110
        995
        4190
      ];
    };
  };

  modules = {
    # Phase 2 of the kanidm SSO migration. Traefik keeps 80/443; Caddy runs
    # alongside it on 9080/9443 so it can be exercised end to end without
    # touching production routing. Moves to 80/443 in phase 4.
    services.caddy = {
      enable = true;
      httpPort = 80;
      httpsPort = 443;
    };

    # Forward auth for Caddy: oauth2-proxy against kanidm, plus the redis
    # session store it needs. Both bind loopback only.
    services.sso = {
      enable = true;
      issuerUrl = "https://idm.kai.run/oauth2/openid/proxy";
      redirectURL = "https://sso.kai.run/oauth2/callback";
      cookieDomain = ".kai.run";
      whitelistDomains = [".kai.run"];
    };

    # kanidm itself. Native rather than Docker: everything else on this host
    # already is, and Docker 29 took the ingress down once.
    #
    # TLS here is only the Caddy -> kanidm hop on loopback. kanidm refuses to
    # start without a certificate, so it gets a long-lived self-signed one from
    # agenix; the public certificate is Caddy's wildcard.
    services.kanidm = {
      enable = true;
      domain = "idm.kai.run";
      origin = "https://idm.kai.run";
      bindAddress = "127.0.0.1:8443";
    };

    # Drains kanidm's message queue so credential-reset links arrive by email.
    services.kanidmMailSender = {
      enable = true;
      clientUri = "https://idm.kai.run";
    };
    # Bans from the sshd journal and Caddy's access log, dropped in INPUT
    # before they reach either.
    services.crowdsec = {
      enable = true;
      whitelist = ["2a02:169:ca::/48"]; # home
    };
    services.docker.enable = true;
    system.network.enable = lib.mkForce false;
    system.network.nylon-wg = {
      enable = true;
      node.key = config.age.secrets.nylon_key.path;
    };
    other.home-manager.enable = true;
  };

  # Nix queries a narinfo for every store path; misses are 404s that trip
  # http-crawl-non_statics. The cache requires auth anyway.
  services.crowdsec.settings.parsers.s02Enrich = [
    {
      name = "nichts/attic-narinfo";
      description = "Ignore narinfo lookups on the binary cache";
      whitelist = {
        reason = "nix narinfo lookup";
        expression = ["evt.Meta.target_fqdn == 'cache.kai.run' && evt.Meta.http_path endsWith '.narinfo'"];
      };
    }
  ];

  networking = {
    hostName = "starhaven";
    domain = "core.kai.run";

    # Interfaces
    interfaces.eth0 = {
      macAddress = "00:50:56:5d:24:92";
      ipv6.addresses = [
        {
          address = "2a02:c207:3018:0000:0000:0000:0000:0001";
          prefixLength = 64;
        }
      ];
      ipv4.addresses = [
        {
          address = "109.123.248.65";
          prefixLength = 20;
        }
      ];
    };

    defaultGateway = {
      address = "109.123.240.1";
      interface = "eth0";
    };
    defaultGateway6 = {
      address = "fe80::1";
      interface = "eth0";
    };
    nameservers = [
      "213.136.95.10"
      "213.136.95.11"
      "2a02:c207::1:53"
    ];
  };

  # This value determines the NixOS release from which the default
  # settings for stateful data, like file locations and database versions
  # on your system were taken. It's perfectly fine and recommended to leave
  # this value at the release version of the first install of this system.
  # Before changing this value read the documentation for this option
  # (e.g. man configuration.nix or on https://nixos.org/nixos/options.html).
  system.stateVersion = "23.11"; # Did you read the comment?
}
