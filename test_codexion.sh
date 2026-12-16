#!/bin/sh
# ============================================================================
#  test_codexion.sh - batterie de tests pour ./codexion (42)
#
#  Usage :   sh test_codexion.sh                 (tests complets)
#            MODE=quick  sh test_codexion.sh     (rapide, ~1-2 min)
#            MODE=stress sh test_codexion.sh     (+ 500..10000 coders)
#            VALGRIND=1  sh test_codexion.sh     (+ valgrind & helgrind)
#
#  Variables : BIN=./codexion  TIMEOUT=60  TOL=15 (ms, precision burnout)
#              REPEAT=5 (repetitions anti-race)  LOGDIR=test_logs
#
#  Sortie    : resume a l'ecran + log detaille dans test_logs/*.log
#  Code retour : 0 = tout passe, 1 = au moins un test echoue, 2 = erreur setup
# ============================================================================

BIN=${BIN:-./codexion}
MODE=${MODE:-full}
TIMEOUT=${TIMEOUT:-60}
TOL=${TOL:-15}
REPEAT=${REPEAT:-5}
VALGRIND=${VALGRIND:-0}
LOGDIR=${LOGDIR:-test_logs}
PREFIX=""
[ "$MODE" = "quick" ] && [ -z "${REPEAT_SET:-}" ] && REPEAT=${REPEAT_QUICK:-2}

if [ ! -x "$BIN" ]; then
	make >/dev/null 2>&1
fi
if [ ! -x "$BIN" ]; then
	echo "Binaire introuvable : $BIN (lance make d'abord)"
	exit 2
fi

mkdir -p "$LOGDIR" || exit 2
LOG="$LOGDIR/codexion_test_$(date +%Y%m%d_%H%M%S).log"
TMP=$(mktemp -d 2>/dev/null || echo "/tmp/cdxtest.$$")
mkdir -p "$TMP"
trap 'rm -rf "$TMP"' EXIT INT TERM
OUT=$TMP/out
ERR=$TMP/err
AWK=$TMP/val.awk
AWKOUT=$TMP/awkout
FAILED=$TMP/failed
: > "$FAILED"

TOTAL=0
PASS=0
FAIL=0
SEC_FAIL=0

if [ -t 1 ]; then
	GRN='\033[32m'; RED='\033[31m'; YEL='\033[33m'; BLD='\033[1m'; RST='\033[0m'
else
	GRN=''; RED=''; YEL=''; BLD=''; RST=''
fi

HAVE_TIMEOUT=0
command -v timeout >/dev/null 2>&1 && HAVE_TIMEOUT=1

log() { printf '%s\n' "$*" >> "$LOG"; }

section()
{
	printf '\n%b== %s ==%b\n' "$BLD" "$*" "$RST"
	log ""
	log "=============== $* ==============="
}

now_ms()
{
	date +%s%N 2>/dev/null | awk '{ if (length($1) > 12) printf "%d", $1 / 1000000; else printf "%d", $1 * 1000 }'
}

fmt_cmd()
{
	c="$PREFIX $BIN"
	for a in "$@"; do c="$c '$a'"; done
	printf '%s' "$c"
}

fail() { REASON="${REASON}${REASON:+ | }$*"; }

# ---------------------------------------------------------------- awk checker
cat > "$AWK" <<'AWKEOF'
function err(m) { print m }
{
	if ($0 !~ /^[0-9]+ [0-9]+ (has taken a dongle|is compiling|is debugging|is refactoring|burned out)$/) {
		err("ligne " NR ": format invalide: " $0); next
	}
	t = $1 + 0; id = $2 + 0
	ev = substr($0, length($1) + length($2) + 3)
	if (t < prevt) err("ligne " NR ": temps qui recule (" prevt " -> " t ")")
	prevt = t
	if (id < 1 || id > N) { err("ligne " NR ": id coder invalide " id); next }
	if (burned) err("ligne " NR ": sortie apres 'burned out'")
	if (ev == "burned out") { burned++; bt = t; bid = id; next }
	st = state[id] + 0
	if (ev == "has taken a dongle") {
		if (st == 0) state[id] = 1
		else if (st == 1) state[id] = 2
		else err("ligne " NR ": coder " id " 'has taken a dongle' inattendu")
	} else if (ev == "is compiling") {
		if (st == 2) { state[id] = 3; nc[id]++; ne++; ct[ne] = t; ci[ne] = id; last[id] = t }
		else err("ligne " NR ": coder " id " 'is compiling' sans 2 dongles")
	} else if (ev == "is debugging") {
		if (st == 3) state[id] = 4
		else err("ligne " NR ": coder " id " 'is debugging' hors sequence")
	} else if (ev == "is refactoring") {
		if (st == 4) state[id] = 0
		else err("ligne " NR ": coder " id " 'is refactoring' hors sequence")
	}
}
END {
	if (NR == 0) { err("aucune sortie"); exit }
	if (burned > 1) err("plusieurs 'burned out'")
	if (burned) {
		if (mode == "ok") err("burnout inattendu: coder " bid " a " bt "ms")
		d = last[bid] + ttb
		if (nc[bid] >= req && last[bid] + comp + 2 <= bt) err("coder " bid " burn out alors qu'il avait fini")
		if (bt < d - 2) err("burnout trop tot: t=" bt " echeance=" d)
		if (bt > d + TOL) err("burnout trop tard: t=" bt " echeance=" d " (tol " TOL "ms)")
		for (j = 1; j <= N; j++) {
			if (nc[j] < req || last[j] + comp > bt + 2) {
				dj = last[j] + ttb
				if (dj + TOL < bt) err("coder " j " aurait du burn out a " dj " (affiche a " bt ")")
			}
		}
	} else {
		if (mode == "burn") err("aucun burnout alors qu'il etait attendu")
		else for (i = 1; i <= N; i++)
			if (nc[i] + 0 != req) err("coder " i ": " nc[i] + 0 " compiles au lieu de " req)
	}
	if (ne <= 3000) {
		for (a = 1; a <= ne; a++) for (b = a + 1; b <= ne; b++) {
			ia = ci[a]; ib = ci[b]; dt = ct[b] - ct[a]
			if (ia == ib) {
				if (dt < comp + deb + ref - 2) err("coder " ia ": 2 compiles trop proches (" ct[a] "," ct[b] ")")
				continue
			}
			adj = (ia - ib == 1 || ib - ia == 1 || (ia == 1 && ib == N) || (ia == N && ib == 1) || N == 2)
			if (adj && dt < comp + cool - 2)
				err("dongle partage: coders " ia "&" ib " compilent trop pres (" ct[a] "," ct[b] ", min " comp + cool ")")
		}
	}
}
AWKEOF

