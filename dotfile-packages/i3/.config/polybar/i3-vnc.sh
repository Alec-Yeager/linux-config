#!/usr/bin/zsh

# Kill running polybar instance
pkill -f "polybar --reload vnc"

# Wait until the processes have been shut down
while pgrep -f "polybar --reload vnc" >/dev/null; do sleep 0.1; done

# Machine-specific polybar config (gitignored); polybar fails on a missing include.
local_cfg="$HOME/.config/polybar/config-local.ini"
[ -f "$local_cfg" ] || printf '[local]\ninherit = local-default\n' > "$local_cfg"

polybar --reload vnc &
