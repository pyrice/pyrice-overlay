#!/bin/bash
# Reads the registers of every connected DP-to-HDMI converter every few seconds
# from boot until the screen has been off and woken once. Workaround candidate
# for the black first wake; see BACKLOG.md.
set -u
INTERVAL=${INTERVAL:-5}	# seconds between reads
MIN_OFF=${MIN_OFF:-6}	# rounds with the output off that count as a real blank
AFTER=${AFTER:-6}	# rounds to keep reading after the wake
GIVE_UP=${GIVE_UP:-60}	# rounds without any converter before exiting
DRM_ROOT=${DRM_ROOT:-/sys/class/drm}

# succeeds only if the i2c bus is a DP AUX channel with an HDMI converter behind it
read_bus() { # bus tag
	if [ -n "${READ_CMD:-}" ]; then
		"$READ_CMD" "$1" "$2"
	else
		modprobe pcon_read bus="$1" tag="$2" 2>/dev/null && modprobe -r pcon_read
	fi
}

# reads all converters and sets $state to enabled, disabled or none
read_all() {
	local conn i2c enabled
	state=none
	for conn in "$DRM_ROOT"/card*-*; do
		[ "$(cat "$conn/status" 2>/dev/null)" = connected ] || continue
		for i2c in "$conn"/i2c-*; do
			[ -d "$i2c" ] || continue
			enabled=$(cat "$conn/enabled")
			read_bus "${i2c##*-}" "${conn##*/}:$enabled" || continue
			[ "$state" = enabled ] || state=$enabled
		done
	done
}

off=0
after=0
missing=0
while :; do
	read_all
	case $state in
	none)
		missing=$((missing + 1))
		if [ "$missing" -ge "$GIVE_UP" ]; then
			echo "no HDMI converter found, stopping" >&2
			exit 3
		fi
		;;
	disabled)
		off=$((off + 1))
		after=0
		;;
	enabled)
		if [ "$off" -ge "$MIN_OFF" ]; then
			after=$((after + 1))
			[ "$after" -ge "$AFTER" ] && break
		else
			off=0
		fi
		;;
	esac
	sleep "$INTERVAL"
done
echo "first blank and wake passed, stopping"
