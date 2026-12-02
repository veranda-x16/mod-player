#!/bin/bash
# The close glyph while a module plays (the user's report on 0.9.0: "the
# close box while a song plays sometimes exits to the shell with an
# error"): the test build with -DVMP_CLOSE (examples/veranda/test/vmp_test.h)
# opens Mods, double clicks a module and clicks the window's close glyph
# a number of frames later (CLOSE.TST: "<frames> <row>"); the desktop it
# quits to (AudChk, test/chk.c) must start: AFLOW off, the FIFO empty, the
# vector clear, its main loop running. Each run a different moment. A
# run that fails with "RELEASE WITHOUT PRESS" lost the click itself (a
# kernel before Veranda's V540: the press taken, then an AFLOW batch
# longer than the click before the player read mouseData).
#
#   tools/gate_vmp_close.sh              (N=40 runs; FROM, STEP the frames)
#   RAM=512 tools/gate_vmp_close.sh      (a 512 KB machine)
#   SD=1 tools/gate_vmp_close.sh         (on an SD card image)
#   SHELL_CVT=<SHELL.cvt> ...             (Veranda's desktop instead of AudChk:
#                                          its start after the quit, no panic)
set -e
cd "$(dirname "$0")/.."
export CC65_HOME=${CC65_HOME:-$HOME/.local/share/cc65}
export PATH=$CC65_HOME/bin:$PATH
EMU=${X16EMU:-$HOME/Projects/x16-emulator/build/x16emu}
ROM=${X16ROM:-$HOME/Projects/x16-rom/build/x16/rom.bin}
VSDK=${VSDK:-build/vsdk}
OUT=${OUT:-build/gate-vmp-close}
N=${N:-40}
FROM=${FROM:-1}
STEP=${STEP:-7}
ok() { echo "ok    $*"; }
fail() { echo "FAIL  $*"; exit 1; }
[ -f "$VSDK/bin/VERANDA.PRG" ] || fail "no Veranda SDK in $VSDK (make vsdk VERANDA=...)"
VSDK=$(cd "$VSDK" && pwd)
rm -rf "$OUT"
mkdir -p "$OUT"
V=build/veranda
make -s veranda VSDK="$VSDK" VMP_FLAGS="-DVMP_TEST --asm-define VR_CYCLES -DVMP_CLOSE=200" >"$OUT/build.log" 2>&1 \
	|| { cat "$OUT/build.log"; fail "the close build"; }
make -s veranda-chk VSDK="$VSDK" >"$OUT/chk.log" 2>&1 || { cat "$OUT/chk.log"; fail "the checking desktop"; }
# the run's console ($1) as it should be
good() {
	if [ -n "${SHELL_CVT:-}" ]; then
		echo "$1" | sed -n '/VMP QUIT/,$p' | grep -aq "SHELL STARTED" && ! echo "$1" | grep -aq "PANIC"
	else
		echo "$1" | grep -aq "VMP QUIT" && echo "$1" | grep -aq "AUDCHK AFLOW OFF" && echo "$1" | grep -aq "AUDCHK VECTOR CLEAR" \
			&& echo "$1" | grep -aq "AUDCHK MAINLOOP"
	fi
}
bad=0
for i in $(seq 0 $((N - 1))); do
	d=$OUT/r$i
	c=$d
	[ -n "${SD:-}" ] && c=$d/card
	mkdir -p "$c/Mods"
	cp "$V/MOD Player.cvt" "$c/AUTOSTART.cvt"
	if [ -n "${SHELL_CVT:-}" ]; then     # (SHELL_CVT=...: Veranda's real desktop, its SHELL.cvt)
		cp "$SHELL_CVT" "$c/SHELL.cvt"
	else
		cp "$V/AudChk.cvt" "$c/DESKTOP.cvt"
	fi
	cp modp/Cracktro/DIZZYCRS.MOD tests/mods/real/Checknob.mod "tests/mods/real/JESTER - Stardust Memories.mod" "$c/Mods/"
	printf '/\n' > "$c/MODS.CFG"
	row=$((1 + i % 3))
	wait_=$((FROM + i * STEP))
	printf '%d %d\n' "$wait_" "$row" > "$c/CLOSE.TST"
	cp "$VSDK/bin/VERANDA.PRG" "$d/"
	cp "$VSDK/bin/VERANDA.SYS" "$c/"
	if [ -n "${SD:-}" ]; then     # (SD=1: on an SD card image, CMDR-DOS reading FAT32 as on the X16)
		python3 -I -B "$VSDK/tools/vcard.py" make --mb 64 "$d/sd.img" "$c" >/dev/null || fail "vcard make"
	fi
	(cd "$d" && SDL_VIDEODRIVER=dummy SDL_AUDIODRIVER=dummy exec timeout -s INT 120 "$EMU" -rom "$ROM" -ram ${RAM:-2048} \
		-prg VERANDA.PRG -run -warp -echo ${SD:+-sdcard sd.img} > console.txt 2>&1) &
	pid=$!
	for _ in $(seq 480); do
		tr -d '\r' < "$d/console.txt" | grep -aq "AUDCHK MAINLOOP\|PANIC\|VERANDA IS CLOSED" && break
		[ -n "${SHELL_CVT:-}" ] && tr -d '\r' < "$d/console.txt" | sed -n '/VMP QUIT/,$p' | grep -aq "SHELL STARTED" && sleep 3 && break
		tr -d '\r' < "$d/console.txt" | sed -n '/VMP RUNNING/,$p' | grep -aq "READY\." && break     # (BASIC again)
		kill -0 $pid 2>/dev/null || break
		sleep 0.25
	done
	sleep 0.3
	kill $pid 2>/dev/null || true
	wait $pid 2>/dev/null || true
	c=$(tr -d '\r' < "$d/console.txt")
	if good "$c"; then
		echo "      run $i: row $row, closed $wait_ frames after the double click: the desktop"
	else
		echo "FAIL  run $i: row $row, closed $wait_ frames after the double click:"
		echo "$c" | grep -a "VMP\|AUDCHK\|PANIC\|READY\|ERROR" | tail -8 | sed 's/^/        /'
		echo "$c" | grep -aq "RELEASE WITHOUT PRESS" && echo "        (a release came without its press: a click lost between the kernel taking it and the player reading mouseData; Veranda V540)"
		bad=$((bad + 1))
	fi
done
[ $bad = 0 ] || fail "$bad of $N runs did not reach the desktop"
ok "$N closes while a module plays (frames $FROM to $((FROM + (N - 1) * STEP)) after its double click, three modules): the desktop each time, AFLOW off, the vector clear"
echo "GATE vmp-close: PASS"