# ------------------------------------------------------------ chk_* helpers
chk_signal()
{
	case $RC in
	124) fail "TIMEOUT/HANG (> ${T_USED}s)" ;;
	137) fail "tue (SIGKILL)" ;;
	139) fail "SEGFAULT" ;;
	134) fail "ABORT (double free / assert)" ;;
	136) fail "SIGFPE" ;;
	esac
	if [ -n "$PREFIX" ] && [ "$RC" -eq 42 ]; then
		fail "valgrind: erreurs memoire/threads (voir stderr)"
	elif [ "$RC" -gt 128 ] 2>/dev/null && [ -z "$REASON" ]; then
		fail "signal rc=$RC"
	fi
}

chk_parse_err()
{
	[ "$RC" -eq 1 ] || fail "rc=$RC (attendu 1)"
	[ ! -s "$OUT" ] || fail "stdout non vide (simulation lancee malgre l'erreur ?)"
	if [ ! -s "$ERR" ]; then
		fail "stderr vide (message d'erreur attendu)"
	elif ! grep -qE 'Error|Usage' "$ERR"; then
		fail "stderr sans 'Error'/'Usage'"
	fi
	[ "$DUR" -lt 1500 ] || fail "trop lent (${DUR}ms) pour une erreur de parsing"
}

chk_nothing()
{
	[ "$RC" -eq 0 ] || fail "rc=$RC (attendu 0)"
	[ "$(cat "$OUT")" = "Nothing to compile" ] || fail "stdout != 'Nothing to compile'"
	[ ! -s "$ERR" ] || fail "stderr non vide"
}

chk_accept()
{
	if grep -qE 'Error: (invalid argument|value out of range)' "$ERR"; then
		fail "valeur valide rejetee: $(head -1 "$ERR")"
	fi
	case $RC in
	0|1|124|137) : ;;
	*) fail "rc inattendu: $RC" ;;
	esac
}

chk_sim()
{
	[ "$RC" -eq 0 ] || fail "rc=$RC (attendu 0)"
	[ ! -s "$ERR" ] || fail "stderr non vide: $(head -c 120 "$ERR")"
	awk -v mode="$1" -v N="$A1" -v ttb="$A2" -v comp="$A3" -v deb="$A4" \
		-v ref="$A5" -v req="$A6" -v cool="$A7" -v TOL="$TOL" \
		-f "$AWK" "$OUT" > "$AWKOUT"
	[ ! -s "$AWKOUT" ] || fail "$(head -3 "$AWKOUT" | tr '\n' ';')"
}

chk_graceful()
{
	case $RC in
	0|1) : ;;
	*) fail "rc=$RC (attendu 0 ou 1)" ;;
	esac
	if [ "$RC" -eq 1 ] && [ ! -s "$ERR" ]; then
		fail "rc=1 mais stderr vide (message d'erreur attendu)"
	fi
}

# ------------------------------------------------------------------- runner
# t_run KIND LABEL arg1 ... arg8
t_run()
{
	kind=$1; label=$2; shift 2
	A1=$1; A2=$2; A3=$3; A4=$4; A5=$5; A6=$6; A7=$7; A8=$8
	TOTAL=$((TOTAL + 1))
	REASON=""
	T_USED=${T_OVERRIDE:-$TIMEOUT}
	t0=$(now_ms)
	(
		[ -z "$ULIM_V" ] || ulimit -v "$ULIM_V" 2>/dev/null
		if [ "$HAVE_TIMEOUT" -eq 1 ]; then
			timeout -k 2 "$T_USED" $PREFIX "$BIN" "$@" > "$OUT" 2> "$ERR"
		else
			$PREFIX "$BIN" "$@" > "$OUT" 2> "$ERR"
		fi
	)
	RC=$?
	DUR=$(( $(now_ms) - t0 ))
	if [ "$kind" = "ACCEPT" ]; then
		[ "$RC" -eq 139 ] && fail "SEGFAULT"
		[ "$RC" -eq 134 ] && fail "ABORT"
	else
		chk_signal
	fi
	if [ -z "$REASON" ]; then
		case $kind in
		PARSE_ERR) chk_parse_err ;;
		NOTHING)   chk_nothing ;;
		ACCEPT)    chk_accept ;;
		OK)        chk_sim ok ;;
		BURN)      chk_sim burn ;;
		ANY)       chk_sim any ;;
		GRACEFUL)  chk_graceful ;;
		esac
	fi
	if [ -z "$REASON" ] && [ -n "${MAXDUR:-}" ] && [ "$DUR" -gt "$MAXDUR" ]; then
		fail "process trop lent a finir: ${DUR}ms (max ${MAXDUR}ms)"
	fi
	if [ -z "$REASON" ]; then
		PASS=$((PASS + 1))
		printf '%b.%b' "$GRN" "$RST"
		log "[$TOTAL] PASS $kind \"$label\" rc=$RC ${DUR}ms"
		log "      cmd: $(fmt_cmd "$@")"
	else
		FAIL=$((FAIL + 1))
		SEC_FAIL=$((SEC_FAIL + 1))
		printf '%bF%b' "$RED" "$RST"
		printf '[%s] %s | %s | %s\n' "$TOTAL" "$kind" "$label" "$REASON" >> "$FAILED"
		printf '\n  %b[%s] FAIL%b %s: %s\n      %s\n' "$RED" "$TOTAL" "$RST" "$label" "$REASON" "$(fmt_cmd "$@")"
		log "[$TOTAL] FAIL $kind \"$label\" rc=$RC ${DUR}ms"
		log "      cmd: $(fmt_cmd "$@")"
		log "      raison: $REASON"
		log "      --- stdout (40 premieres / 10 dernieres lignes) ---"
		head -40 "$OUT" | sed 's/^/      | /' >> "$LOG"
		if [ "$(wc -l < "$OUT")" -gt 50 ]; then
			log "      | [...]"
			tail -10 "$OUT" | sed 's/^/      | /' >> "$LOG"
		fi
		log "      --- stderr ---"
		head -20 "$ERR" | sed 's/^/      | /' >> "$LOG"
	fi
}

