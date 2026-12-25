if status is-interactive
    abbr -a grub 'LANGUAGE=en_US.UTF-8 LANG=en_US.UTF-8 sudo grub-mkconfig -o /boot/grub/grub.cfg'
    abbr -a lsfg 'LSFGVK_PROFILE="miyu"'
    abbr -a fa fastfetch
    abbr -a reboot 'systemctl reboot'
    abbr -a bwall batch-download-wallpapers
    abbr -a owall organize-wallpapers
    abbr -a pimg 'paste-clipboard-image .'
    abbr -a pclip 'paste-clipboard-image .'
    function 滚
        sysup $argv
    end
    function raw
        command ~/.local/bin/random-anime-wallpaper-mandara $argv
    end
end
