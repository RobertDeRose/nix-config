# modules/darwin/system.nix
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
  # System keyboard shortcuts carried over from USMBDEROSER: accessibility zoom
  # shortcuts (15-26) and ⌃Space input-source switching (60/61) off.
  symbolicHotKeys = {
    "15" = {
      enabled = false;
    };
    "16" = {
      enabled = false;
    };
    "17" = {
      enabled = false;
    };
    "18" = {
      enabled = false;
    };
    "19" = {
      enabled = false;
    };
    "20" = {
      enabled = false;
    };
    "21" = {
      enabled = false;
    };
    "22" = {
      enabled = false;
    };
    "23" = {
      enabled = false;
    };
    "24" = {
      enabled = false;
    };
    "25" = {
      enabled = false;
    };
    "26" = {
      enabled = false;
    };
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
    "79" = {
      enabled = true;
    };
    "80" = {
      enabled = true;
    };
    "81" = {
      enabled = true;
    };
    "82" = {
      enabled = true;
    };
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

  # Plist XML for one `defaults -dict-add` value.
  plistValue =
    v:
    if builtins.isBool v then
      (if v then "<true/>" else "<false/>")
    else if builtins.isInt v then
      "<integer>${toString v}</integer>"
    else if builtins.isString v then
      "<string>${v}</string>"
    else if builtins.isList v then
      "<array>${lib.concatMapStrings plistValue v}</array>"
    else
      "<dict>${lib.concatStrings (lib.mapAttrsToList (k: x: "<key>${k}</key>${plistValue x}") v)}</dict>";
in
{
  imports = [ ./fonts.nix ];

  # Merge the shortcuts into AppleSymbolicHotKeys entry by entry.
  # CustomUserPreferences would replace the whole dictionary and drop any
  # other shortcut customized in System Settings.
  system.activationScripts.postActivation.text = lib.mkAfter ''
    echo "merging keyboard shortcuts..." >&2
    sudo --user=${username} -- defaults write com.apple.symbolichotkeys AppleSymbolicHotKeys -dict-add ${
      lib.concatStringsSep " " (lib.mapAttrsToList (id: v: "${id} '${plistValue v}'") symbolicHotKeys)
    }
    sudo --user=${username} -- /System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings -u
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
        persistent-apps = [
          "/Applications/ChatGPT.app"
          "/Applications/Ghostty.app"
          "/Applications/Orca.app"
          "/Applications/T3 Code (Nightly).app"
          "/Applications/Muse.app"
          "/Applications/cmux.app"
          "/System/Volumes/Preboot/Cryptexes/App/System/Applications/Safari.app"
          "/System/Applications/Mail.app"
          "/Applications/Microsoft Outlook.app"
          "/Applications/Microsoft Teams.app"
          "/System/Applications/Messages.app"
          "/Applications/Cisco/Cisco Secure Client.app"
          "/System/Applications/Siri AI.app"
          "/System/Applications/System Settings.app"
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
