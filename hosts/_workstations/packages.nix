{
  pkgs,
  pkgs-unstable,
  ...
}: let
  python-packages = ps:
    with ps; [
      pandas
      numpy
      opencv4
      ipython
      uv
      pyserial
    ];
in {
  # Zotero bundles Firefox ESR 140 (EOL 2026-10-13); drop once Zotero moves to ESR 153
  nixpkgs.config.permittedInsecurePackages = ["firefox-esr-140-bin-unwrapped-140.17.0esr"];

  environment.systemPackages = with pkgs; [
    # communication
    pkgs.signal-desktop
    zapzap # whatsapp
    slack
    mattermost-desktop
    element-desktop
    discord
    zoom-us
    teams-for-linux

    # storage
    nextcloud-client

    # office
    libreoffice
    onlyoffice-desktopeditors
    thunderbird
    obsidian
    zotero
    typst
    evince # GNOME's document viewer
    firefox

    planify

    # Security
    yubioath-flutter
    yubikey-manager
    age-plugin-yubikey
    bitwarden-desktop
    rbw
    pinentry-gnome3

    # media
    spotify
    vlc
    gimp

    # Audio drivers
    sof-firmware
    alsa-utils

    # dev
    nixd
    alejandra
    vscode
    gnumake
    python3
    (python3.withPackages python-packages)
    nodejs
    gcc
    gdb
    cargo
    rustc
    rust-analyzer
    clippy
    nil
    zed-editor

    claude-code
    claude-desktop
    herdr
    herdr-desktop
    # SSH logins from the Herdr mobile app need hc on PATH.
    herdr-core

    gh
    glab

    # util
    bash
    bat # cat
    eza # ls
    wget
    plocate # locate file in filesystem
    lsof
    zoxide # Fast cd command that learns your habits
    nautilus # File manager for GNOME
    tldr # community man pages
    usbutils
    pciutils
    gnome-calculator
    drawio
    gparted
    wofi-emoji
    mosh
  ];
}
