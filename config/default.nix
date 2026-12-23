let
  stateVersion = "21.11";

  mapEnabled = (enable: names: builtins.listToAttrs (map (name: { inherit name; value = { inherit enable; }; }) names));
  enable = mapEnabled true;
  disable = mapEnabled false;

  commonModules = enable [
    "bash"
    "babashka"
    "carapace"
    "emacs"
    "fish"
    "fonts"
    "git"
    "helix"
    "mitmproxy"
    "yazi"
    "zathura"
  ];

  allLanguages = enable [
    "bash"
    "beancount"
    "bicep"
    "c"
    "clojure"
    "csharp"
    "dockerfile"
    "fennel"
    "fish"
    "fsharp"
    "go"
    "jinja"
    "json"
    "jsonnet"
    "markdown"
    "nix"
    "python"
    "rust"
    "terraform"
    "toml"
    "typescript"
    "typst"
    "yaml"
  ];

  commonLanguages = allLanguages // disable [ ];

  fish-functions = {
    linux = {
      # add all ssh identities
      ssh-add-all.body = ''ssh-add ~/.ssh/(ls  ~/.ssh | grep '^id_[a-z0-9-]*$')'';
    };

    eri = {
      mosh-eri.body = "mosh --server=/home/agresearch.co.nz/guestsi/.nix-profile/bin/mosh-server $argv";
      #
      # AgR eRI
      # ssh via OpenStack CoreOS
      ssh-os-core.body = ''openstack server ssh --private $argv[1] -- -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -l core $argv[2..]'';

      ssh-os-rocky.body = ''openstack server ssh --private $argv[1] -- -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -l cloud-user $argv[2..]'';

      # ssh natively CoreOS
      ssh-core.body = ''ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -l core $argv'';

      # ssh natively Rocky Linux
      ssh-rocky.body = ''ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -l cloud-user $argv'';
    };

    slurm = {
      squeue-me = {
        body = "squeue --me -o '%.10A %.40j %.4t %.20S %.11M %.11L %.5m %.3c %.12B'";
      };
      squeue-all = {
        body = "squeue -o '%.10A %.25u %.40j %.4t %.20S %.11M %.11L %.5m %.3c %.12B'";
      };
      sacct-json = {
        body = "SLURM_TIME_FORMAT='%Y-%m-%dT%H:%M:%S' sacct --json $argv";
      };
    };
  };

  # any profile which uses mosh with kerberos will need this:
  moshWithKerberos = pkgs: (pkgs.mosh.override {
    openssh = pkgs.opensshWithKerberos;
  }).overrideAttrs (attrs: {
    # The locale setting is for glibc 2.27 compatability, as per this:
    # https://github.com/NixOS/nixpkgs/issues/38991
    postFixup = ''
      for prog in mosh-client mosh-server; do
        wrapProgram $out/bin/''$prog --set LOCALE_ARCHIVE_2_27 "${pkgs.glibcLocales}/lib/locale/locale-archive"
      done
    '';
  });

  wezterm_stable = pkgs: pkgs.callPackage ../modules/wezterm/packages/20240203-110809-5046fc22.nix { };
