function update-emacs --description="Update emacs"
    # Stop a running daemon first so it isn't holding old package code. This
    # also disconnects every emacsclient frame. If any file-visiting buffer has
    # unsaved changes, leave the daemon alone and skip the update.
    if emacsclient -a false -e t >/dev/null 2>&1
        set -l dirty (emacsclient -e '(mapconcat (function buffer-name) (seq-filter (lambda (b) (and (buffer-file-name b) (buffer-modified-p b))) (buffer-list)) ", ")' 2>/dev/null | string trim -c '"')
        if test -n "$dirty"
            echo "update-emacs: can't shut down the Emacs server, these buffers have unsaved changes: $dirty" >&2
            echo "update-emacs: save or revert them, then run update-emacs again." >&2
            return 1
        end
        echo "Stopping Emacs daemon..."
        emacsclient -e '(kill-emacs)' >/dev/null 2>&1
        while emacsclient -a false -e t >/dev/null 2>&1
            sleep 0.2
        end
    end

    # With package-install-upgrade-built-in set, package-upgrade-all also tries to
    # upgrade built-ins whose ELPA version is already current, and errors on each.
    # Packages installed from ELPA are still upgraded with it off.
    emacs --batch -l ~/.config/emacs/lisp/init-elpa.el --eval '(let ((package-install-upgrade-built-in nil)) (package-upgrade-all) (package-vc-upgrade-all))'
end
