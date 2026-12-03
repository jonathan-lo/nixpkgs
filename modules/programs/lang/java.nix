# modules/programs/java [nd]/java.nix
{ inputs, lib, ... }:
{
  flake.modules.homeManager.java =
    { config, pkgs, ... }:
    {

      home = {
        packages =
          with pkgs;
          [
            maven
            jdt-language-server
            ktlint
          ]
          ++ lib.optionals (!pkgs.stdenv.isDarwin) [ kotlin-language-server ];

        sessionPath = lib.mkBefore [
          "/Applications/IntelliJ IDEA.app/Contents/MacOS"
        ];
      };

      programs.java = {
        enable = true;
        package = pkgs.zulu25;
      };

      home.file.".ideavimrc".source =
        config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/.config/nixpkgs/modules/programs/lang/.ideavimrc";
    };
}
