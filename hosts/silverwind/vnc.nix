# On-demand VNC tunnel: connecting to localhost:5901 starts the ssh forward;
# it shuts down again after 5 min without connections. The target
# (VNC_REMOTE, VNC_SOCKET) comes from an agenix secret.
{
  config,
  pkgs,
  self,
  ...
}: let
  username = config.modules.system.username;
in {
  age.secrets.vnc-tunnel = {
    file = self + "/secrets/vnc-tunnel.age";
    owner = username;
  };

  home-manager.users.${username}.systemd.user = {
    sockets.vnc-tunnel = {
      Unit.Description = "On-demand VNC tunnel";
      Socket.ListenStream = "127.0.0.1:5901";
      Install.WantedBy = ["sockets.target"];
    };
    services.vnc-tunnel = {
      Unit = {
        Requires = ["vnc-tunnel-ssh.service"];
        After = ["vnc-tunnel-ssh.service"];
      };
      Service.ExecStart = "${pkgs.systemd}/lib/systemd/systemd-socket-proxyd --exit-idle-time=5min 127.0.0.1:15901";
    };
    services.vnc-tunnel-ssh = {
      Unit.StopWhenUnneeded = true;
      Service = {
        Environment = "SSH_AUTH_SOCK=%t/gcr/ssh";
        EnvironmentFile = config.age.secrets.vnc-tunnel.path;
        ExecStart = "${pkgs.openssh}/bin/ssh -N -o ExitOnForwardFailure=yes -o ServerAliveInterval=30 -o BatchMode=yes -o ForwardX11=no -L 15901:\${VNC_SOCKET} \${VNC_REMOTE}";
        # Wait until the forward listens so the first connection doesn't race it
        ExecStartPost = "${pkgs.bash}/bin/bash -c 'for i in $(seq 50); do ${pkgs.netcat}/bin/nc -z 127.0.0.1 15901 && exit 0; sleep 0.2; done; exit 1'";
      };
    };
  };
}
