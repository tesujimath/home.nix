{
  description = "Nix flake for Nix Home Manager config";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    tesujimath-modules = {
      url = "github:tesujimath/home.modules.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    smartly-local = {
      # private repo for running Smartly stack locally
      url = "git+ssh://datacom@datacom.ghe.com/Datacom-Smartly/sandbox-smartly-local.git?ref=nix-module";
      # url = "/users/simon.guest/vc/smartly/sandbox-smartly-local_nix-module";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    agent-sandbox = {
      # nixpkgs not followed, so the sandbox images stay as built and tested there
      url = "github:tesujimath/agent-sandbox.nix";
      # url = "/Users/simon.guest/vc/smartly/agent-sandbox.nix";
    };

    nox = {
      url = "github:madsbv/nix-options-search";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-index-database = {
      url = "github:nix-community/nix-index-database";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    datacom-infra = {
      # private repo for corporate devtools infrastructure
      url = "git+ssh://datacom@datacom.ghe.com/Datacom-Smartly/sandbox-devtools-infra.nix";
    };
  };

  outputs = inputs:
    {
      homeConfigurations =
        let
          configurations = (
            import ./config/default.nix
          );

          extraModules = {
            sjg-datacom-mac = [
              inputs.smartly-local.homeManagerModules.default
              inputs.datacom-infra.homeManagerModules.default
              inputs.datacom-infra.homeManagerModules.tesujimath
              inputs.agent-sandbox.homeManagerModules.default
            ];
          };
        in
        builtins.mapAttrs
          (name: { system
                 , attrs
                 }:
            let
              pkgs = import inputs.nixpkgs
                {
                  inherit system;
                  overlays = [ inputs.tesujimath-modules.overlays.default ];
                  config = {
                    allowUnfreePredicate =
                      let
                        allowedUnfree = [
                          "1password-cli"
                          "claude-code"
                          "cursor"
                          "cursor-cli"
                          "datagrip"
                          "rider"
                          "teams"
                          "vscode"
                          "widevine-cdm" # for playing Spotify in open source browsers
                          "zoom"
                        ];
                      in
                      pkg: builtins.elem (pkgs.lib.getName pkg) allowedUnfree;

                  };
                };
              flakePkgs = {
                nox = inputs.nox.packages.${system}.default;
              };

            in
            inputs.home-manager.lib.homeManagerConfiguration {
              inherit pkgs;
              modules = [
                ./base.nix
                ./modules/local-llms.nix
                inputs.nix-index-database.homeModules.nix-index
                inputs.tesujimath-modules.homeManagerModules.default
                (pkgs.lib.attrsets.recursiveUpdate (attrs pkgs) {
                  home.sessionVariables.HOME_MANAGER_FLAKE_REF_ATTR = "path:$HOME/home.nix#${name}";
                })
              ] ++ (extraModules.${name} or [ ]);
              extraSpecialArgs = {
                inherit flakePkgs;
              };
            })
          configurations;

      # for nix repl
      inherit inputs;
    };
}
