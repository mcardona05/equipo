#!/bin/sh
# Lo llama tmux cuando un panel cambia de modo. Si quedó en "view-mode" (el aviso "returned 1"
# de los hooks de tamaño de OpenRig), cierra el aviso y quita esos hooks de la sesión.
# Uso: sanar-panel.sh <pane_id> <session_name> <pane_mode>
[ "$3" = "view-mode" ] || exit 0
T=/opt/homebrew/bin/tmux; S=/private/tmp/tmux-$(id -u)/default
for h in client-focus-in client-focus-out client-detached; do $T -S $S set-hook -u -t "$2" "${h}[93]" 2>/dev/null; done
sleep 0.2
$T -S $S send-keys -t "$1" -X cancel 2>/dev/null
exit 0
