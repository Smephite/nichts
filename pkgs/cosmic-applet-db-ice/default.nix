{
  lib,
  rustPlatform,
  fetchFromGitHub,
  libcosmicAppHook,
}:
rustPlatform.buildRustPackage {
  pname = "cosmic-applet-db-ice";
  version = "0.1.0-unstable-2026-08-14";

  src = fetchFromGitHub {
    owner = "Smephite";
    repo = "cosmic-applet-db-ice";
    rev = "1286adcf0513fcb89672e384b59d77134922d23b";
    hash = "sha256-wgVi0Mxo/+aodciJ2v3bsHKkhpGI741SlktY8G3mEUQ=";
  };

  cargoHash = "sha256-fkrrO6O7J+xcU0xbZPKwbBPFWNYSU6rr/G+FnywfL+o=";

  # Adds the runtime library path (wayland, xkbcommon, vulkan, EGL) that
  # libcosmic dlopens. Without it the binary only works inside a dev shell.
  nativeBuildInputs = [libcosmicAppHook];

  postInstall = ''
    install -Dm644 data/dev.smephite.CosmicAppletDbIce.desktop \
      $out/share/applications/dev.smephite.CosmicAppletDbIce.desktop
  '';

  meta = {
    description = "COSMIC panel applet showing ICE train speed, trip info and connectivity";
    homepage = "https://github.com/Smephite/cosmic-applet-db-ice";
    license = lib.licenses.mit;
    platforms = lib.platforms.linux;
    mainProgram = "cosmic-applet-db-ice";
  };
}
