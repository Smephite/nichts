# On-demand VNC tunnels: connecting to localhost:<port> starts the ssh forward;
# it shuts down again after 5 min without connections. The targets come from
# one agenix secret: VNC_SOCKET (same per-uid path on every host) plus one
# remote variable per tunnel (VNC_REMOTE, VNC_REMOTE_FENGA2, ...). Jump hosts
# etc. are left to ~/.ssh/config.
{
  config,
  lib,
  pkgs,
  self,
  ...
}: let
  username = config.modules.system.username;

  # name: unit name suffix, port: local VNC port, remoteVar: env var in the secret
  mkTunnel = {
    name,
    port,
    remoteVar,
  }: let
    unit = "vnc-tunnel${lib.optionalString (name != "") "-${name}"}";
    # Internal port the ssh forward listens on, proxied to by socket-proxyd
    fwdPort = toString (port + 10000);
  in {
    sockets.${unit} = {
      Unit.Description = "On-demand VNC tunnel${lib.optionalString (name != "") " (${name})"}";
      Socket.ListenStream = "127.0.0.1:${toString port}";
      Install.WantedBy = ["sockets.target"];
    };
    services.${unit} = {
      Unit = {
        # BindsTo (not Requires) so the proxy also stops when ssh dies on its
        # own; otherwise it lingers forwarding to a dead port until idle exit.
        BindsTo = ["${unit}-ssh.service"];
        After = ["${unit}-ssh.service"];
      };
      Service.ExecStart = "${pkgs.systemd}/lib/systemd/systemd-socket-proxyd --exit-idle-time=5min 127.0.0.1:${fwdPort}";
    };
    services."${unit}-ssh" = {
      Unit.StopWhenUnneeded = true;
      Service = {
        Environment = "SSH_AUTH_SOCK=%t/gcr/ssh";
        EnvironmentFile = config.age.secrets.vnc-tunnel.path;
        ExecStart = "${pkgs.openssh}/bin/ssh -N -o ExitOnForwardFailure=yes -o ServerAliveInterval=30 -o BatchMode=yes -o ForwardX11=no -L ${fwdPort}:\${VNC_SOCKET} \${${remoteVar}}";
        # Wait until the forward listens so the first connection doesn't race it
        ExecStartPost = "${pkgs.bash}/bin/bash -c 'for i in $(seq 50); do ${pkgs.netcat}/bin/nc -z 127.0.0.1 ${fwdPort} && exit 0; sleep 0.2; done; exit 1'";
      };
    };
  };
in {
  age.secrets.vnc-tunnel = {
    file = self + "/secrets/vnc-tunnel.age";
    owner = username;
  };

  home-manager.users.${username}.systemd.user = lib.mkMerge [
    (mkTunnel {
      name = "";
      port = 5901;
      remoteVar = "VNC_REMOTE";
    })
    (mkTunnel {
      name = "fenga2";
      port = 5902;
      remoteVar = "VNC_REMOTE_FENGA2";
    })
  ];
}
