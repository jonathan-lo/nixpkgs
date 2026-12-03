{ inputs, ... }:
let
  # Apps where modifier remaps should NOT apply. Terminals need raw Ctrl for
  # SIGINT / readline, and raw Alt as Meta for word-jumps/tmux/emacs.
  # JetBrains IDEs ship a deep Ctrl-based keymap (Ctrl+Shift+A actions,
  # debugger, etc.) that should stay intact. Extend by adding bundle
  # identifier regexes.
  terminalBundleIds = [
    "^com\\.mitchellh\\.ghostty$"
    "^com\\.googlecode\\.iterm2$"
  ];

  excludedBundleIds = terminalBundleIds ++ [
    "^com\\.jetbrains\\."
  ];

  excludeAppsCondition = [
    {
      type = "frontmost_application_unless";
      bundle_identifiers = excludedBundleIds;
    }
  ];

  terminalOnlyCondition = [
    {
      type = "frontmost_application_if";
      bundle_identifiers = terminalBundleIds;
    }
  ];

  # `mandatory: [fromMod]` with `optional: [any]` carries through additional
  # modifiers (e.g. Shift), so Ctrl+Shift+T → Cmd+Shift+T from one manipulator.
  mkSwap =
    {
      fromMod,
      toMod,
      key,
      conditions ? null,
    }:
    let
      base = {
        type = "basic";
        from = {
          key_code = key;
          modifiers = {
            mandatory = [ fromMod ];
            optional = [ "any" ];
          };
        };
        to = [
          {
            key_code = key;
            modifiers = [ toMod ];
          }
        ];
      };
    in
    if conditions == null then base else base // { inherit conditions; };

  # Ctrl→Cmd for clipboard / editing / app shortcuts. Excluded in apps that
  # depend on raw Ctrl (terminals for SIGINT/readline, JetBrains IDEs for
  # their Ctrl-based keymap).
  ctrlRemappedKeys = [
    "a"
    "b"
    "c"
    "d"
    "e"
    "f"
    "g"
    "h"
    "i"
    "j"
    "k"
    "l"
    "m"
    "n"
    "o"
    "p"
    "q"
    "r"
    "s"
    "t"
    "u"
    "v"
    "w"
    "x"
    "y"
    "z"
  ];

  ctrlToCmdManipulators = map (
    key:
    mkSwap {
      fromMod = "left_control";
      toMod = "left_command";
      inherit key;
      conditions = excludeAppsCondition;
    }
  ) ctrlRemappedKeys;

  # Ctrl+Shift+{C,V,X} → Cmd+{C,V,X} inside terminals only. Matches the
  # GNOME/KDE convention where raw Ctrl+C stays as SIGINT.
  terminalCopyPasteManipulators =
    map
      (key: {
        type = "basic";
        from = {
          key_code = key;
          modifiers.mandatory = [
            "left_control"
            "left_shift"
          ];
        };
        to = [
          {
            key_code = key;
            modifiers = [ "left_command" ];
          }
        ];
        conditions = terminalOnlyCondition;
      })
      [
        "c"
        "v"
        "x"
      ];

  # Match every keyboard that isn't the laptop's built-in one. Covers any
  # external keyboard without enumerating vendor/product IDs.
  externalKeyboardCondition = [
    {
      type = "device_unless";
      identifiers = [ { is_built_in_keyboard = true; } ];
    }
  ];

  intellijCondition = type: [
    {
      inherit type;
      bundle_identifiers = [ "^com\\.jetbrains\\.intellij$" ];
    }
  ];

  mkModSwap = from: to: {
    type = "basic";
    from = {
      key_code = from;
      modifiers.optional = [ "any" ];
    };
    to = [ { key_code = to; } ];
    conditions = externalKeyboardCondition ++ intellijCondition "frontmost_application_unless";
  };

  optCmdSwapManipulators = [
    (mkModSwap "left_option" "left_command")
    (mkModSwap "left_command" "left_option")
    (mkModSwap "right_option" "right_command")
    (mkModSwap "right_command" "right_option")
  ];

  # Keep the macOS app switch shortcut when IntelliJ gets unswapped modifiers.
  intellijAppSwitchManipulators =
    map
      (
        side:
        mkSwap {
          fromMod = "${side}_option";
          toMod = "${side}_command";
          key = "tab";
          conditions = externalKeyboardCondition ++ intellijCondition "frontmost_application_if";
        }
      )
      [
        "left"
        "right"
      ];

  karabinerConfig = {
    global = {
      check_for_updates_on_startup = true;
      show_in_menu_bar = true;
      show_profile_name_in_menu_bar = false;
    };
    profiles = [
      {
        name = "Default";
        selected = true;
        complex_modifications = {
          parameters = {
            "basic.simultaneous_threshold_milliseconds" = 50;
            "basic.to_delayed_action_delay_milliseconds" = 500;
            "basic.to_if_alone_timeout_milliseconds" = 1000;
            "basic.to_if_held_down_threshold_milliseconds" = 500;
          };
          rules = [
            {
              description = "Keep Alt+Tab in IntelliJ on external keyboards";
              manipulators = intellijAppSwitchManipulators;
            }
            {
              description = "Swap Option ↔ Command on external keyboards";
              manipulators = optCmdSwapManipulators;
            }
            {
              description = "Linux-style Ctrl shortcuts (Ctrl→Cmd outside terminals)";
              manipulators = ctrlToCmdManipulators;
            }
            {
              description = "Linux-style copy/paste/cut in terminals (Ctrl+Shift+C/V/X → Cmd+C/V/X)";
              manipulators = terminalCopyPasteManipulators;
            }
          ];
        };
        virtual_hid_keyboard = {
          keyboard_type_v2 = "ansi";
        };
      }
    ];
  };
