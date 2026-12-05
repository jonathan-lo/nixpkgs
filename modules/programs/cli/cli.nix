{ inputs, ... }:
let
  systemPackages =
    { pkgs, ... }:
    {
      environment.systemPackages = with pkgs; [
        # base cli
        coreutils
        findutils
        unixtools.net-tools

        # utils
        dust
        fd
        gnumake
        mktemp
        fastfetch
        unstable.nixoscope
        tree
        zip

        # database cli
        postgresql
      ];
    };
in
{
  flake.modules.nixos.cli = systemPackages;
  flake.modules.darwin.cli = systemPackages;

  flake.modules.homeManager.cli =
    { pkgs, ... }:
    {
      home = {
        packages = with pkgs; [
          devenv
          imagemagick
          jq
          just
          nixfmt
          step-cli
          tcpdump
          yq-go
        ];
      };
    };
}