# base valide : 5 coders, 1000ms burnout, 20/20/20, 2 compiles, cooldown 0, fifo
reset_base() { B1=5; B2=1000; B3=20; B4=20; B5=20; B6=2; B7=0; B8=fifo; }
run_base() { t_run "$1" "$2" "$B1" "$B2" "$B3" "$B4" "$B5" "$B6" "$B7" "$B8"; }

{
	echo "codexion test run - $(date)"
	echo "BIN=$BIN MODE=$MODE TIMEOUT=$TIMEOUT TOL=$TOL REPEAT=$REPEAT VALGRIND=$VALGRIND"
	echo "host: $(uname -a)"
} >> "$LOG"
printf '%bCodexion test suite%b  (mode=%s, log: %s)\n' "$BLD" "$RST" "$MODE" "$LOG"

# ============================================================================
section "1. Nombre d'arguments (attendu : usage + rc 1)"
reset_base
i=0
while [ $i -le 7 ]; do
	set --
	j=1
	while [ $j -le $i ]; do
		eval "set -- \"\$@\" \"\$B$j\""
		j=$((j + 1))
	done
	t_run PARSE_ERR "$i argument(s)" "$@"
	i=$((i + 1))
done
t_run PARSE_ERR "9 arguments" 5 1000 20 20 20 2 0 fifo extra
t_run PARSE_ERR "10 arguments" 5 1000 20 20 20 2 0 fifo 1 2
t_run PARSE_ERR "scheduler double" 5 1000 20 20 20 2 0 fifo edf
t_run PARSE_ERR "15 arguments" 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15
t_run PARSE_ERR "-h" -h
t_run PARSE_ERR "--help" --help
t_run PARSE_ERR "help" help

# ============================================================================
section "2. Valeurs invalides sur chaque position numerique (attendu : Error + rc 1)"
printf '%s\n' '' '-1' '-0' '+1' 'abc' '1.5' '1,5' ' 5' '5 ' '5a' 'a5' '0x10' '1e3' '--5' \
	'O' '2147483648' '4294967296' '99999999999999999999999' '-2147483649' \
	'٣' '1_0' '5;' '$(id)' > "$TMP/bad"
names="nb_coders time_to_burnout time_to_compile time_to_debug time_to_refactor nb_compiles dongle_cooldown"
pos=1
for name in $names; do
	while IFS= read -r v; do
		reset_base
		eval "B$pos=\$v"
		run_base PARSE_ERR "$name = '$v'"
	done < "$TMP/bad"
	pos=$((pos + 1))
done
t_run PARSE_ERR "tout est invalide" a b c d e f g h
t_run PARSE_ERR "tous negatifs" -1 -1 -1 -1 -1 -1 -1 fifo
t_run PARSE_ERR "tous vides" '' '' '' '' '' '' '' ''

# ============================================================================
section "3. Scheduler invalide (attendu : Error + rc 1)"
printf '%s\n' '' 'FIFO' 'Fifo' 'EDF' 'Edf' 'fifo ' ' fifo' ' edf' 'edf ' 'fifoo' 'ed' 'f' \
	'0' '1' 'lifo' '-fifo' 'fifo\n' 'rr' 'sjf' 'fifo,edf' > "$TMP/bad"
while IFS= read -r v; do
	reset_base
	B8=$v
	run_base PARSE_ERR "scheduler = '$v'"
done < "$TMP/bad"

