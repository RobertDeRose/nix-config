# macOS-only system configuration (Dock, Finder, trackpad, fonts, etc.)
# All options: https://daiderd.com/nix-darwin/manual/index.html#sec-options
{
  config,
  lib,
  pkgs,
  username,
  fullname,
  ...
}:
let
  # Disable accessibility zoom and input-source switching. Keep left/right
  # Spaces navigation and its slow-motion variants enabled.
  symbolicHotKeys =
    lib.genAttrs (map toString (lib.range 15 26)) (_: {
      enabled = false;
    })
    // lib.genAttrs (map toString (lib.range 79 82)) (_: {
      enabled = true;
    })
    // {
      "60" = {
        enabled = false;
        value = {
          type = "standard";
          parameters = [
            32
            49
            262144
          ];
        };
      };
      "61" = {
        value = {
          type = "standard";
          parameters = [
            32
            49
            786432
          ];
        };
        enabled = false;
      };
      # Disable the system double-tap shortcut.
      "164" = {
        enabled = false;
        value = {
          type = "standard";
          parameters = [
            65535
            65535
            0
          ];
        };
      };
      # Keep the Siri shortcut bound to the right Command key.
      "176" = {
        value = {
          type = "SAE1.0";
          parameters = [
            32
            54
            1048592
          ];
        };
        enabled = true;
      };
    };

  shortcutArgs = lib.concatLists (
    lib.mapAttrsToList (id: value: [
      id
      (lib.generators.toPlist { escape = true; } value)
    ]) symbolicHotKeys
  );
