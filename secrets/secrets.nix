let
  keys = import ./ssh/public_keys.nix;
  masterKeys = import ./ssh/master_keys.nix;
  allKeys = import ./ssh/all_keys.nix;
  allHosts = import ./ssh/host_keys.nix;
  allUsers = import ./ssh/user_keys.nix;

  userKeySecrets = import ./ssh/_user_secrets.nix;
in
  {
    # Caddy reverse proxy secrets
    "caddy/starhaven-caddyfile.age" = {
      publicKeys = [keys.host-starhaven] ++ masterKeys;
      armor = false;
    };
    "caddy/c3-caddyfile.age" = {
      publicKeys = [keys.host-c3] ++ masterKeys;
      armor = false;
    };
    "caddy/starhaven-services.age" = {
      publicKeys = [keys.host-starhaven] ++ masterKeys;
      armor = false;
    };
    "caddy/c3-services.age" = {
      publicKeys = [keys.host-c3] ++ masterKeys;
      armor = false;
    };
    "int-services.age" = {
      publicKeys = [keys.host-c3] ++ masterKeys;
      armor = false;
    };
    "caddy/env.age" = {
      publicKeys = [keys.host-starhaven keys.host-c3] ++ masterKeys;
      armor = false;
    };

    # oauth2-proxy (forward auth against kanidm)
    "sso/starhaven-client-secret.age" = {
      publicKeys = [keys.host-starhaven] ++ masterKeys;
      armor = false;
    };
    "sso/starhaven-cookie-secret.age" = {
      publicKeys = [keys.host-starhaven] ++ masterKeys;
      armor = false;
    };
    "sso/c3-client-secret.age" = {
      publicKeys = [keys.host-c3] ++ masterKeys;
      armor = false;
    };
    "sso/c3-cookie-secret.age" = {
      publicKeys = [keys.host-c3] ++ masterKeys;
      armor = false;
    };

    # kanidm mail sender (API token + SMTP password)
    "kanidm/starhaven-mail-sender.age" = {
      publicKeys = [keys.host-starhaven] ++ masterKeys;
      armor = false;
    };

    # kanidm server TLS for the loopback hop. Self-signed and long-lived; the
    # public certificate is Caddy's. Kept here so the pair is reproducible
    # rather than hand-placed on the host.
    "kanidm/starhaven-tls-chain.age" = {
      publicKeys = [keys.host-starhaven] ++ masterKeys;
      armor = false;
    };
    "kanidm/starhaven-tls-key.age" = {
      publicKeys = [keys.host-starhaven] ++ masterKeys;
      armor = false;
    };

    "telegram.age" = {
      publicKeys =
        [
          keys.host-starhaven
          keys.host-c3
        ]
        ++ masterKeys;
      armor = false;
    };
    "wg.starhaven.age" = {
      publicKeys = [keys.host-starhaven] ++ masterKeys;
      armor = false;
    };
    "wg.preshared.age" = {
      publicKeys = [keys.host-starhaven] ++ masterKeys;
      armor = false;
    };
    "wg.unifi.age" = {
      publicKeys = [keys.host-starhaven] ++ masterKeys;
      armor = false;
    };

    "nylon.central.age" = {
      publicKeys = [keys.host-starhaven keys.host-c3] ++ masterKeys;
      armor = false;
    };

    "nylon.starhaven.age" = {
      publicKeys = [keys.host-starhaven] ++ masterKeys;
      armor = false;
    };
    "nylon.c3.age" = {
      publicKeys = [keys.host-c3] ++ masterKeys;
      armor = false;
    };

    "nylon.central.key.age" = {
      publicKeys = [keys.host-starhaven] ++ masterKeys;
      armor = false;
    };

    "radicle.starhaven.age" = {
      publicKeys = [keys.host-starhaven] ++ masterKeys;
      armor = false;
    };

    "rbw.age" = {
      publicKeys =
        [
          keys.host-heartofgold
          keys.host-silverwind
        ]
        ++ masterKeys;
      armor = false;
    };

    "uni.vpn.age" = {
      publicKeys =
        [
          keys.host-heartofgold
          keys.host-silverwind
        ]
        ++ masterKeys;
      armor = false;
    };

    # AMP SFTP relay target (AMP_UPSTREAM), see hosts/starhaven/amp-sftp.nix
    "amp-sftp.age" = {
      publicKeys = [keys.host-starhaven] ++ masterKeys;
      armor = false;
    };

    # VNC tunnel target (VNC_REMOTE, VNC_SOCKET), see hosts/silverwind/vnc.nix
    "vnc-tunnel.age" = {
      publicKeys = [keys.host-silverwind] ++ masterKeys;
      armor = false;
    };

    "github-ro.age" = {
      publicKeys = allKeys;
      armor = false;
    };

    # Read-only deploy key for the private nichts-unfree flake input.
    # c3 rebuilds itself from git (modules/services/auto-update.nix), and that
    # eval runs as root, so root needs its own key to fetch the input.
    "github-unfree-deploy.age" = {
      publicKeys = [keys.host-c3] ++ masterKeys;
      armor = false;
    };

    "github-ssh.age" = {
      publicKeys = masterKeys;
      armor = false;
    };
    "gitlab-ssh.age" = {
      publicKeys = masterKeys;
      armor = false;
    };
    "forgejo-ssh.age" = {
      publicKeys = masterKeys;
      armor = false;
    };
    "c3-forgejo-runner-token.age" = {
      publicKeys = [keys.host-c3] ++ masterKeys;
      armor = false;
    };

    "attic.c3.age" = {
      publicKeys = [keys.host-c3] ++ masterKeys;
      armor = false;
    };

    "attic-pull.age" = {
      publicKeys = allKeys;
      armor = false;
    };

    "attic-push.age" = {
      publicKeys =
        [
          keys.host-heartofgold
          keys.host-silverwind
        ]
        ++ masterKeys;
      armor = false;
    };

    "attic-admin.age" = {
      publicKeys = masterKeys;
      armor = false;
    };
  }
  // userKeySecrets
