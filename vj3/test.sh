#!/usr/bin/env bash
# Vjezba 3: tablica testova iz koraka 8 + "Provjera prije demonstracije".
# Pokretanje: ./vj3/test.sh   (grs-router, grs-debian, grs-iot pokrenuti, WireGuard aktivan)
set -u  # bez pipefail: "| grep -q" inace zna javiti lazni neuspjeh (SIGPIPE)
P="$(cd "$(dirname "$0")/.." && pwd)"
ETHER3=192.168.56.102
PW="$(grep '^DEBIAN_PASS=' "$P/.tajne" | cut -d= -f2-)"
S() { printf '%s\n' "$PW"; }   # lozinka za sudo na VM-ovima (sudo -S cita je sa stdin)
OK=0; FAIL=0
ok()   { echo "  ✅ $1"; OK=$((OK+1)); }
fail() { echo "  ❌ $1"; FAIL=$((FAIL+1)); }
radi()   { local o="$1"; shift; if "$@" >/dev/null 2>&1; then ok "$o"; else fail "$o"; fi; }
neradi() { local o="$1"; shift; if "$@" >/dev/null 2>&1; then fail "$o (prolazi, a ne smije)"; else ok "$o"; fi; }
R() { ssh -n -o BatchMode=yes -o ConnectTimeout=5 grs-router "$@" | tr -d '\r'; }
D() { ssh -o BatchMode=yes -o ConnectTimeout=5 grs-debian "$@"; }
I() { ssh -o BatchMode=yes -o ConnectTimeout=5 grs-iot "$@"; }

echo "== Brojaci na nulu =="
R '/ip firewall filter reset-counters-all' && echo "  reset-counters-all"

echo "== Tablica testova (korak 8) =="
radi   "internet iz servisa (Debian: ping debian.org)"       D ping -c 2 -W 3 debian.org
radi   "internet iz IoT-a (IoT: ping debian.org)"            I ping -c 2 -W 3 debian.org
radi   "servisi -> IoT (Debian: ping iot.grs.lan)"           D ping -c 2 -W 2 iot.grs.lan
neradi "IoT -> servisi (IoT: ping debian.grs.lan)"           I ping -c 2 -W 2 debian.grs.lan
neradi "upravljanje iz servisa (Debian: ssh admin@router.grs.lan)" D ssh -o ConnectTimeout=5 -o BatchMode=yes -o StrictHostKeyChecking=no admin@router.grs.lan true
neradi "upravljanje iz IoT-a (IoT: ssh admin@192.168.20.1)"  I ssh -o ConnectTimeout=5 -o BatchMode=yes -o StrictHostKeyChecking=no admin@192.168.20.1 true
radi   "upravljanje s domacina (WinBox port 8291 na ether3)" timeout 3 bash -c "</dev/tcp/$ETHER3/8291"
radi   "VPN: ssh student@192.168.88.10 kroz tunel"           D true
radi   "prosljedeni port: http://$ETHER3:8080 (Grupa 8)"     bash -c "curl -s --max-time 5 http://$ETHER3:8080 | grep -q 'Grupa 8'"

echo "== Provjera prije demonstracije =="
D ip -4 a show enp0s3 | grep -q '192.168.88.10/' && ok "Debian ima 192.168.88.10" || fail "Debian ima 192.168.88.10"
I ip -4 a show enp0s3.20 | grep -q '192.168.20.30/' && ok "IoT ima 192.168.20.30 (enp0s3.20)" || fail "IoT ima 192.168.20.30"
[ "$(R ':put [:len [/ip dhcp-server lease find where dynamic]]')" = "0" ] && ok "obje dodjele su staticke (bez D)" || fail "obje dodjele su staticke"
[ "$(R ':put [:len [/ip firewall filter find where invalid]]')" = "0" ] && ok "nema neispravnih pravila" || fail "nema neispravnih pravila"
TCP=$(S | I 'sudo -S -p "" timeout 10 tcpdump -e -n -i enp0s3 -c 1 icmp 2>/dev/null' & sleep 2; D ping -c 1 iot.grs.lan >/dev/null; wait)
grep -q 'vlan 20' <<<"$TCP" && ok "tcpdump na IoT-u vidi oznaku 802.1Q vlan 20" || fail "tcpdump na IoT-u vidi oznaku vlan 20"

echo "== Brojaci nakon testova (print stats) =="
STATS=$(R '/ip firewall filter print stats without-paging')
echo "$STATS" > "$P/vj3/brojaci.txt"
paket() { R ":put [/ip firewall filter get [find comment=\"$1\"] packets]"; }
[ "$(paket 'IN: sve ostalo')" -gt 0 ] && ok "IN: sve ostalo > 0 (blokirani SSH na router)" || fail "IN: sve ostalo > 0"
[ "$(paket 'FWD: sve ostalo')" -gt 0 ] && ok "FWD: sve ostalo > 0 (blokirani IoT -> servisi)" || fail "FWD: sve ostalo > 0"
# Posjet :8080 s domacina ulazi na ether3, pa ga prvo propusti "FWD: upravljanje -> sve zone"
# (pravilo iznad "FWD: prosljedeni portovi"); zato brojimo njega. Vidi biljeske/vjezba3.md.
[ "$(paket 'FWD: upravljanje -> sve zone')" -gt 0 ] && ok "FWD: upravljanje -> sve zone > 0 (posjet :8080 s domacina)" || fail "FWD: upravljanje -> sve zone > 0"
echo "  (cijeli ispis u vj3/brojaci.txt)"

echo "== Snapshotovi =="
for s in grs-router:router-vjezba3 grs-debian:debian-vjezba3 grs-iot:iot-vjezba3; do
  VBoxManage snapshot "${s%%:*}" list 2>/dev/null | grep -q "${s##*:}" && ok "snapshot ${s##*:}" || fail "snapshot ${s##*:}"
done

echo; echo "Rezultat: $OK ✅  /  $FAIL ❌"
[ $FAIL -eq 0 ]