in
{
  imports = [ ./fonts.nix ];

  # Merge by ID so shortcuts customized in System Settings survive a switch.
  system.activationScripts.postActivation.text = lib.mkAfter ''
    echo "merging keyboard shortcuts..." >&2
    sudo --user=${lib.escapeShellArg username} -- defaults write com.apple.symbolichotkeys AppleSymbolicHotKeys -dict-add ${lib.escapeShellArgs shortcutArgs}
    sudo --user=${lib.escapeShellArg username} -- /System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings -u
  '';

  # Declare the primary user — nix-darwin needs this for system features,
  # and home-manager reads users.users.<name>.home for homeDirectory.
  system.primaryUser = username;
  users.users.${username} = {
    home = "/Users/${username}";
    description = fullname;
  };

  documentation = {
    enable = false;
    doc.enable = false;
    info.enable = false;
    man.enable = true;
  };

  environment.shells = [ pkgs.zsh ];

  # Home Manager/Oh My Zsh owns completion and the prompt. Do not initialize
  # those systems again in nix-darwin's global /etc/zshrc.
  programs.zsh = {
    enable = true;
    enableGlobalCompInit = false;
    enableBashCompletion = false;
    promptInit = "";
  };

  # TouchID / WatchID for sudo
  security.pam.services.sudo_local = {
    reattach = true;
    touchIdAuth = true;
    watchIdAuth = true;
  };

  system = {
    defaults = {
      controlcenter.BatteryShowPercentage = true;

      CustomUserPreferences = {
        NSGlobalDomain.WebKitDeveloperExtras = true;
        "com.apple.desktopservices" = {
          DSDontWriteNetworkStores = true;
          DSDontWriteUSBStores = true;
        };
        "com.apple.AdLib".allowApplePersonalizedAdvertising = false;
        "com.apple.ImageCapture".disableHotPlug = true;

        # Rectangle: hidden menu-bar icon, launch at login, alternate default
        # shortcuts plus custom ones (⌃⇧←/→ fourths, ⌃⌥⇧←/→ two-thirds,
        # ⌃⇧↑ center half, ⌃⌥B/Z todo mode; thirds unbound).
        "com.knollsoft.Rectangle" = {
          hideMenubarIcon = true;
          launchOnLogin = true;
          alternateDefaultShortcuts = true;
          allowAnyShortcut = true;
          moveCursorAcrossDisplays = 1;
          subsequentExecutionMode = 1;
          firstFourth = {
            keyCode = 123;
            modifierFlags = 393216;
          };
          lastFourth = {
            keyCode = 124;
            modifierFlags = 393216;
          };
          firstTwoThirds = {
            keyCode = 123;
            modifierFlags = 917504;
          };
          lastTwoThirds = {
            keyCode = 124;
            modifierFlags = 917504;
          };
          centerHalf = {
            keyCode = 126;
            modifierFlags = 393216;
          };
          firstThird = { };
          lastThird = { };
          toggleTodo = {
            keyCode = 11;
            modifierFlags = 786432;
          };
          reflowTodo = {
            keyCode = 45;
            modifierFlags = 786432;
          };
        };

      };

      dock = {
        autohide = true;
        expose-group-apps = true;
        minimize-to-application = true;
        show-recents = false;
        showDesktopGestureEnabled = true;
        # Hot Corners
        wvous-bl-corner = 4; # Desktop
        wvous-br-corner = 6; # Disable Screen Saver
        wvous-tl-corner = 10; # Put Display to Sleep
        wvous-tr-corner = 14; # Quick Note
        tilesize = 65;
        # Ordered groups, so that a profile can place its apps between them.
        persistent-apps = lib.mkMerge [
          [
            "/Applications/ChatGPT.app"
            "/Applications/Ghostty.app"
            "/Applications/Orca.app"
            "/Applications/T3 Code (Nightly).app"
            "/Applications/Muse.app"
            "/Applications/cmux.app"
            "/System/Volumes/Preboot/Cryptexes/App/System/Applications/Safari.app"
            "/System/Applications/Mail.app"
          ]
          (lib.mkOrder 1200 [ "/System/Applications/Messages.app" ])
          (lib.mkOrder 1400 [
            "/System/Applications/Siri AI.app"
            "/System/Applications/System Settings.app"
          ])
        ];
        persistent-others = [
          {
            folder = {
              path = "${config.users.users.${username}.home}/Downloads";
              arrangement = "date-added";
            };
          }
          { folder.path = "/Applications"; }
        ];
      };

      finder = {
        _FXEnableColumnAutoSizing = true;
        _FXShowPosixPathInTitle = true;
        _FXSortFoldersFirst = true;
        _FXSortFoldersFirstOnDesktop = true;
        # Finder reads this before the global value below, so it hides hidden
        # files while open and save dialogs show them.
        AppleShowAllFiles = false;
        FXDefaultSearchScope = "SCcf";
        FXEnableExtensionChangeWarning = false;
        FXPreferredViewStyle = "Nlsv";
        FXRemoveOldTrashItems = true;
        NewWindowTarget = "Home";
        ShowMountedServersOnDesktop = true;
        ShowPathbar = true;
        ShowStatusBar = true;
      };

      trackpad = {
        Clicking = true;
        Dragging = true;
        TrackpadRightClick = true;
        TrackpadThreeFingerDrag = true;
      };

      NSGlobalDomain = {
        AppleInterfaceStyleSwitchesAutomatically = true; # light/dark follows time of day
        "com.apple.keyboard.fnState" = true;
        "com.apple.mouse.tapBehavior" = 1;
        "com.apple.sound.beep.feedback" = 0;
        "com.apple.swipescrolldirection" = false;
        AppleKeyboardUIMode = 2;
        AppleShowAllExtensions = true;
        AppleShowAllFiles = true;
        NSAutomaticCapitalizationEnabled = false;
        NSDocumentSaveNewDocumentsToCloud = false;
        NSNavPanelExpandedStateForSaveMode = true;
        NSNavPanelExpandedStateForSaveMode2 = true;
        NSTextShowsControlCharacters = true;
        NSWindowShouldDragOnGesture = true;
        PMPrintingExpandedStateForPrint = true;
        PMPrintingExpandedStateForPrint2 = true;
      };

      screencapture = {
        show-thumbnail = true;
        target = "clipboard";
        type = "png";
      };

      loginwindow.GuestEnabled = false;
    };

    keyboard = {
      enableKeyMapping = true;
      remapCapsLockToEscape = true;
    };

    stateVersion = 6;
  };

  time.timeZone = "America/New_York";
}
