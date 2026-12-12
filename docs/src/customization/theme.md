# Theme Consistency

The [Ayu Mirage](https://github.com/ayu-theme) color palette is used across all
configured editors and terminals. The prompts use their own palettes.

## Where Ayu Mirage Is Applied

| Tool | Config File | Theme Setting |
|------|------------|---------------|
| Ghostty | `home/darwin/ghostty.nix` | `theme = "Ayu Mirage"` |
| Helix | `home/common/helix.nix` | `theme = "ayu_mirage"` |
| Zed | `home/darwin/zed.nix` | `theme.dark = "Ayu Mirage"` |
| bat | via shell alias | Inherits terminal colors |

## Fonts

Font configuration lives in `modules/darwin/fonts.nix` (Linux
servers are headless and do not use GUI fonts):

- **DejaVu SansM Nerd Font** -- Ghostty terminal
- **MesloLGS Nerd Font** -- Zed editor
- **Fira Code Nerd Font** -- available as alternative
- **Symbols Only Nerd Font** -- fallback for Nerd Font glyphs

## Changing the Theme

To switch to a different color scheme:

1. Update `home/darwin/ghostty.nix` -- change `theme`
2. Update `home/common/helix.nix` -- change `theme`
3. Update `home/darwin/zed.nix` -- change the theme names in `userSettings.theme`

Then apply with `mise run nix:switch`.

Zsh prompt colors live in `home/common/shell.nix`. Home Manager builds
`~/.config/starship.toml` from `dotfiles/starship/maison.toml`. Keep that
file out of Maison’s active dotfile mapping. See
[Shell and Prompt](./shell-and-prompt.md#prompt) to opt in from Bash.
