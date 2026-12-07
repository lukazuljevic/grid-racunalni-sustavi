# Zajednicke funkcije za demo skripte (ucitava ih clan1.sh, clan2.sh, clan3.sh).
# Svaka naredba se prvo ISPISE, a izvrsi tek kad pritisnete Enter.
#   Enter = pokreni   s = preskoci   q = kraj
P="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$P"
tajna() { grep "^$1=" "$P/.tajne" | cut -d= -f2-; }
PW="$(tajna DEBIAN_PASS)"     # sudo lozinka na VM-ovima (sudo je trazi, skripta je upise sama)

B=$'\e[1m'; C=$'\e[36m'; Y=$'\e[33m'; G=$'\e[32m'; D=$'\e[2m'; X=$'\e[0m'
N=0

# Na obrani se vide samo naslovi koraka, naredbe i njihov ispis.
# Natuknice "Reci:" i upute vide se samo pri vjezbanju: PROBA=1 ./demo/clan1.sh
naslov() {
  clear
  echo "${B}$1${X}"
  if [ -n "${PROBA:-}" ]; then
    echo "$2"; echo
    echo "PROBA: vide se natuknice. Enter = pokreni · s = preskoci · q = kraj"
  fi
}
korak() { N=$((N+1)); echo; echo "${B}${C}━━━ $N. $1${X}"; }
reci()  { [ -n "${PROBA:-}" ] && echo "${Y}  Reci:${X} $*"; return 0; }
opis()  { echo "  ${D}# $*${X}"; }   # kratki opis naredbe, vidi se uvijek (kao komentar u shellu)
prikazi() { printf '  %s[%s]$%s %s\n' "$G" "$1" "$X" "$2"; }

# pitaj: 0 = pokreni, 1 = preskoci (DEMO_AUTO=1 pokrece sve bez cekanja, za probu)
pitaj() {
  [ -n "${DEMO_AUTO:-}" ] && return 0
  local o; read -r -p "  ▶ " o </dev/tty
  case "$o" in
    q|Q) echo "Kraj."; exit 0 ;;
    s|S) echo "  (preskoceno)"; return 1 ;;
  esac
  return 0
}

# izvrsi <racunalo> <naredba>: laptop, router, debian, nas ili iot
izvrsi() {
  local h="$1" c="$2"
  case "$h" in
    laptop)
      if [ -n "${DEMO_AUTO:-}" ] && [[ "$c" == *xdg-open* ]]; then echo "  (proba: preglednik se ne otvara)"; return; fi
      bash -c "$c" ;;
    router) ssh -n -o BatchMode=yes -o ConnectTimeout=5 grs-router "$c" | tr -d '\r' ;;
    *)
      if [[ "$c" == *"sudo "* ]]; then   # lozinku za sudo posaljemo na stdin
        local s="sudo -S -p '' "          # preko varijable, jer bi bash u ${c/…/…} pojeo navodnike
        printf '%s\n' "$PW" | ssh -o BatchMode=yes -o ConnectTimeout=5 "grs-$h" "${c/sudo /$s}"
      else
        ssh -n -o BatchMode=yes -o ConnectTimeout=5 "grs-$h" "$c"
      fi ;;
  esac
}

# na <racunalo> <naredba koja se prikazuje> [stvarna naredba, ako se razlikuje (npr. s lozinkom)]
na() { prikazi "$1" "$2"; pitaj || return 0; izvrsi "$1" "${3:-$2}"; }

odbrojavanje() {
  local s="$1"
  [ -n "${DEMO_AUTO:-}" ] && { sleep "$s"; return; }
  for ((i=s; i>0; i--)); do printf '\r  cekam %2d s ' "$i"; sleep 1; done; printf '\r              \r'
}

kraj() { echo; echo "${B}Gotovo.${X}"; }
