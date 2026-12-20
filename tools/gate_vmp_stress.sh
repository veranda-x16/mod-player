#!/bin/bash
# The close box under stress (Veranda 1.0.9; the user's report on 0.9.0:
# "the close box while a song plays sometimes exits to the shell with an
# error"). Veranda as on an X16: R49, an SD card image, the real shell and
# the player in /VERANDA/APPS (the VMP_LOG build), the pointer and the keys
# through the emulated PS/2 mouse and keyboard (-mousescript with keydown,
# x16-emulator's branch mouse). A run is a session of CYCLES cycles, each:
# the place Apps in the shell, a double click on the player; a double click
# on one of the modules in /MODS (DIZZYCRS at 12 KB, Checknob and Stardust
# Memories at 150 KB, 280 KB and 390 KB, and one of 1.2 MB that does not
# fit at 512 KB); a random wait (from 0: while it loads, too); then, at
# random: Alt+Tab (the player aside with its module playing: in Roomy mode
# onto the card), Esc (the kernel's box, if the player cannot be put
# aside), sometimes a second player started from the shell, a module
# played and closed, then the dock's tile (the player back: its music must
# be armed again, VMP BACK); a menu opened and closed; pause (Space); then
# the window's close glyph, or Ctrl+Q. The runs alternate Fast and Roomy
# switching (Preferences' PREFS_SWITCH, Veranda V145) and 512 KB and 2 MB.
# The steps are timed in frames, not synchronised with the player: a click
# that comes while a module loads can be lost, and the rest of that run's
# cycles then land elsewhere (fewer quits than starts). That is noise, not
# a failure: what is checked is below.
#
# A run fails on the kernel's panic box (PANIC on the console), BASIC's
# READY. after Veranda started, a run that never reached its end, or the
# player back from Alt+Tab (TASK BACK) without its audio armed again (VMP
# BACK; Veranda 1.0.9, V881). Each run's script, console
# and last screen are in $OUT/r<i>/.
#
#   tools/gate_vmp_stress.sh       N=24 runs, CYCLES=6, SEED=1; MODS: the
#                                  folder with tests/mods/real (the main
#                                  checkout's, not in git); VERANDA: its tree
#                                  (the shell built from it; tests/
#                                  sound_prefs_v65.cvt for the Prefs file)
#   SHELL_CVT=<SHELL.cvt>          that shell instead of one built here
#   KEEP_BUILD=1                   build/veranda/MOD Player.cvt as it is
set -e -o pipefail
cd "$(dirname "$0")/.."
export CC65_HOME=${CC65_HOME:-$HOME/.local/share/cc65}
export PATH=$CC65_HOME/bin:$PATH
MEMU=${MEMU:-$HOME/Projects/x16-emulator-mouse/build/x16emu}
ROM=${ROM:-$HOME/Downloads/Release.R49.ROM.Image/rom.bin}
VSDK=${VSDK:-build/vsdk}
VERANDA=${VERANDA:-$HOME/Projects/geos}
MODS=${MODS:-$HOME/Projects/x16-mod}
OUT=${OUT:-build/gate-vmp-stress}
N=${N:-24}
CYCLES=${CYCLES:-6}
SEED=${SEED:-1}
PY="python3 -I -B"
ok() { echo "ok    $*"; }
fail() { echo "FAIL  $*"; echo "GATE vmp-stress: FAIL"; exit 1; }
[ -f "$VSDK/bin/VERANDA.PRG" ] || fail "no Veranda SDK in $VSDK (make vsdk VERANDA=...)"
[ -f "$ROM" ] || fail "no ROM ($ROM)"
{ "$MEMU" -help 2>&1 || true; } | grep -q -- -mousescript || fail "$MEMU has no -mousescript"
grep -q keydown "$(dirname "$MEMU")/../src/mousescript.c" 2>/dev/null || fail "$MEMU has no keydown (Alt+Tab)"
VSDK=$(cd "$VSDK" && pwd)
rm -rf "$OUT"
mkdir -p "$OUT"

# the player (VMP_LOG), the shell from Veranda's tree
if [ -z "${KEEP_BUILD:-}" ]; then
	make -s veranda VSDK="$VSDK" VMP_FLAGS="${STRESS_VMP_FLAGS--DVMP_LOG}" >"$OUT/build.log" 2>&1 \
		|| { cat "$OUT/build.log"; fail "the player (VMP_LOG)"; }
