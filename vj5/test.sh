#!/usr/bin/env bash
# Vjezba 5: posrednik, prava, vatrozid, usluge i "Provjera prije rezimea u tjednu 6".
# Pokretanje: ./vj5/test.sh   (svi VM-ovi pokrenuti, WireGuard aktivan)
# Cijela arhitektura (vjezbe 1-5): ./testovi/arhitektura.sh
set -u  # bez pipefail: "| grep -q" inace zna javiti lazni neuspjeh (SIGPIPE)
P="$(cd "$(dirname "$0")/.." && pwd)"
SP="$(grep '^MQTT_SENZOR_PASS=' "$P/.tajne" | cut -d= -f2-)"
KP="$(grep '^MQTT_SAKUPLJAC_PASS=' "$P/.tajne" | cut -d= -f2-)"
PW="$(grep '^DEBIAN_PASS=' "$P/.tajne" | cut -d= -f2-)"
S() { printf '%s\n' "$PW"; }   # lozinka za sudo na VM-ovima (sudo -S cita je sa stdin)
OK=0; FAIL=0
ok()   { echo "  ✅ $1"; OK=$((OK+1)); }
fail() { echo "  ❌ $1"; FAIL=$((FAIL+1)); }
R() { ssh -n -o BatchMode=yes -o ConnectTimeout=5 grs-router "$@" | tr -d '\r'; }
D() { ssh -o BatchMode=yes -o ConnectTimeout=5 grs-debian "$@"; }
I() { ssh -o BatchMode=yes -o ConnectTimeout=5 grs-iot "$@"; }

echo "== Posrednik (koraci 2, 3)"
S | D 'sudo -S -p "" ss -tlnp' | grep -q '0.0.0.0:1883.*mosquitto' && ok "mosquitto slusa na 0.0.0.0:1883" || fail "mosquitto slusa na 0.0.0.0:1883"
D 'stat -c "%U %a" /etc/mosquitto/passwd /etc/mosquitto/acl' | grep -vq '^mosquitto 600$' && fail "passwd/acl: mosquitto 600" || ok "passwd i acl: vlasnik mosquitto, prava 600"
# pokusi s pravima: pretplata kao sakupljac, tri objave, smije stici samo prva
PRIMLJENO=$(D "timeout 6 mosquitto_sub -h debian.grs.lan -u sakupljac -P '$KP' -t 'senzori/test/#' -v" 2>&1 & sleep 2
  D "mosquitto_pub -h debian.grs.lan -u senzor -P '$SP' -t senzori/test/acl -m dopusteno"
  D "mosquitto_pub -h debian.grs.lan -u sakupljac -P '$KP' -t senzori/test/acl -m lazno"
  I "mosquitto_pub -h debian.grs.lan -u senzor -P '$SP' -t senzori/test/iot -m 'pozdrav iz VLAN-a 20'"
  wait)
grep -q 'senzori/test/acl dopusteno' <<<"$PRIMLJENO" && ok "senzor smije pisati pod senzori/" || fail "senzor smije pisati pod senzori/"
grep -q 'lazno' <<<"$PRIMLJENO" && fail "sakupljac NE smije pisati (poruka je stigla)" || ok "sakupljac ne smije pisati (poruka tiho odbacena)"
grep -q 'pozdrav iz VLAN-a 20' <<<"$PRIMLJENO" && ok "objava s IoT VM-a prolazi vatrozid (korak 5)" || fail "objava s IoT VM-a"
D "timeout 5 mosquitto_pub -h debian.grs.lan -t senzori/test -m anonimno" 2>&1 | grep -q 'not authorised' && ok "anonimni klijent: not authorised" || fail "anonimni klijent: not authorised"
D "timeout 4 mosquitto_sub -h debian.grs.lan -u senzor -P '$SP' -t 'senzori/#' -C 1" >/dev/null 2>&1 && fail "senzor NE smije citati" || ok "senzor ne smije citati (nista ne stize)"