# ============================================================================
section "4. Bornes et cas limites"
t_run PARSE_ERR "0 coder" 0 1000 20 20 20 2 0 fifo
t_run PARSE_ERR "1 coder (impossible: 1 seul dongle)" 1 1000 20 20 20 2 0 fifo
t_run PARSE_ERR "1 coder edf" 1 1000 20 20 20 2 0 edf
t_run PARSE_ERR "1 coder + 0 compile (erreur prioritaire)" 1 1000 20 20 20 0 0 fifo
t_run PARSE_ERR "time_to_burnout = 0" 5 0 20 20 20 2 0 fifo
t_run PARSE_ERR "time_to_compile = 0" 5 1000 0 20 20 2 0 fifo
t_run PARSE_ERR "tout a zero" 0 0 0 0 0 0 0 fifo
t_run PARSE_ERR "erreur parsing + 0 compile" 2 abc 20 20 20 0 0 fifo
t_run NOTHING "0 compile fifo" 2 1000 20 20 20 0 0 fifo
t_run NOTHING "0 compile edf" 2 1000 20 20 20 0 0 edf
t_run NOTHING "0 compile 5 coders" 5 1000 20 20 20 0 0 fifo
t_run NOTHING "0 compile 200 coders" 200 1000 20 20 20 0 0 edf
t_run NOTHING "0 compile + cooldown" 4 1000 20 20 20 0 500 fifo
t_run NOTHING "0 compile + valeurs INT_MAX" 2 2147483647 2147483647 2147483647 2147483647 0 2147483647 fifo
t_run NOTHING "0 compile zeros de tete" 2 1000 20 20 20 000 0 fifo
t_run OK "debug = 0" 5 1000 20 0 20 2 0 fifo
t_run OK "refactor = 0" 5 1000 20 20 0 2 0 edf
t_run OK "debug = refactor = 0" 5 1000 20 0 0 2 0 fifo
t_run OK "debug = refactor = 0 (2 coders)" 2 1000 20 0 0 3 0 edf
t_run OK "1 compile seulement" 3 1000 20 20 20 1 0 fifo
t_run OK "2 coders minimum" 2 1000 20 20 20 3 0 fifo
t_run OK "2 coders edf" 2 1000 20 20 20 3 0 edf
t_run OK "zeros de tete" 05 01000 020 020 020 02 00 fifo
t_run OK "zeros de tete (25 chiffres)" 0000000000000000000002 1000 20 20 20 2 0 fifo
t_run OK "burnout = INT_MAX" 2 2147483647 20 20 20 2 0 fifo
t_run OK "burnout = INT_MAX edf" 3 2147483647 20 20 20 2 0 edf
t_run OK "cooldown eleve mais tolere" 2 5000 20 20 20 2 100 fifo
t_run ACCEPT "compile = INT_MAX (accepte, tourne)" 2 2147483647 2147483647 20 20 1 0 fifo
t_run ACCEPT "debug = INT_MAX" 2 2147483647 20 2147483647 20 1 0 fifo
t_run ACCEPT "refactor = INT_MAX" 2 2147483647 20 20 2147483647 1 0 edf
t_run ACCEPT "compiles = INT_MAX" 2 2147483647 20 20 20 2147483647 0 fifo
t_run ACCEPT "tout INT_MAX" 2147483647 2147483647 2147483647 2147483647 2147483647 2147483647 2147483647 fifo
t_run ACCEPT "nb_coders = INT_MAX (malloc impossible ?)" 2147483647 1000 20 20 20 2 0 edf
t_run BURN "cooldown = INT_MAX -> burnout" 2 300 50 50 50 2 2147483647 fifo
t_run BURN "cooldown = INT_MAX -> burnout edf" 2 300 50 50 50 2 2147483647 edf

# ============================================================================
section "5. Simulations qui DOIVENT reussir (matrice de combinaisons)"
if [ "$MODE" = "quick" ]; then
	L_N="2 3 5"; L_C="20"; L_D="0 30"; L_R="0 30"; L_K="0 40"; L_Q="1 3"
else
	L_N="2 3 4 5 7 10"; L_C="20 60"; L_D="0 30"; L_R="0 30"; L_K="0 40"; L_Q="1 3"
fi
for n in $L_N; do for s in fifo edf; do for c in $L_C; do for d in $L_D; do
for r in $L_R; do for k in $L_K; do for q in $L_Q; do
	t_run OK "N=$n $s comp=$c deb=$d ref=$r cool=$k req=$q" "$n" 4000 "$c" "$d" "$r" "$q" "$k" "$s"
done; done; done; done; done; done; done

# ============================================================================
section "6. Burnout GARANTI (le programme doit afficher 'burned out' a l'heure)"
for s in fifo edf; do
	t_run BURN "$s burnout=1ms" 2 1 100 100 100 3 0 "$s"
	t_run BURN "$s burnout < compile (3 coders, 1 compile)" 3 100 200 200 200 1 0 "$s"
	t_run BURN "$s burnout < compile (5 coders)" 5 50 100 100 100 1 0 "$s"
	t_run BURN "$s burnout < cycle (10 coders)" 10 100 50 50 50 3 0 "$s"
	t_run BURN "$s burnout < cycle (3 coders)" 3 100 50 50 50 2 0 "$s"
	t_run BURN "$s burnout < cycle (2 coders)" 2 100 100 100 100 2 0 "$s"
	t_run BURN "$s 2 coders serialises" 2 300 200 200 200 5 0 "$s"
	t_run BURN "$s cooldown trop grand" 2 500 100 100 100 5 600 "$s"
	t_run BURN "$s 4 coders burnout 150" 4 150 100 200 200 3 0 "$s"
	t_run BURN "$s 5 coders burnout 100" 5 100 200 200 200 3 0 "$s"
	t_run BURN "$s 7 coders burnout 199" 7 199 200 100 100 2 0 "$s"
	t_run BURN "$s 50 coders burnout 30" 50 30 100 50 50 2 0 "$s"
done