in
{
  flake.modules.darwin.karabiner = {
    homebrew.casks = [ "karabiner-elements" ];

    home-manager.sharedModules = [
      inputs.self.modules.homeManager.karabiner
    ];
  };

  flake.modules.homeManager.karabiner =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      defaults = pkgs.writeText "karabiner-defaults.json" (builtins.toJSON karabinerConfig);
      installConfig = pkgs.writeShellScript "install-karabiner-config" ''
        set -eu
        umask 077
        configDir=$1
        stateDir=$2
        live="$configDir/karabiner.json"
        state="$stateDir/last-applied.json"
        defaults=${defaults}

        if [[ -L "$live" || ( -e "$live" && ! -f "$live" ) ]]; then
          echo "karabiner: skipping unexpected config file: $live" >&2
          exit 0
        fi

        copyAtomically() (
          set -e
          tmp=$(mktemp "$2.tmp.XXXXXXXX")
          trap 'rm -f "$tmp"' EXIT
          install -m 600 "$1" "$tmp"
          mv -f "$tmp" "$2"
        )

        mkdir -p "$configDir" "$stateDir"
        if [[ ! -e "$live" ]]; then
          copyAtomically "$defaults" "$live"
        elif [[ -f "$state" ]] && ! cmp -s "$defaults" "$state" && ! cmp -s "$defaults" "$live"; then
          backup=$(mktemp "$stateDir/karabiner.previous.XXXXXXXX")
          install -m 600 "$live" "$backup"
          echo "karabiner: backed up previous config to $backup"
          copyAtomically "$defaults" "$live"
        fi
        if ! cmp -s "$defaults" "$state"; then
          copyAtomically "$defaults" "$state"
        fi
      '';
    in
    {
      # Run after Home Manager removes the old config symlink. Keep app edits
      # on unchanged rebuilds; when the Nix config changes, back them up first.
      home.activation.installKarabinerConfig = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
        run ${installConfig} ${lib.escapeShellArg "${config.xdg.configHome}/karabiner"} ${lib.escapeShellArg "${config.xdg.stateHome}/karabiner"}
      '';
    };
}
