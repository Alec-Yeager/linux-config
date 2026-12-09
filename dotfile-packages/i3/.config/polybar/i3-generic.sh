
#!/usr/bin/env sh

# Kill running polybar instance
killall -q polybar

# Wait until the processes have been shut down
while pgrep -x polybar >/dev/null; do sleep 0.1; done

# Machine-specific polybar config (gitignored); polybar fails on a missing include.
local_cfg="$HOME/.config/polybar/config-local.ini"
[ -f "$local_cfg" ] || printf '[local]\ninherit = local-default\n' > "$local_cfg"

screens=$(xrandr --listactivemonitors | grep -v "Monitors" | cut -d" " -f6)

for m in ${screens}; do
    MONITOR=$m polybar --reload voz &
done

# Extra bars listed in config-local.ini (`extra-bars = a b` under [local]),
# started once, on the primary monitor.
extra_bars=$(sed -n 's/^extra-bars[[:space:]]*=[[:space:]]*//p' "$local_cfg")
primary=$(xrandr --query | awk '/ connected primary/ {print $1; exit}')
for b in ${extra_bars}; do
    MONITOR=${primary} polybar --reload "$b" &
done
