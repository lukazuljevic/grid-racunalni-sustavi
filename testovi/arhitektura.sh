#!/usr/bin/env bash
# Vjezba 5, korak 11: provjera cijele arhitekture iz vjezbi 1-5 (tablica za rezime u tjednu 6).
# Pokretanje: ./testovi/arhitektura.sh            (svi VM-ovi pokrenuti, WireGuard aktivan)
#             ./testovi/arhitektura.sh --reboot   (zadnji test stvarno ponovno pokrene Debian i IoT)
set -u  # bez pipefail: "| grep -q" inace zna javiti lazni neuspjeh (SIGPIPE)
P="$(cd "$(dirname "$0")/.." && pwd)"
ETHER3=192.168.56.102
GOST_PASS="$(grep '^NAS_GOST_PASS=' "$P/.tajne" | cut -d= -f2-)"
PW="$(grep '^DEBIAN_PASS=' "$P/.tajne" | cut -d= -f2-)"
S() { printf '%s\n' "$PW"; }   # lozinka za sudo na VM-ovima (sudo -S cita je sa stdin)
OK=0; FAIL=0
ok()   { echo "  ✅ $1"; OK=$((OK+1)); }
fail() { echo "  ❌ $1"; FAIL=$((FAIL+1)); }
radi()   { local o="$1"; shift; if "$@" >/dev/null 2>&1; then ok "$o"; else fail "$o"; fi; }
neradi() { local o="$1"; shift; if "$@" >/dev/null 2>&1; then fail "$o (prolazi, a ne smije)"; else ok "$o"; fi; }
R() { ssh -n -o BatchMode=yes -o ConnectTimeout=5 grs-router "$@" | tr -d '\r'; }
D() { ssh -o BatchMode=yes -o ConnectTimeout=5 grs-debian "$@"; }
N() { ssh -o BatchMode=yes -o ConnectTimeout=5 grs-nas "$@"; }
I() { ssh -o BatchMode=yes -o ConnectTimeout=5 grs-iot "$@"; }
cekaj() { until ssh -o ConnectTimeout=3 -o BatchMode=yes "$1" true 2>/dev/null; do sleep 3; done; }

echo "== Vjezba 1, 2"
radi   "[1,2] SSH u Debian kroz VPN (student@192.168.88.10)" ssh -o BatchMode=yes -o ConnectTimeout=5 student@192.168.88.10 true
radi   "[2] internet iz zone servisa (Debian: ping debian.org)" D ping -c 2 -W 3 debian.org
radi   "[2] internet iz IoT zone (IoT: ping debian.org)"       I ping -c 2 -W 3 debian.org
echo "== Vjezba 3"
neradi "[3] IoT -> servisi (IoT: ping debian.grs.lan)"         I ping -c 2 -W 2 debian.grs.lan
radi   "[3] web Debiana: http://$ETHER3:8080"                 bash -c "curl -s --max-time 5 http://$ETHER3:8080 | grep -q 'Grupa 8'"
echo "== Vjezba 4"
radi   "[4] web sucelje NAS-a: http://$ETHER3:8081"           bash -c "curl -s --max-time 5 http://$ETHER3:8081 | grep -qi openmediavault"
radi   "[4] stanje polja [2/2] [UU]"                          bash -c "ssh -o BatchMode=yes grs-nas cat /proc/mdstat | grep -q '\[2/2\] \[UU\]'"
radi   "[4] SMB samo za citanje (gost put -> ACCESS_DENIED)"  bash -c "ssh -o BatchMode=yes grs-debian \"smbclient //nas.grs.lan/podaci -U 'gost%$GOST_PASS' -c 'put /etc/hostname g.txt'\" 2>&1 | grep -q ACCESS_DENIED"
echo "== Vjezba 5"
# zadnji redak najnovije CSV datoteke (jedna datoteka po danu, ime = datum, pa je zadnja po abecedi najnovija)
ZADNJI='tail -n 1 "$(ls /mnt/nfs/senzori/*.csv | tail -n 1)"'
PRIJE=$(D "$ZADNJI"); sleep 11; POSLIJE=$(D "$ZADNJI")
[ -n "$POSLIJE" ] && [ "$PRIJE" != "$POSLIJE" ] && ok "[5] mjerenja stizu na NAS (novi redak za 10 s: ${POSLIJE%%,*})" || fail "[5] mjerenja stizu na NAS"
radi   "[5] anonimni klijent odbijen (not authorised)"        bash -c "ssh -o BatchMode=yes grs-debian 'timeout 5 mosquitto_sub -h debian.grs.lan -t \"#\" -C 1' 2>&1 | grep -q 'not authorised'"
neradi "[5] IoT -> NAS (port 445)"                            I 'timeout 3 bash -c "</dev/tcp/192.168.88.20/445"'
[ "$(R ':put [/ip firewall filter get [find comment="FWD: IoT -> MQTT"] packets]')" -gt 0 ] 2>/dev/null \
  && ok "[5] brojac pravila \"FWD: IoT -> MQTT\" > 0" || fail "[5] brojac pravila \"FWD: IoT -> MQTT\" > 0"
if [ "${1:-}" = "--reboot" ]; then
  echo "  (ponovno pokrecem Debian i IoT ...)"
  S | D 'sudo -S -p "" systemctl reboot' 2>/dev/null; S | I 'sudo -S -p "" systemctl reboot' 2>/dev/null; sleep 15
  cekaj grs-debian; cekaj grs-iot; sleep 10
  OPIS="nakon ponovnog pokretanja"
else
  OPIS="enabled + active (za pravi reboot: --reboot)"
fi
[ "$(D 'systemctl is-enabled sakupljac; systemctl is-active sakupljac' | tr '\n' ' ')" = "enabled active " ] \
  && [ "$(I 'systemctl is-enabled senzor; systemctl is-active senzor' | tr '\n' ' ')" = "enabled active " ] \
  && ok "[5] usluge sakupljac i senzor: $OPIS" || fail "[5] usluge sakupljac i senzor: $OPIS"

echo; echo "Rezultat: $OK ✅  /  $FAIL ❌"
[ $FAIL -eq 0 ]