in
{
  # starter profile for third parties,
  # use the real profiles below for ideas on what to tweak
  minimal =
    let
      username = "CHANGEME";
      homeDirectory = /home/CHANGEME;
      email = "CHANGEME@CHANGEME";
      fullName = "CHANGEME";
    in
    {
      system = "x86_64-linux";
      attrs = pkgs: {
        tesujimath = pkgs.lib.attrsets.recursiveUpdate
          (commonModules // (disable [
            # list of module names (strings) of what you don't want from common modules
          ]) // (enable [
            # list of module names (strings) of what extra modules you want beyond common
          ]))
          {
            user = {
              inherit email;
              inherit fullName;
            };

            languages = commonLanguages;
          };

        home = {
          inherit stateVersion;
          inherit username;
          inherit homeDirectory;

          packages = with pkgs; [
            # recently Kerberos was removed from the default openssh package
            # would be better configured via programs.ssh
            opensshWithKerberos
            (moshWithKerberos pkgs)

            # any extra packages you want
          ];
        };
      };
    };

  agr =
    let
      username = "guestsi";
      homeDirectory = /home/guestsi;
      email = "simon.guest@agresearch.co.nz";
      fullName = "Simon Guest";
    in
    {
      system = "x86_64-linux";
      attrs = pkgs: {
        tesujimath = pkgs.lib.attrsets.recursiveUpdate
          (commonModules // (enable [
            "web-browser"
            "wezterm"
          ]))
          {
            user = {
              inherit email;
              inherit fullName;
            };

            defaultShell = "fish";
            defaultShellPath = "${pkgs.fish}/bin/fish";
            defaultEditor = "hx";

            languages = commonLanguages;

            bash.profile.reuse-ssh-agent = true;

            web-browser.wsl.use-native-windows = true;
          };

        home = {
          inherit stateVersion;
          inherit username;
          inherit homeDirectory;

          file = {
            ".ssh/config".source = ./dotfiles.agr/ssh_config;
          };

          sessionVariables = {
            # in this profile I run a Windows terminal, so copy/paste must use terminal
            FX_NO_MOUSE = "true";
          };

          packages = with pkgs; [
            # recently Kerberos was removed from the default openssh package
            # would be better configured via programs.ssh
            opensshWithKerberos
            (moshWithKerberos pkgs)
          ];
        };

        programs.fish.functions = fish-functions.linux // fish-functions.eri;

        # wezterm version needs to match what I have installed in Windows, which is latest stable
        programs.wezterm.package = wezterm_stable pkgs;
      };
    };

  agr-hpc =
    let
      username = "guestsi";
      homeDirectory = /home/guestsi;
      email = "simon.guest@agresearch.co.nz";
      fullName = "Simon Guest";
    in
    {
      system = "x86_64-linux";
      attrs = pkgs: {
        tesujimath = pkgs.lib.attrsets.recursiveUpdate
          (commonModules // (disable [
            # use system git on legacy HPC to avoid ssh cert problem:
            # inscrutable$ git fetch --all
            # Fetching origin
            # fatal: unable to access 'https://github.com/tesujimath/emacs.d.git/': OpenSSL/3.0.13: error:16000069:STORE routines::unregistered scheme
            # error: could not fetch origin
            "git"
          ]))
          {
            user = {
              inherit email;
              inherit fullName;
            };

            defaultShell = "fish";
            defaultShellPath = "${pkgs.fish}/bin/fish";
            defaultEditor = "hx";

            languages = commonLanguages;

            bash.profile = {
              reuse-ssh-agent = true;
              conda-root = "/stash/miniconda3";
            };
          };
        home = {
          inherit stateVersion;
          inherit username;
          inherit homeDirectory;
          packages = with pkgs; [
            # recently Kerberos was removed from the default openssh package
            # would be better configured via programs.ssh
            opensshWithKerberos
            (moshWithKerberos pkgs)
          ];
          sessionVariables = {
            GIT_SSH = "/usr/bin/ssh";
          };
        };
      };
    };

  agr-eri =
    let
      username = "guestsi@agresearch.co.nz";
      homeDirectory = /home/agresearch.co.nz/guestsi;
      email = "simon.guest@agresearch.co.nz";
      fullName = "Simon Guest";
    in
    {
      system = "x86_64-linux";
      attrs = pkgs: {
        tesujimath = pkgs.lib.attrsets.recursiveUpdate
          (commonModules // (enable [
            "wezterm"
          ]) // (disable [
            # also use system git on eRI to avoid ssh cert problem as on legacy HPC
            "git"
          ]))
          {
            user = {
              inherit email;
              inherit fullName;
            };

            defaultShell = "fish";
            defaultShellPath = "${pkgs.fish}/bin/fish";
            defaultEditor = "hx";

            languages = commonLanguages;

            bash.profile = {
              reuse-ssh-agent = true;
              conda-root = "/agr/persist/apps/eri_rocky8/software/Miniforge3/24.9.0-0";
              extra = ''
                # work-around for ssh-add: No user found with uid:
                export LD_PRELOAD=/usr/lib64/libnss_sss.so.2
              '';
            };
          };

        home = {
          inherit stateVersion;
          inherit username;
          inherit homeDirectory;
          packages = [
            # don't use Nix ssh, but we need mosh for mosh-server
            (moshWithKerberos pkgs)
          ];
          sessionVariables = { };
        };

        programs.fish.functions = fish-functions.linux // fish-functions.slurm;

        # wezterm version needs to match what I have installed in Windows, which is latest stable
        programs.wezterm.package = wezterm_stable pkgs;
      };
    };

  sjg-nixos =
    let
      username = "sjg";
      homeDirectory = /home/sjg;
      email = "simon.guest@tesujimath.org";
      fullName = "Simon Guest";
    in
    {
      system = "x86_64-linux";
      attrs = pkgs: {
        tesujimath = pkgs.lib.attrsets.recursiveUpdate
          (commonModules // (enable [
            "syncthing"
            "web-browser"
            "xmonad-desktop"
          ]))
          {
            user = {
              inherit email;
              inherit fullName;
            };

            defaultShell = "fish";
            defaultShellPath = "${pkgs.fish}/bin/fish";
            defaultEditor = "hx";

            languages = commonLanguages;
          };

        home = {
          inherit stateVersion;
          inherit username;
          inherit homeDirectory;

          file = {
            ".env.sh".source = ./dotfiles.sjg-nixos/env.sh;
            ".ssh/config".source = ./dotfiles.sjg-nixos/ssh_config;
          };
          packages = with pkgs;
            [
              _1password-cli
              audacious
              # bind
              calibre
              freerdp
              gimp
              git-crypt
              git-imerge
              ijq
              jo
              nodejs
              python3
              speedcrunch
              # stow # was for install-dotfiles
              unison
              vscode
              yarn
              zoom-us
            ];
        };
      };
    };

  sjg-macos =
    let
      username = "sjg";
      homeDirectory = /Users/sjg;
      email = "simon.guest@tesujimath.org";
      fullName = "Simon Guest";
    in
    {
      system = "aarch64-darwin";
      attrs = pkgs: {
        # enable copying macOS applications to the user environment (works with Spotlight)
        targets.darwin.copyApps.enable = true;
        targets.darwin.linkApps.enable = false;

        tesujimath = pkgs.lib.attrsets.recursiveUpdate
          (enable [
            "bash"
            "babashka"
            "carapace"
            "emacs"
            "fish"
            "fonts"
            "git"
            "spacehammer"
            "helix"
            "homebrew"
            "mitmproxy"
            "syncthing"
            "tmux"
            "web-browser"
            "wezterm"
            "yazi"
            "zsh"

            # not these GUI apps and things we don't need on Mac:
            # "zathura"
          ])
          {
            user = {
              inherit email;
              inherit fullName;
            };

            defaultShell = "fish";
            defaultShellPath = "${pkgs.fish}/bin/fish";
            defaultEditor = "emacsclient";

            languages = commonLanguages;

            agents = {
              skills.enable = true;
              claude.enable = true;
              # goose.enable = true;
              # oh-my-pi.enable = true;
            };
          };

        home = {
          inherit stateVersion;
          inherit username;
          inherit homeDirectory;

          sessionVariables = {
            CLAUDE_CODE_OAUTH_TOKEN = "$(security find-generic-password -a tesujimath -s claude-code-oauth-token -w 2>/dev/null)";
          };

          packages = with pkgs;
            [
              # _1password-cli
              # calibre
              # git-crypt
              # git-imerge
              # ijq
              # jo
              jetbrains.datagrip
              jetbrains.rider
              # speedcrunch
              teams
              # unison
              zoom-us
            ];
        };
      };
    };

  sjg-datacom-mac =
    let
      username = "simon.guest";
      homeDirectory = /Users/simon.guest;
      email = "simon.guest@datacom.com";
      fullName = "Simon Guest";
    in
    {
      system = "aarch64-darwin";
      attrs = pkgs: {
        # enable copying macOS applications to the user environment (works with Spotlight)
        targets.darwin.copyApps.enable = true;
        targets.darwin.linkApps.enable = false;

        tesujimath = pkgs.lib.attrsets.recursiveUpdate
          (enable [
            "bash"
            "babashka"
            "carapace"
            "emacs"
            "fish"
            "fonts"
            "git"
            "github"
            "helix"
            "homebrew"
            "mitmproxy"
            "spacehammer"
            "tmux"
            "vmware-fusion-support"
            "wezterm"
            "yazi"
            "zsh"
          ])
          {
            user = {
              inherit email;
              inherit fullName;
            };

            defaultShell = "fish";
            defaultShellPath = "${pkgs.fish}/bin/fish";
            defaultEditor = "emacsclient";

            languages = commonLanguages // enable [ "bicep" ];

            notion.cli.enable = true;

            agents = {
              skills = {
                enable = true;

                sources = {
                  smartly-skills = {
                    src = builtins.fetchGit {
                      url = "datacom@datacom.ghe.com:Datacom-Smartly/Skills.git";
                      rev = "02355fd8288ccb2e9cdd3f341d78aebecd6a4e48";
                    };
                    skills = {
                      direnv = "direnv";
                      write-good-comments = "write-good-comments";
                    };
                  };
                };
              };
              agent-shell-support.enable = true;
              claude.enable = true;
              codex.enable = true;
              crit.enable = true;
              cursor.enable = true;
              dirge.enable = true;
              pi.enable = true;
              # goose.enable = true; # I'm not a fan of its reliance on MCP
              # oh-my-pi.enable = true; # builds really slowly:
            };

            azure-cli.enable = true;

            docker.enable = true;

            sql = {
              enable = true;
              dbeaver.enable = true;
            };

          };

        smartly-local.enable = true;

        datacom = {
          dev-vpn.enable = true;

          modelhub = {
            enable = false; # switched off for the Christmas break; see local-llms.omlx
            codex.enable = true;
            dirge.enable = true;
            pi.enable = true;
            # goose.enable = true;
          };
        };

        local-llms.omlx = {
          codex.enable = true;
          dirge.enable = true;
          pi.enable = true;
        };

        home = {
          inherit stateVersion;
          inherit username;
          inherit homeDirectory;

          packages = with pkgs;
            [
              handy
            ];

          # oMLX installed by hand 😢 but we need ths path
          sessionPath = [ "$HOME/.omlx/bin" ];

          sessionVariables = {
            # override whatever Kandji Passport may have set with a @datacom.com suffix
            USER = username;

            MODELHUB_QWEN_APIKEY = "$(security find-internet-password -a local-qwen -D apikey -s modelhub -w 2>/dev/null)";
            MODELHUB_AWS_BEDROCK_APIKEY = "$(security find-internet-password -a aws-bedrock -D apikey -s modelhub -w 2>/dev/null)";
            LOCALHOST_OMLX_APIKEY = "$(security find-internet-password -a local -D apikey -s LOCALHOST_OMLX_APIKEY -w 2>/dev/null)";
            TF_VAR_state_passphrase = "$(security find-internet-password -a local -D password -s TF_VAR_state_passphrase -w 2>/dev/null)";
          };
        };

        programs.fish.functions = {
          home-manager-switch-with-local-tesujimath-and-datacom-infra.body = ''
            home-manager-switch \
              --override-input tesujimath-modules (string replace -r '/home\.nix.*' /home.modules.nix $HOME_MANAGER_FLAKE_REF_ATTR) \
              --override-input datacom-infra (string replace -r '/home\.nix.*' /vc/smartly/sandbox-devtools-infra.nix $HOME_MANAGER_FLAKE_REF_ATTR) \
              $argv
          '';
        };
      };
    };
}
