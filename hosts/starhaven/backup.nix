{pkgs, ...}: let
  dir = "/var/backup/starhaven";
in {
  users.users.nasbackup = {
    isSystemUser = true;
    group = "nasbackup";
    home = dir;
    shell = pkgs.bashInteractive;
    openssh.authorizedKeys.keys = [
      ''restrict,command="${pkgs.rrsync}/bin/rrsync -ro /var/backup" ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICCn604YyxqUB0in5BnkUVM/zorvjsNK0hrn9jFhKMkx backup''
    ];
  };
  users.groups.nasbackup = {};

  systemd.services.starhaven-backup = {
    description = "Stage starhaven state for the NAS to pull";
    requires = ["docker.service"];
    after = ["docker.service" "kanidm.service"];
    path = with pkgs; [docker bashInteractive coreutils findutils gawk gnugrep gnused gnutar util-linux which zstd];
    serviceConfig = {
      Type = "oneshot";
      UMask = "0027";
    };
    script = ''
      set -euo pipefail
      mkdir -p ${dir}/mailcow ${dir}/kanidm ${dir}/voidauth ${dir}/files

      # mailcow's own tool: consistent DB dump plus vmail and the crypt keys,
      # pruning its dumps older than 3 days. The script insists the target is
      # world-writable (the containers write with their own uids); ${dir}
      # itself stays 0750, so nobody else can reach it. Reset on every run
      # because the chmod at the end strips it.
      chmod 0777 ${dir}/mailcow
      cd /srv/mailcow
      MAILCOW_BACKUP_LOCATION=${dir}/mailcow THREADS=2 \
        ./helper-scripts/backup_and_restore.sh backup all --delete-days 3

      # Copy of kanidm's online backups (written 22:00 UTC, 7 kept).
      cp -a --no-preserve=ownership /var/lib/kanidm/backups/. ${dir}/kanidm/
      find ${dir}/kanidm -type f -mtime +7 -delete

      # The container leaves POSTGRES_USER unset, so the superuser is postgres.
      docker exec voidauth-voidauth-db-1 sh -c 'pg_dumpall -U "''${POSTGRES_USER:-postgres}"' \
        | zstd -q >${dir}/voidauth/voidauth.sql.zst.tmp
      mv ${dir}/voidauth/voidauth.sql.zst.tmp ${dir}/voidauth/voidauth.sql.zst

      tar --zstd --ignore-failed-read -cf ${dir}/files/state.tar.zst.tmp \
        /srv/mailcow/mailcow.conf \
        /srv/mailcow/docker-compose.override.yml \
        /srv/mailcow/data/conf \
        /srv/kanidm \
        /srv/traefik
      mv ${dir}/files/state.tar.zst.tmp ${dir}/files/state.tar.zst

      chgrp -R nasbackup ${dir}
      chmod -R g+rX,o-rwx ${dir}
    '';
  };

  systemd.timers.starhaven-backup = {
    wantedBy = ["timers.target"];
    timerConfig = {
      OnCalendar = "*-*-* 02:00:00";
      Persistent = true;
      RandomizedDelaySec = "10m";
    };
  };
}
