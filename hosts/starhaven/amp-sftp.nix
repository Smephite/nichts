{
  config,
  lib,
  pkgs,
  self,
  ...
}: let
  # AMP's embedded SFTP servers on the game host: 2223 is ADS, 2224 the game
  # instance. New AMP instances get their own port - add it here. The ports
  # are public anyway (a scan shows them); only the target host is secret.
  ports = [2223 2224];
in {
  # Target host (AMP_UPSTREAM), relayed to on the same port.
  age.secrets.amp-sftp.file = self + "/secrets/amp-sftp.age";

  # Plain TCP relay over wg0; Caddy only proxies HTTP. A userspace proxy rather
  # than DNAT so connections still pass through INPUT, where the CrowdSec
  # bouncer drops banned addresses - forwarded packets would bypass it.
  #
  # AMP sees every client as starhaven (172.26.0.2), not the real address.
  systemd.sockets = lib.listToAttrs (map (port:
    lib.nameValuePair "amp-sftp-${toString port}" {
      wantedBy = ["sockets.target"];
      listenStreams = [(toString port)];
    })
  ports);

  systemd.services = lib.listToAttrs (map (port:
    lib.nameValuePair "amp-sftp-${toString port}" {
      requires = ["amp-sftp-${toString port}.socket"];
      after = ["amp-sftp-${toString port}.socket" "wg-quick-wg0.service" "agenix.service"];
      serviceConfig = {
        # Read as root before DynamicUser drops privileges, so the secret can
        # stay root-only.
        EnvironmentFile = config.age.secrets.amp-sftp.path;
        ExecStart = "${pkgs.systemd}/lib/systemd/systemd-socket-proxyd \${AMP_UPSTREAM}:${toString port}";
        DynamicUser = true;
        PrivateTmp = true;
        PrivateDevices = true;
        ProtectSystem = "strict";
        ProtectHome = true;
        NoNewPrivileges = true;
        RestrictAddressFamilies = ["AF_INET" "AF_INET6"];
      };
    })
  ports);

  networking.firewall.allowedTCPPorts = ports;
}