# ============================================================================
section "7. Cas limites ambigus (doit terminer proprement : succes OU burnout valide)"
r=1
while [ $r -le "$REPEAT" ]; do
	for s in fifo edf; do
		t_run ANY "$s 4 600 200x3 req5 (#$r)" 4 600 200 200 200 5 0 "$s"
		t_run ANY "$s 4 800 200x3 req5 (#$r)" 4 800 200 200 200 5 0 "$s"
		t_run ANY "$s 5 800 200x3 req7 (#$r)" 5 800 200 200 200 7 0 "$s"
		t_run ANY "$s 5 600 200x3 req4 (#$r)" 5 600 200 200 200 4 0 "$s"
		t_run ANY "$s 2 410 200x3 req5 (#$r)" 2 410 200 200 200 5 0 "$s"
		t_run ANY "$s 3 400 100x3 req5 (#$r)" 3 400 100 100 100 5 0 "$s"
		t_run ANY "$s 3 650 200x3 cool100 (#$r)" 3 650 200 200 200 5 100 "$s"
		t_run ANY "$s 4 800 200x3 cool100 (#$r)" 4 800 200 200 200 5 100 "$s"
		t_run ANY "$s 10 400 100x3 req3 (#$r)" 10 400 100 100 100 3 0 "$s"
		t_run ANY "$s 6 1 1 1 1 3 0 (#$r)" 6 1 1 1 1 3 0 "$s"
	done
	r=$((r + 1))
done

# ============================================================================
section "8. Montee en charge"
L_BIG="50 100 200"
[ "$MODE" = "quick" ] && L_BIG="50 100"
[ "$MODE" = "stress" ] && L_BIG="50 100 200 500 1000"
for n in $L_BIG; do for s in fifo edf; do
	t_run OK "$n coders $s" "$n" 30000 10 10 10 2 0 "$s"
done; done
t_run OK "100 coders cooldown" 100 30000 10 10 10 2 5 fifo
t_run OK "101 coders (impair)" 101 30000 10 10 10 2 0 edf

# ============================================================================
section "9. Repetitions anti data-race / deadlock (x$REPEAT)"
r=1
while [ $r -le "$REPEAT" ]; do
	for s in fifo edf; do
		t_run OK "2 coders $s #$r" 2 4000 30 30 30 4 0 "$s"
		t_run OK "3 coders $s #$r" 3 4000 30 30 30 4 0 "$s"
		t_run OK "5 coders $s #$r" 5 4000 30 30 30 4 5 "$s"
		t_run OK "8 coders $s #$r" 8 4000 10 10 10 6 0 "$s"
		t_run BURN "burnout 3 coders $s #$r" 3 100 200 200 200 1 0 "$s"
		t_run BURN "burnout 2 coders $s #$r" 2 300 200 200 200 5 0 "$s"
	done
	r=$((r + 1))
done

# ============================================================================
section "10. CAS EXTREMES"

MAXDUR=""
ULIM_V=""
NL='
'
# t_fast MAX_MS KIND LABEL args... : comme t_run + le process doit finir en MAX_MS
t_fast() { MAXDUR=$1; shift; t_run "$@"; MAXDUR=""; }
# t_mem KB KIND LABEL args... : comme t_run sous 'ulimit -v KB'
t_mem() { ULIM_V=$1; shift; t_run "$@"; ULIM_V=""; }

# t_io closed|full LABEL args... : stdout ferme (>&-) ou plein (/dev/full)
t_io()
{
	mode=$1; label=$2; shift 2
	TOTAL=$((TOTAL + 1)); REASON=""; T_USED=${T_OVERRIDE:-$TIMEOUT}
	t0=$(now_ms)
	if [ "$HAVE_TIMEOUT" -eq 1 ]; then
		if [ "$mode" = "closed" ]; then
			timeout -k 2 "$T_USED" "$BIN" "$@" >&- 2> "$ERR"
		else
			timeout -k 2 "$T_USED" "$BIN" "$@" > /dev/full 2> "$ERR"
		fi
	else
		if [ "$mode" = "closed" ]; then
			"$BIN" "$@" >&- 2> "$ERR"
		else
			"$BIN" "$@" > /dev/full 2> "$ERR"
		fi
	fi
	RC=$?
	DUR=$(( $(now_ms) - t0 ))
	chk_signal
	[ -n "$REASON" ] || case $RC in 0|1) : ;; *) fail "rc=$RC (attendu 0 ou 1)" ;; esac
	if [ -z "$REASON" ]; then
		PASS=$((PASS + 1)); printf '%b.%b' "$GRN" "$RST"
		log "[$TOTAL] PASS IO($mode) \"$label\" rc=$RC ${DUR}ms"
	else
		FAIL=$((FAIL + 1)); printf '%bF%b' "$RED" "$RST"
		printf '[%s] IO(%s) | %s | %s\n' "$TOTAL" "$mode" "$label" "$REASON" >> "$FAILED"
		printf '\n  %b[%s] FAIL%b %s: %s\n' "$RED" "$TOTAL" "$RST" "$label" "$REASON"
		log "[$TOTAL] FAIL IO($mode) \"$label\" rc=$RC ${DUR}ms raison: $REASON"
	fi
}

# --- 10a. Parsing : chaines geantes / formats tordus sur CHAQUE position
BIGNUM=$(head -c 5000 /dev/zero | tr '\0' '9')
BIGLET=$(head -c 5000 /dev/zero | tr '\0' 'a')
printf '%s\n' '-' '+' '++5' '5+' '0-1' '1-' '０' '１２' '5	' '	5' '2147483647 ' ' 2147483647' \
	'0.0' '.5' '5.' '-.5' '1e0' '0b1' '0o7' '007x' 'NaN' 'inf' 'null' '2147483647.' \
	'--' '- 5' '+ 5' '5 5' '5	5' '\5' '5\' '"5"' "'5'" '5%' '%d' '%s%s%s' '*' '~' \
	"$BIGNUM" "-$BIGNUM" "$BIGLET" > "$TMP/bad"
