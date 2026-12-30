{
  config,
  lib,
  pkgs,
  self,
  ...
}:
with lib;
let
  cfg = config.modules.services.intServices;
  hashIfExists = f:
    if builtins.pathExists f
    then builtins.hashFile "sha256" f
    else "absent";
  out = "/run/int-services";

  # The list is a secret, because it shows the internal network. Thus it is
  # read at runtime, and Caddy and Unbound get files generated from it.
  render = pkgs.writeShellScript "int-services-render" ''
    set -euo pipefail
    install -d -m 0755 ${out}
    caddy=$(mktemp -p ${out})
    dns=$(mktemp -p ${out})
    printf 'server:\n  local-zone: "%s." static\n' ${cfg.domain} > "$dns"
    # Line: <name> <upstream> [insecure]. A name without a dot is under the
    # domain; a full name gets its own zone, so that only this name changes.
    while read -r name upstream flag rest; do
      case "$name" in "" | "#"*) continue ;; esac
      if ! [[ "$name" =~ ^[a-z0-9.-]+$ ]] || [ -z "$upstream" ] \
         || { [ -n "$flag" ] && [ "$flag" != insecure ]; } || [ -n "$rest" ]; then
        echo "int-services: bad line: $name $upstream $flag $rest" >&2
        rm -f "$caddy" "$dns"
        exit 1
      fi
      if [[ "$name" == *.* ]]; then
        fqdn=$name
        printf '  local-zone: "%s." static\n' "$fqdn" >> "$dns"
      else
        fqdn=$name.${cfg.domain}
      fi
      printf '@int-%s host %s\nhandle @int-%s {\n    reverse_proxy %s' "$fqdn" "$fqdn" "$fqdn" "$upstream" >> "$caddy"
      # Without the Host header, an HTTPS upstream gets its address as host
      # and builds wrong redirects.
      if [[ "$upstream" == https://* ]]; then
        printf ' {\n        header_up Host {host}\n' >> "$caddy"
        [ "$flag" = insecure ] && printf '        transport http {\n            tls_insecure_skip_verify\n        }\n' >> "$caddy"
        printf '    }' >> "$caddy"
      fi
      printf '\n}\n\n' >> "$caddy"
      printf '  local-data: "%s. A %s"\n' "$fqdn" ${cfg.address} >> "$dns"
    done < ${config.age.secrets.int-services.path}
    chmod 0644 "$caddy" "$dns"
    mv "$caddy" ${out}/caddy
    mv "$dns" ${out}/unbound.conf
  '';
in {
  options.modules.services.intServices = {
    enable = mkEnableOption "internal services: one list for the Caddy routes and the DNS records";

    domain = mkOption {
      type = types.str;
      default = "int.kai.run";
      description = "Domain of the internal services.";
    };

    address = mkOption {
      type = types.str;
      example = "192.168.32.161";
      description = "Address of this host. All names point to it, and Unbound listens on it.";
    };

    interface = mkOption {
      type = types.str;
      example = "ens18";
      description = "Interface on which port 53 is open.";
    };
  };

  config = mkIf cfg.enable {
    age.secrets.int-services = {
      file = self + "/secrets/int-services.age";
    };

    systemd.services.int-services = {
      description = "Generate the Caddy routes and DNS records of the internal services";
      wantedBy = ["multi-user.target"];
      after = ["agenix.service"];
      wants = ["agenix.service"];
      before = ["caddy.service" "unbound.service"];
      # The list is a runtime secret, so a change to it alters no store path.
      restartTriggers = [(hashIfExists config.age.secrets.int-services.file)];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStart = render;
        ExecStartPost = "${pkgs.systemd}/bin/systemctl --no-block try-reload-or-restart caddy.service unbound.service";
      };
    };

    # Not "requires": a restart of the list would then restart Caddy too.
    systemd.services.caddy = {
      after = ["int-services.service"];
      wants = ["int-services.service"];
    };
    systemd.services.unbound = {
      after = ["int-services.service"];
      wants = ["int-services.service"];
    };

    services.unbound = {
      enable = true;
      # This Unbound answers only for the internal domain, thus this host must
      # not use it as its own resolver.
      resolveLocalQueries = false;
      enableRootTrustAnchor = false;
      settings = {
        server = {
          interface = [cfg.address];
          access-control = [
            "127.0.0.0/8 allow"
            "10.0.0.0/8 allow"
            "192.168.0.0/16 allow"
            "100.64.0.0/10 allow"
            "0.0.0.0/0 refuse"
          ];
          # Refuse all other names, so that this is not an open resolver.
          local-zone = [''"." refuse''];
        };
        include = "${out}/unbound.conf";
      };
    };

    networking.firewall.interfaces.${cfg.interface} = {
      allowedUDPPorts = [53];
      allowedTCPPorts = [53];
    };
  };
}
