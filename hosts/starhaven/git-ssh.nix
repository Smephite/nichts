{pkgs, ...}: let
  port = 2222;
  # Forgejo's built-in SSH server on c3, over nylon.
  upstream = "172.24.0.23:${toString port}";
in {
  # Same userspace relay as amp-sftp.nix, so connections still pass through
  # INPUT and the CrowdSec bouncer. Forgejo sees every client as starhaven.
  systemd.sockets.git-ssh = {
    wantedBy = ["sockets.target"];
    listenStreams = [(toString port)];
  };

  systemd.services.git-ssh = {
    requires = ["git-ssh.socket"];
    after = ["git-ssh.socket"];
    serviceConfig = {
      ExecStart = "${pkgs.systemd}/lib/systemd/systemd-socket-proxyd ${upstream}";
      DynamicUser = true;
      PrivateTmp = true;
      PrivateDevices = true;
      ProtectSystem = "strict";
      ProtectHome = true;
      NoNewPrivileges = true;
      RestrictAddressFamilies = ["AF_INET" "AF_INET6"];
    };
  };

  networking.firewall.allowedTCPPorts = [port];
}
