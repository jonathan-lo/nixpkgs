{
  ...
}:
{
  flake-file.inputs = {
    darwin.url = "github:lnl7/nix-darwin/nix-darwin-26.11";
    darwin.inputs.nixpkgs.follows = "nixpkgs";
  };
}