pos=1
for name in $names; do
	while IFS= read -r v; do
		reset_base
		eval "B$pos=\$v"
		run_base PARSE_ERR "extreme $name = '$(printf '%.40s' "$v")'"
	done < "$TMP/bad"
	pos=$((pos + 1))
done
reset_base; B1="5$NL"; run_base PARSE_ERR "nb_coders = '5\\n'"
reset_base; B1="${NL}5"; run_base PARSE_ERR "nb_coders = '\\n5'"
reset_base; B8="fifo$NL"; run_base PARSE_ERR "scheduler = 'fifo\\n'"
reset_base; B8="$BIGLET"; run_base PARSE_ERR "scheduler = 5000 x 'a'"
reset_base; B8="fifo$BIGLET"; run_base PARSE_ERR "scheduler = 'fifo' + 5000 x 'a'"
Z2=$(printf '%05000d' 2)
reset_base; B1=$Z2; run_base OK "nb_coders = 4999 zeros + 2 (valide)"
reset_base; B2=$(printf '%05000d' 1000); run_base OK "burnout = 4996 zeros + 1000 (valide)"
reset_base; B1=$(printf '%05000d' 0); run_base PARSE_ERR "nb_coders = 5000 zeros (=0)"

# --- 10b. Nombres de coders extremes
t_run NOTHING "INT_MAX coders, 0 compile (aucune allocation attendue)" 2147483647 1000 20 20 20 0 0 fifo
t_run NOTHING "INT_MAX coders, 0 compile edf" 2147483647 1000 20 20 20 0 0 edf
t_run NOTHING "100000 coders, 0 compile" 100000 1000 20 20 20 0 0 fifo
BIGN="1000"; [ "$MODE" = "quick" ] && BIGN="500"
for s in fifo edf; do
	t_run OK "$BIGN coders $s" "$BIGN" 30000 10 10 10 2 0 "$s"
	t_fast 4000 BURN "$BIGN coders burnout=200 compile=500 $s (arret rapide)" "$BIGN" 200 500 100 100 2 0 "$s"
done
t_fast 3000 BURN "10 coders burnout=1ms compile=500" 10 1 500 100 100 2 0 fifo
if [ "$MODE" = "stress" ]; then
	T_OVERRIDE=120
	for s in fifo edf; do
		t_run OK "2000 coders $s" 2000 60000 10 10 10 2 0 "$s"
		t_run GRACEFUL "5000 coders $s" 5000 60000 10 10 10 1 0 "$s"
		t_run GRACEFUL "10000 coders burnout=300 $s" 10000 300 500 100 100 2 0 "$s"
	done
	T_OVERRIDE=""
fi

# --- 10c. Durees minuscules / nulles
for n in 2 3 5 10 51; do for s in fifo edf; do
	t_run OK "N=$n compile=debug=refactor=1ms $s" "$n" 4000 1 1 1 5 0 "$s"
	t_run OK "N=$n compile=1 debug=refactor=0 $s" "$n" 4000 1 0 0 20 0 "$s"
	t_run ANY "N=$n TOUT a 1ms (burnout=1) $s" "$n" 1 1 1 1 3 0 "$s"
done; done
if [ "$MODE" != "quick" ]; then
	for s in fifo edf; do
		t_run OK "3 coders 1000 compiles de 1ms $s" 3 4000 1 1 1 1000 0 "$s"
		t_run OK "2 coders 1000 compiles de 1ms $s" 2 4000 1 1 1 1000 0 "$s"
	done
fi
t_run OK "cooldown = 1ms (4 coders)" 4 4000 20 20 20 3 1 fifo
t_run OK "cooldown = 1ms (4 coders) edf" 4 4000 20 20 20 3 1 edf

# --- 10d. Pile sur les frontieres (burnout vs cycle) - repete
rr=1
while [ $rr -le "$REPEAT" ]; do
	for s in fifo edf; do for b in 19 20 21 59 60 61 62; do
		t_run ANY "2 coders burnout=$b cycle=60 $s (#$rr)" 2 "$b" 20 20 20 4 0 "$s"
		t_run ANY "3 coders burnout=$b cycle=60 $s (#$rr)" 3 "$b" 20 20 20 4 0 "$s"
		t_run ANY "5 coders burnout=$b cycle=60 $s (#$rr)" 5 "$b" 20 20 20 3 0 "$s"
	done; done
	rr=$((rr + 1))
done

# --- 10e. Depassements d'entiers (echeance = dernier_repas + burnout)
for s in fifo edf; do
	t_run OK "burnout=INT_MAX, 5 compiles, 2 coders $s" 2 2147483647 20 20 20 5 0 "$s"
	t_run OK "burnout=INT_MAX, 5 compiles, 3 coders $s" 3 2147483647 20 20 20 5 0 "$s"
	t_run OK "burnout=INT_MAX, cooldown=1000, 2 coders $s" 2 2147483647 20 20 20 3 1000 "$s"
	t_run OK "burnout=INT_MAX-1, 4 coders $s" 4 2147483646 20 20 20 3 0 "$s"
done

