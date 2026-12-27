{
  pkgs,
  self,
  withSemantic ? true,
  withPdf ? true,
  withScite ? true,
}: {
  pyzotero = pkgs.python3Packages.callPackage ./pyzotero {};
  # nixpkgs marks fastmcp broken with mcp >= 2, so pin mcp_1 for zotero-mcp's
  # python set only. Drop once fastmcp supports mcp 2.
  zotero-mcp = let
    python = pkgs.python3.override {
      self = python;
      packageOverrides = pfinal: pprev: {mcp = pprev.mcp_1;};
    };
  in
    python.pkgs.callPackage ./zotero-mcp {
      pyzotero = pkgs.pyzotero;
      inherit withSemantic withPdf withScite;
    };
  cosmic-applet-db-ice = pkgs.callPackage ./cosmic-applet-db-ice {};
  enterNixHome = pkgs.callPackage ./enterNixHome {
    hmActivation = self.homeConfigurations.ethz.activationPackage;
  };
}
