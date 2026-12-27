# >>> mint-catppuccin-theme >>>
export BAT_THEME="Catppuccin Mocha"
export FZF_DEFAULT_OPTS="${FZF_DEFAULT_OPTS:-} --color=bg+:#313244,bg:#1e1e2e,spinner:#f5e0dc,hl:#f38ba8,fg:#cdd6f4,header:#f38ba8,info:#cba6f7,pointer:#f5e0dc,marker:#b4befe,fg+:#cdd6f4,prompt:#cba6f7,hl+:#f38ba8,border:#313244"
export EZA_COLORS="da=38;2;147;153;178:uu=38;2;180;190;254:sn=38;2;166;227;161:sb=38;2;166;227;161"
if command -v starship >/dev/null 2>&1; then
  eval "$(starship init zsh)"
fi
# <<< mint-catppuccin-theme <<<
