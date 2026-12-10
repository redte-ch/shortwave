#!/usr/bin/env bash
set -eu
export SHORTWAVE_PORT=7390
shortwave hub >/dev/null 2>&1 &
sleep 2
tmux -f /dev/null -L shortwave-demo new-session -d -s demo -x "$(tput cols)" -y "$(tput lines)" \
  "printf '\033[2m# alice\033[0m\n'; nc localhost $SHORTWAVE_PORT" \; \
  set status off \; \
  set pane-border-style fg=colour8 \; \
  set pane-active-border-style fg=colour6 \; \
  split-window -h "printf '\033[2m# bob\033[0m\n'; nc localhost $SHORTWAVE_PORT"
exec tmux -L shortwave-demo attach -t demo