echo "== Vatrozid (koraci 4, 5)"
POZ=$(R ':local i 0; :foreach r in=[/ip firewall filter find where chain=forward] do={:if ([/ip firewall filter get $r comment]="FWD: IoT -> MQTT") do={:put "mqtt $i"}; :if ([/ip firewall filter get $r comment]="FWD: sve ostalo") do={:put "ostalo $i"}; :set i ($i+1)}')
M=$(awk '/mqtt/{print $2}' <<<"$POZ"); S=$(awk '/ostalo/{print $2}' <<<"$POZ")
[ -n "$M" ] && [ -n "$S" ] && [ "$M" -lt "$S" ] && ok "\"FWD: IoT -> MQTT\" (#$M) je iznad \"FWD: sve ostalo\" (#$S)" || fail "redoslijed pravila"
[ "$(R ':put [/ip firewall filter get [find comment="FWD: IoT -> MQTT"] packets]')" -gt 0 ] 2>/dev/null && ok "brojac novog pravila > 0" || fail "brojac novog pravila > 0"
I 'ping -c 2 -W 2 debian.grs.lan' >/dev/null 2>&1 && fail "IoT -> Debian ping (prolazi)" || ok "IoT -> Debian ping: ne radi"
I 'timeout 3 bash -c "</dev/tcp/192.168.88.10/22"' >/dev/null 2>&1 && fail "IoT -> Debian SSH (prolazi)" || ok "IoT -> Debian SSH (22): ne radi"
I 'timeout 3 bash -c "</dev/tcp/192.168.88.20/2049"' >/dev/null 2>&1 && fail "IoT -> NAS NFS (prolazi)" || ok "IoT -> NAS NFS (2049): ne radi"

echo "== Provjera prije rezimea u tjednu 6"
[ "$(I 'systemctl is-enabled senzor; systemctl is-active senzor' | tr '\n' ' ')" = "enabled active " ] && ok "senzor: enabled, active" || fail "senzor: enabled, active"
[ "$(D 'systemctl is-enabled sakupljac; systemctl is-active sakupljac' | tr '\n' ' ')" = "enabled active " ] && ok "sakupljac: enabled, active" || fail "sakupljac: enabled, active"
I 'ps -o user= -C python3' | grep -q '^student' && ok "senzor radi kao student (ne root)" || fail "senzor radi kao student"
A=$(ssh -o BatchMode=yes grs-nas 'cat /srv/dev-disk-by-uuid-*/podaci/senzori/*.csv | wc -l'); sleep 11
B=$(ssh -o BatchMode=yes grs-nas 'cat /srv/dev-disk-by-uuid-*/podaci/senzori/*.csv | wc -l')
[ "$B" -gt "$A" ] && ok "CSV na NAS-u raste ($A -> $B redaka za 11 s)" || fail "CSV na NAS-u raste ($A -> $B)"
ssh -o BatchMode=yes grs-nas 'ls -l /srv/dev-disk-by-uuid-*/podaci/senzori/' | grep -q ' urednik users ' && ok "CSV na NAS-u pripada uredniku (all_squash)" || fail "CSV pripada uredniku"
D 'timeout 5 mosquitto_sub -h debian.grs.lan -u sakupljac -P "'"$KP"'" -t "senzori/+/status" -v -C 1' 2>/dev/null | grep -q 'status online' && ok "zadrzana poruka: status online" || fail "zadrzana poruka: status online"
for s in grs-router:router-vjezba5 grs-debian:debian-vjezba5 grs-iot:iot-vjezba5 grs-nas:nas-vjezba5; do
  VBoxManage snapshot "${s%%:*}" list 2>/dev/null | grep -q "Name: ${s##*:}\b" && ok "snapshot ${s##*:}" || fail "snapshot ${s##*:}"
done

echo; echo "Rezultat: $OK ✅  /  $FAIL ❌"
[ $FAIL -eq 0 ]