# --- 10f. Sommeils geants : le burnout doit INTERROMPRE les attentes (pas de hang)
for s in fifo edf; do
	t_fast 2500 BURN "debug=INT_MAX, burnout=100 $s" 2 100 20 2147483647 20 3 0 "$s"
	t_fast 2500 BURN "refactor=INT_MAX, burnout=100 $s" 2 100 20 20 2147483647 3 0 "$s"
	t_fast 2500 BURN "compile=INT_MAX, burnout=100 $s" 2 100 2147483647 20 20 3 0 "$s"
	t_fast 2500 BURN "compile=INT_MAX, burnout=100 (5 coders) $s" 5 100 2147483647 20 20 3 0 "$s"
	t_fast 2500 BURN "cooldown=INT_MAX, burnout=100 $s" 3 100 20 20 20 3 2147483647 "$s"
	t_fast 2500 BURN "tout=INT_MAX sauf burnout=100 $s" 4 100 2147483647 2147483647 2147483647 3 2147483647 "$s"
done

# --- 10g. Arret rapide apres burnout (le process doit finir peu apres l'affichage)
for s in fifo edf; do
	t_fast 1500 BURN "2 coders arret rapide $s" 2 100 200 200 200 5 0 "$s"
	t_fast 1500 BURN "10 coders arret rapide $s" 10 100 50 50 50 3 0 "$s"
	t_fast 2500 BURN "50 coders arret rapide $s" 50 100 200 100 100 3 0 "$s"
done

# --- 10h. Ressources limitees (ulimit -v) : echec propre, jamais de crash/hang
if ( ulimit -v 100000 ) 2>/dev/null && [ -z "$PREFIX" ]; then
	for s in fifo edf; do
		t_mem 60000 GRACEFUL "200 coders sous 60 Mo $s" 200 30000 10 10 10 2 0 "$s"
		t_mem 100000 GRACEFUL "1000 coders sous 100 Mo $s" 1000 30000 10 10 10 2 0 "$s"
		t_mem 150000 GRACEFUL "5000 coders sous 150 Mo $s" 5000 30000 10 10 10 2 0 "$s"
	done
else
	echo " (ulimit -v indisponible ou valgrind actif : 10h ignoree)"
fi

# --- 10i. stdout ferme / plein
t_io closed "stdout ferme, 3 coders" 3 4000 20 20 20 3 0 fifo
t_io closed "stdout ferme, burnout" 3 100 200 200 200 1 0 edf
if [ -w /dev/full ]; then
	t_io full "stdout plein (/dev/full), 3 coders" 3 4000 20 20 20 3 0 fifo
	t_io full "stdout plein (/dev/full), burnout" 3 100 200 200 200 1 0 edf
fi

# --- 10j. Courses a l'arret : 2 coders, tout minuscule, tres repete
rr=1
RMAX=$((REPEAT * 5))
while [ $rr -le "$RMAX" ]; do
	t_run ANY "2 coders 1ms burnout=2 (#$rr)" 2 2 1 1 1 5 0 fifo
	t_run ANY "3 coders 1ms burnout=3 edf (#$rr)" 3 3 1 1 1 5 0 edf
	t_run ANY "2 coders 1ms burnout=1 (#$rr)" 2 1 1 0 0 5 0 edf
	rr=$((rr + 1))
done

# --- 10k. Frontiere EXACTE a burnout = 200 ms (le prochain repas tombe pile sur l'echeance)
# Chaque cas place l'instant "reprise possible" a 198..202 ms. Quelle que soit l'issue
# (succes ou burnout), l'heure affichee doit etre exacte (+-TOL) et sans burnout fantome.
rr=1
while [ $rr -le "$REPEAT" ]; do
	for s in fifo edf; do
		for c in 198 199 200 201 202; do
			t_run ANY "200ms: 2 coders compile=$c $s (#$rr)" 2 200 "$c" 0 0 3 0 "$s"
		done
		for c in 99 100 101; do
			t_run ANY "200ms: 2 coders 2xcompile=$c (#$rr) $s" 2 200 "$c" 0 0 4 0 "$s"
			t_run ANY "200ms: 4 coders 2xcompile=$c (#$rr) $s" 4 200 "$c" 0 0 4 0 "$s"
			t_run ANY "200ms: 2 coders compile=100 cooldown=$c (#$rr) $s" 2 200 100 0 0 3 "$c" "$s"
		done
		for c in 66 67 68; do
			t_run ANY "200ms: 3 coders 3xcompile=$c (#$rr) $s" 3 200 "$c" 0 0 4 0 "$s"
			t_run ANY "200ms: 5 coders 3xcompile=$c (#$rr) $s" 5 200 "$c" 0 0 4 0 "$s"
		done
		for dr in 74 75 76; do
			t_run ANY "200ms: 2 coders cycle=50+2x$dr (#$rr) $s" 2 200 50 "$dr" "$dr" 3 0 "$s"
			t_run ANY "200ms: 3 coders cycle=50+2x$dr (#$rr) $s" 3 200 50 "$dr" "$dr" 3 0 "$s"
		done
		t_run ANY "200ms: cycle=compile+debug+refactor=200 pile (#$rr) $s" 2 200 100 50 50 3 0 "$s"
		t_run ANY "200ms: cycle=200 pile, 7 coders (#$rr) $s" 7 200 20 90 90 3 0 "$s"
	done
	rr=$((rr + 1))
done
# garanti : aucun burnout fantome juste sous la limite
for s in fifo edf; do
	t_run OK "200ms: 2 coders compile=40 (marge) $s" 2 200 40 0 0 3 0 "$s"
	t_run OK "200ms: 3 coders compile=30 (marge) $s" 3 200 30 0 0 3 0 "$s"
	t_run OK "200ms: 4 coders compile=40 (marge) $s" 4 200 40 0 0 3 0 "$s"
	t_run OK "200ms: 5 coders compile=25 (marge) $s" 5 200 25 0 0 3 0 "$s"
	t_run OK "200ms: 2 coders cycle=30+60+60 (marge) $s" 2 200 30 60 60 3 0 "$s"