fi
cp "build/veranda/MOD Player.cvt" "$OUT/"
if [ -n "${SHELL_CVT:-}" ]; then
	cp "$SHELL_CVT" "$OUT/SHELL.cvt"
else
	cp -r "$VERANDA/shell" "$OUT/shell"
	rm -f "$OUT/shell"/*.cvt "$OUT/shell"/*.bin "$OUT/shell"/*.map "$OUT/shell"/*.o
	make -s -C "$OUT/shell" SDK="$VSDK" >"$OUT/shell.log" 2>&1 || { cat "$OUT/shell.log"; fail "the shell"; }
	cp "$OUT/shell/SHELL.cvt" "$OUT/"
fi
ok "the player (VMP_LOG) and the shell"

R=$MODS/tests/mods/real
SET=("$MODS/modp/Cracktro/DIZZYCRS.MOD" "$R/Checknob.mod" "$R/JESTER - Stardust Memories.mod"
	"$R/world class dub.mod" "$R/stomp - by Substance.mod" "$R/unsorted/SHORTY & TIM - Will Of The Wind.mod")
for f in "${SET[@]}"; do [ -f "$f" ] || fail "no $f (MODS=...)"; done

# card <dir> <fast|roomy>
card() {
	local c=$1/card
	mkdir -p "$c/VERANDA/APPS" "$c/DOCUMENTS" "$c/MODS"
	cp "$VSDK/bin/VERANDA.PRG" "$VSDK/bin/VERANDA.SYS" "$OUT/SHELL.cvt" "$c/VERANDA/"
	cp "$OUT/MOD Player.cvt" "$c/VERANDA/APPS/"
	cp "${SET[@]}" "$c/MODS/"
	$PY -c 'import sys; d=bytearray(open(sys.argv[3],"rb").read()); d[508+6] = (d[508+6] & ~0x30) | int(sys.argv[2]); open(sys.argv[1],"wb").write(d)' \
		"$c/VERANDA/Veranda Prefs.cvt" "$([ "$2" = roomy ] && echo 32 || echo 16)" "$VERANDA/tests/sound_prefs_v65.cvt"
	$PY "$VSDK/tools/vcard.py" make --mb 64 "$1/sd.img" "$c" >/dev/null || fail "vcard make"
}

# the steps of a run (random from the seed) -> the emulator's mouse script.
# The places: the shell's sidebar Apps at 56, 112, its list rows from y 96
# (APPS: "..", MOD Player at 170, 112); the player's playlist rows
# y 64 + 16 r (+8; ".." first, then the modules sorted), its close glyph
# at 621, 32, the menu bar's Play at 156, 7.
gen() {         # gen <seed> <cycles>
	$PY - "$1" "$2" <<-'EOF'
	import random, sys
	rnd = random.Random(int(sys.argv[1]))
	out = ["0 id 3", '150 type DOS"CD:VERANDA"\\nLOAD"VERANDA.PRG"\\nRUN\\n']
	f = 1500
	steps = []
	def click(x, y, dbl=False):
	    global f
	    out.extend(["%d move -2000 -2000" % f, "%d move %d %d" % (f + 5, x, y)])
	    f += 20
	    out.extend(["%d down" % f, "%d up" % (f + 9)])
	    f += 15
	    if dbl:
	        out.extend(["%d down" % f, "%d up" % (f + 6)])
	        f += 10
	def keys(*seq):
	    global f
	    for k in seq:
	        out.append("%d %s" % (f, k))
	        f += 6
	def wait(n):
	    global f
	    f += n
	def close2():
	    # the close glyph; again 400 frames later, for a click that came
	    # while a module loaded and was lost (on the desktop, after the
	    # quit, 621, 32 is empty)
	    click(621, 32)
	    wait(400)
	    click(621, 32)
	    wait(500)
	for c in range(int(sys.argv[2])):
	    click(56, 112)
	    wait(200)
	    click(170, 112, True)
	    wait(900)
	    row = rnd.randrange(1, 7)
	    click(60, 72 + 16 * row, True)
	    plan = ["row %d" % row]
	    w = rnd.choice([0, 5, 30, 90, 200, 400, 700, 1200])
	    wait(w)
	    plan.append("wait %d" % w)
	    if rnd.random() < 0.5:
	        keys("keydown 60", "keydown 16", "keyup 16", "keyup 60")
	        a = rnd.choice([400, 700, 1000])
	        wait(a)
	        keys("keydown 110", "keyup 110")   # (Esc: the box "cannot be put aside" if it came)
	        wait(30)
	        plan.append("alt-tab, %d" % a)
	        if rnd.random() < 0.3:
	            # a second player from the shell while the first is aside
	            click(170, 112, True)
	            wait(900)
	            r2 = rnd.randrange(1, 4)
	            click(60, 72 + 16 * r2, True)
	            w2 = rnd.choice([0, 60, 300])
	            wait(w2)
	            close2()
	            plan.append("a second player: row %d, %d, close" % (r2, w2))
	        click(297, 447)                     # (the dock's only tile: the player back;
	        wait(300)                           # again if the card was slow: on the
	        click(297, 447)                     # player's window it hits nothing)
	        b = rnd.choice([0, 10, 60, 200, 500])
	        wait(b)
	        plan.append("the dock, %d" % b)
	    if rnd.random() < 0.25:
	        click(156, 7)
	        wait(30)
	        keys("keydown 110", "keyup 110")
	        wait(rnd.choice([0, 20, 100]))
	        plan.append("menu")
	    if rnd.random() < 0.2:
	        keys("keydown 61", "keyup 61")
	        wait(rnd.choice([10, 100]))
	        plan.append("pause")
	    if rnd.random() < 0.2:
	        keys("keydown 58", "keydown 17", "keyup 17", "keyup 58")
	        plan.append("ctrl+q")
	        wait(700)
	    else:
	        close2()
	        plan.append("close")
	    steps.append("cycle %d: %s" % (c, ", ".join(plan)))
	out.append("%d exit" % f)
	open("plan.txt", "w").write("\n".join(steps) + "\n")
	print("\n".join(out))
	EOF
}

bad=0
for i in $(seq 0 $((N - 1))); do
	d=$OUT/r$i
	mkdir -p "$d"
	mode=$([ $((i % 2)) = 0 ] && echo fast || echo roomy)
	ram=$([ $(((i / 2) % 2)) = 0 ] && echo 512 || echo 2048)
	card "$d" $mode
	(cd "$d" && gen $((SEED * 1000 + i)) "$CYCLES" > mouse.txt)
	(cd "$d" && SDL_VIDEODRIVER=dummy SDL_AUDIODRIVER=dummy timeout -s INT 900 "$MEMU" -rom "$ROM" -ram $ram \
		-sdcard sd.img -warp -echo -dump RV -mousescript mouse.txt > console.txt 2>&1) || true
	$PY "$VSDK/tools/vram2png.py" --color "$d/dump.bin" "$d/last.png" >/dev/null 2>&1 || true
	r=$($PY - "$d/console.txt" <<-'EOF'
	import re, sys
	t = open(sys.argv[1], "rb").read().decode("latin-1").replace("\r", "\n")
	why = []
	if "the mouse script's exit" not in t:
	    why.append("the run did not reach its end")
	if "PANIC" in t:
	    why.append("PANIC: " + t[t.index("PANIC"):][:120].replace("\n", " "))
	after = t.split("SHELL STARTED", 1)[1] if "SHELL STARTED" in t else ""
	if "READY." in after:
	    why.append("BASIC's READY. after Veranda started")
	q = t.count("VMP QUIT")
	runs = t.count("VMP RUNNING")
	tracks = len(re.findall(r"VMP TRACK", t))
	errs = re.findall(r"VMP ERROR ([^\n\\]*)", t)
	aside = t.count("TASK ASIDE") + t.count("TASK CARD")
	back = t.count("TASK BACK")
	armed = t.count("VMP BACK")
	if armed < back:
	    why.append("%d times back, the audio armed again %d times" % (back, armed))
	print(("BAD " + "; ".join(why)) if why else "GOOD",
	      "| %d starts, %d quits, %d modules, %d not loaded, %d aside, %d back" % (runs, q, tracks, len(errs), aside, back))
	EOF
	)
	echo "      r$i ($mode, $ram KB): $r"
	case "$r" in BAD*) bad=$((bad + 1)); sed 's/^/        /' "$d/plan.txt" ;; esac
done
[ $bad = 0 ] || fail "$bad of $N runs"
ok "$N runs of $CYCLES cycles: no panic, no BASIC"
echo "GATE vmp-stress: PASS"
