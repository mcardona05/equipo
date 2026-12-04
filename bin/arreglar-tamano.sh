#!/bin/zsh
# Quita los hooks de tamaño de OpenRig que pintan "returned 1" en los paneles de Herdr.
T=/opt/homebrew/bin/tmux; S=/private/tmp/tmux-501/default
for s in $($T -S $S ls -F '#{session_name}' | grep '@equipo$'); do
  for h in client-detached client-focus-in client-focus-out; do $T -S $S set-hook -u -t "$s" "${h}[93]" 2>/dev/null; done
  for w in $($T -S $S list-windows -t "$s" -F '#{window_id}'); do
    $T -S $S set-window-option -t "$w" -u @openrig-pin-width 2>/dev/null; $T -S $S set-window-option -t "$w" -u @openrig-pin-height 2>/dev/null
    $T -S $S set-window-option -t "$w" window-size latest
  done
  for p in $($T -S $S list-panes -t "$s" -F '#{pane_id}'); do
    [ "$($T -S $S display -p -t "$p" '#{pane_in_mode}')" = 1 ] && $T -S $S send-keys -t "$p" -X cancel
  done
done; echo "listo"
