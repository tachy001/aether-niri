# Mandara + Niri 终端美化环境配置（深色动态粉彩 ANSI 配色 + 实用命令包装）
if status is-interactive
    set -g fish_greeting ""
    set -g fish_color_normal normal
    set -g fish_color_command brblue
    set -g fish_color_param brcyan
    set -g fish_color_quote brgreen
    set -g fish_color_redirection brmagenta
    set -g fish_color_error brred
    set -g fish_color_comment brblack
    set -g fish_color_autosuggestion brblack

    fish_add_path -g "$HOME/.local/bin"

    if command -q starship
        starship init fish | source
    end
    if command -q zoxide
        zoxide init fish --cmd cd | source
    end
    if command -q yazi
        function y
            set -l tmp (mktemp -t "yazi-cwd.XXXXXX")
            yazi $argv --cwd-file="$tmp"
            if read -z cwd < "$tmp"; and test -n "$cwd"; and test "$cwd" != "$PWD"
                builtin cd -- "$cwd"
            end
            rm -f -- "$tmp"
        end
    end
    if command -q bat
        function cat --wraps bat
            command bat --theme="base16" $argv
        end
    end
    if command -q eza
        function ls --wraps eza
            command eza --icons=auto $argv
        end
        function lt --wraps eza
            command eza --icons=auto --tree $argv
        end
        function la --wraps eza
            command eza -la --icons=auto $argv
        end
    end
end
