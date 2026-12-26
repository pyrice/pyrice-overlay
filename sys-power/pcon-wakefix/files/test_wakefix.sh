#!/bin/bash
# Drives wakefix.sh with a fake DRM sysfs tree and a fake module loader.
set -u
here="$(dirname "$(readlink -f "$0")")"
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
fail=0

connector() { # name status i2c-bus(optional)
	mkdir -p "$tmp/drm/$1"
	echo "$2" > "$tmp/drm/$1/status"
	echo enabled > "$tmp/drm/$1/enabled"
	[ -z "${3:-}" ] || mkdir -p "$tmp/drm/$1/i2c-$3"
}
# one converter port, one plain DP monitor, one native HDMI, one empty port
connector card1-DP-2 connected 7
connector card1-DP-3 connected 8
connector card1-HDMI-A-1 connected
connector card1-DP-4 disconnected 9

# bus 7 has the converter; each successful read sets the next output state
run() { # converter-bus states...
	local conv=$1; shift
	printf '%s\n' "$@" > "$tmp/states"
	: > "$tmp/reads"; : > "$tmp/probed"
	echo enabled > "$tmp/drm/card1-DP-2/enabled"
	cat > "$tmp/read" <<EOS
#!/bin/bash
echo "\$1" >> "$tmp/probed"
[ "\$1" = "$conv" ] || exit 1
echo "\$2" >> "$tmp/reads"
next=\$(sed -n "\$(wc -l < "$tmp/reads")p" "$tmp/states")
echo "\${next:-enabled}" > "$tmp/drm/card1-DP-2/enabled"
EOS
	chmod +x "$tmp/read"
	DRM_ROOT="$tmp/drm" READ_CMD="$tmp/read" INTERVAL=0 MIN_OFF=3 AFTER=2 GIVE_UP=4 \
		timeout 3 "$here/wakefix.sh" >/dev/null 2>&1
	rc=$?
}
check() { # name expected_rc expected_converter_reads
	local n; n=$(wc -l < "$tmp/reads")
	if [ "$rc" = "$2" ] && { [ "$3" = any ] || [ "$n" = "$3" ]; }; then
		echo "PASS $1 (rc=$rc reads=$n)"
	else
		echo "FAIL $1 (rc=$rc reads=$n, want rc=$2 reads=$3)"; fail=1
	fi
}
# the state is sampled before each read, so the blank is seen from read 2 on
run 7 disabled disabled disabled enabled; check "stops after first blank and wake" 0 6
if [ "$(sort -u "$tmp/probed" | tr '\n' ' ')" = "7 8 " ]; then
	echo "PASS probes only connected ports with an AUX channel"
else
	echo "FAIL probed buses: $(sort -u "$tmp/probed" | tr '\n' ' ')"; fail=1
fi
run 7 disabled enabled; check "short blink is not a blank" 124 any
run 7 enabled; check "keeps reading while never blanked" 124 any
run none enabled; check "gives up without a converter" 3 0
exit $fail
