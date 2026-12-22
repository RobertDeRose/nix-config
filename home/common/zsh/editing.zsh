# Restore the shell editing behavior we relied on before nix-darwin.
autoload -Uz select-word-style up-line-or-beginning-search down-line-or-beginning-search
select-word-style bash
zle -N up-line-or-beginning-search
zle -N down-line-or-beginning-search

# The Oh My Zsh sudo plugin supplies the widget; this keeps its
# historical Esc Esc binding without reimplementing the widget.
bindkey "^[[3~" delete-char
[[ -n ${terminfo[kdch1]:-} ]] && bindkey "${terminfo[kdch1]}" delete-char

bindkey '\e\e' sudo-command-line

bindkey "^[[A" up-line-or-beginning-search
bindkey "^[[B" down-line-or-beginning-search
[[ -n ${terminfo[kcuu1]:-} ]] && bindkey "${terminfo[kcuu1]}" up-line-or-beginning-search
[[ -n ${terminfo[kcud1]:-} ]] && bindkey "${terminfo[kcud1]}" down-line-or-beginning-search

# Keep ordinary Tab on the completion widget that preceded Fzf. Its
# integration otherwise wraps every Tab press for the optional `**` trigger.
bindkey '^I' "${fzf_default_completion:-expand-or-complete}"