done
# garanti : burnout a 200 ms pile (reprise impossible avant l'echeance)
for s in fifo edf; do
	t_fast 1500 BURN "200ms: 2 coders compile=205 $s" 2 200 205 0 0 3 0 "$s"
	t_fast 1500 BURN "200ms: 2 coders compile=250 $s" 2 200 250 0 0 3 0 "$s"
	t_fast 1500 BURN "200ms: 3 coders compile=101 $s" 3 200 101 0 0 3 0 "$s"
	t_fast 1500 BURN "200ms: 2 coders cycle=100+150+150 $s" 2 200 100 150 150 3 0 "$s"
	t_fast 1500 BURN "200ms: 2 coders cooldown=250 $s" 2 200 50 0 0 3 250 "$s"
	t_fast 1500 BURN "200ms: 10 coders compile=101 $s" 10 200 101 0 0 3 0 "$s"
done

# --- 10l. MARGE de 200 ms : burnout = compile + debug + refactor + 200  =>  AUCUN burnout permis
# Avec 200 ms d'ecart entre l'echeance et la duree d'un cycle, il existe un ordonnancement
# sans burnout (jusqu'a N/2 coders compilent en parallele, au plus 3 tours de compile) :
# fifo comme edf doivent donc reussir. Chaque cas garde >= 40 ms de jeu theorique
# (condition : 3 x compile <= burnout - 40, soit compile <= debug + refactor... + 80).
if [ "$MODE" = "quick" ]; then L_MN="2 3 5"; L_MP="50:0 50:60"; else L_MN="2 3 4 5 7 10 51"; L_MP="20:0 50:0 20:60 50:60 100:60"; fi
for n in $L_MN; do for s in fifo edf; do for p in $L_MP; do
	c=${p%%:*}; dr=${p##*:}
	b=$((c + dr + dr + 200))
	t_run OK "marge 200ms: N=$n $s compile=$c debug=refactor=$dr burnout=$b" "$n" "$b" "$c" "$dr" "$dr" 4 0 "$s"
done; done; done
# cas types, repetes (pire cas : 2 coders serialises, anneaux impairs)
rr=1
while [ $rr -le "$REPEAT" ]; do
	for s in fifo edf; do
		t_run OK "marge 200ms: 2 coders compile=100 burnout=500 $s (#$rr)" 2 500 100 100 100 6 0 "$s"
		t_run OK "marge 200ms: 3 coders compile=100 burnout=500 $s (#$rr)" 3 500 100 100 100 6 0 "$s"
		t_run OK "marge 200ms: 5 coders compile=100 burnout=500 $s (#$rr)" 5 500 100 100 100 6 0 "$s"
		t_run OK "marge 200ms: 2 coders compile=100 debug=refactor=0 burnout=300 $s (#$rr)" 2 300 100 0 0 6 0 "$s"
		t_run OK "marge 200ms: 3 coders compile=60 debug=refactor=0 burnout=260 $s (#$rr)" 3 260 60 0 0 6 0 "$s"
		t_run OK "marge 200ms: 4 coders compile=50 cooldown=20 burnout=250 $s (#$rr)" 4 250 50 0 0 6 20 "$s"
	done
	rr=$((rr + 1))
done

# ============================================================================
if [ "$VALGRIND" = "1" ]; then
	section "11. Valgrind (memcheck + leaks) et Helgrind (data races)"
	if ! command -v valgrind >/dev/null 2>&1; then
		echo "valgrind introuvable : section ignoree"
		log "valgrind absent"
	else
		SAVE_TOL=$TOL; TOL=3000; T_OVERRIDE=300
		for tool in "--leak-check=full --show-leak-kinds=all --errors-for-leak-kinds=all" "--tool=helgrind" "--tool=drd"; do
			PREFIX="valgrind -q --error-exitcode=42 $tool"
			t_run PARSE_ERR "vg parse -4" -4 600 200 200 200 5 0 edf
			t_run PARSE_ERR "vg 1 coder" 1 600 200 200 200 5 0 fifo
			t_run PARSE_ERR "vg usage" 1 2 3
			t_run NOTHING "vg 0 compile" 4 600 200 200 200 0 0 fifo
			for s in fifo edf; do
				t_run OK "vg 2 coders $s" 2 20000 30 30 30 3 0 "$s"
				t_run OK "vg 3 coders $s" 3 20000 30 30 30 3 0 "$s"
				t_run OK "vg 5 coders $s cool" 5 20000 30 30 30 3 10 "$s"
				t_run BURN "vg burnout $s" 3 300 500 500 500 1 0 "$s"
				t_run BURN "vg burnout 2 coders $s" 2 800 300 300 300 5 0 "$s"
			done
		done
		PREFIX=""; TOL=$SAVE_TOL; T_OVERRIDE=""
	fi
fi

# ============================================================================
printf '\n\n%b== RESUME ==%b\n' "$BLD" "$RST"
printf 'Total : %s   %bOK : %s%b   %bEchecs : %s%b\n' "$TOTAL" "$GRN" "$PASS" "$RST" "$RED" "$FAIL" "$RST"
{
	echo ""
	echo "=============== RESUME ==============="
	echo "total=$TOTAL pass=$PASS fail=$FAIL"
} >> "$LOG"
if [ "$FAIL" -gt 0 ]; then
	printf '%bTests en echec :%b\n' "$RED" "$RST"
	cat "$FAILED"
	{ echo "--- echecs ---"; cat "$FAILED"; } >> "$LOG"
fi
printf 'Log detaille : %s\n' "$LOG"
[ "$FAIL" -eq 0 ] && exit 0
exit 1
