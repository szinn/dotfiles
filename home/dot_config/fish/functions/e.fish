function e --description 'emacsclient -nw, silently starting the Emacs daemon if needed'
    if not emacsclient --eval t >/dev/null 2>&1
        emacs --daemon >/dev/null 2>&1
    end
    # Allow frame to close if argv file buffer deleted
    # emacsclient -nw $argv
    # No args, or flags like -c / +LINE: plain emacsclient
    if test (count $argv) -eq 0; or string match -qr -- '^[-+]' $argv
        emacsclient -nw $argv
        return
    end
    # Open paths via find-file so the frame isn't tied to (and killed with) the buffer
    set -l forms
    for f in $argv
        set -l p (string replace -a '\\' '\\\\' -- (path resolve -- $f) | string replace -a '"' '\\"')
        set -a forms "(find-file \"$p\")"
    end
    emacsclient -nw -e "(progn $forms)"
end
