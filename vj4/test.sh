#!/usr/bin/env bash
# Vjezba 4: tablica iz koraka 11 + "Provjera prije demonstracije".
# Pokretanje: ./vj4/test.sh   (router, Debian, NAS i IoT pokrenuti, WireGuard aktivan)
set -u  # bez pipefail: "| grep -q" inace zna javiti lazni neuspjeh (SIGPIPE)
P="$(cd "$(dirname "$0")/.." && pwd)"
ETHER3=192.168.56.102
GOST_PASS="$(grep '^NAS_GOST_PASS=' "$P/.tajne" | cut -d= -f2-)"
UREDNIK_PASS="$(grep '^NAS_UREDNIK_PASS=' "$P/.tajne" | cut -d= -f2-)"
PW="$(grep '^DEBIAN_PASS=' "$P/.tajne" | cut -d= -f2-)"
S() { printf '%s\n' "$PW"; }   # lozinka za sudo na VM-ovima (sudo -S cita je sa stdin)
OK=0; FAIL=0
ok()   { echo "  ✅ $1"; OK=$((OK+1)); }
fail() { echo "  ❌ $1"; FAIL=$((FAIL+1)); }
radi()   { local o="$1"; shift; if "$@" >/dev/null 2>&1; then ok "$o"; else fail "$o"; fi; }
neradi() { local o="$1"; shift; if "$@" >/dev/null 2>&1; then fail "$o (prolazi, a ne smije)"; else ok "$o"; fi; }
D() { ssh -o BatchMode=yes -o ConnectTimeout=5 grs-debian "$@"; }
N() { ssh -o BatchMode=yes -o ConnectTimeout=5 grs-nas "$@"; }
I() { ssh -o BatchMode=yes -o ConnectTimeout=5 grs-iot "$@"; }

echo "== Promet unutar zone i prema internetu =="
D ip route get 192.168.88.20 | grep -qv ' via ' && ok "Debian -> NAS izravno (nema 'via')" || fail "Debian -> NAS izravno"
D ip route get 1.1.1.1 | grep -q 'via 192.168.88.1' && ok "Debian -> internet preko routera" || fail "Debian -> internet preko routera"

echo "== Tablica testova (korak 11) =="
radi   "web sucelje NAS-a: http://$ETHER3:8081" bash -c "curl -s --max-time 5 http://$ETHER3:8081 | grep -qi openmediavault"
radi   "web na Debianu: http://$ETHER3:8080"    bash -c "curl -s --max-time 5 http://$ETHER3:8080 | grep -q 'Grupa 8'"
radi   "SMB s pravom pisanja (urednik ls)"      D "smbclient //nas.grs.lan/podaci -U 'urednik%$UREDNIK_PASS' -c ls"
radi   "SMB samo za citanje (gost put -> ACCESS_DENIED)" bash -c "ssh -o BatchMode=yes grs-debian \"smbclient //nas.grs.lan/podaci -U 'gost%$GOST_PASS' -c 'put /etc/hostname g.txt'\" 2>&1 | grep -q ACCESS_DENIED"
radi   "NFS montiran iz /etc/fstab (ls /mnt/nfs)" bash -c "ssh -o BatchMode=yes grs-debian 'findmnt -n /mnt/nfs && ls /mnt/nfs'"
neradi "IoT -> NAS (ping nas.grs.lan)"          I ping -c 2 -W 2 nas.grs.lan
neradi "IoT -> NAS SMB port 445"                I 'timeout 3 bash -c "</dev/tcp/192.168.88.20/445"'
radi   "stanje polja [2/2] [UU]"                bash -c "ssh -o BatchMode=yes grs-nas cat /proc/mdstat | grep -q '\[2/2\] \[UU\]'"

echo "== Provjera prije demonstracije =="
N ip -4 a | grep -q '192.168.88.20/' && ok "NAS ima 192.168.88.20" || fail "NAS ima 192.168.88.20"
S | N 'sudo -S -p "" mdadm --detail /dev/md[0-9]* 2>/dev/null' | grep -qE 'State : +clean *$' && ok "mdadm: State clean" || fail "mdadm: State clean"
D 'ls -ln /mnt/nfs/nfs-test.txt' | grep -q ' 1001 *100 ' && ok "NFS: vlasnik prikazan brojem 1001 100 (all_squash)" || fail "NFS: vlasnik 1001 100"
D 'test -f /mnt/nfs/prije-kvara.txt && test -f /mnt/nfs/tijekom-kvara.txt' && ok "datoteke prije-kvara i tijekom-kvara preživjele" || fail "datoteke iz pokusa kvara"
for s in grs-router:router-vjezba4 grs-debian:debian-vjezba4 grs-nas:nas-vjezba4; do
  VBoxManage snapshot "${s%%:*}" list 2>/dev/null | grep -q "${s##*:}" && ok "snapshot ${s##*:}" || fail "snapshot ${s##*:}"
done

echo; echo "Rezultat: $OK ✅  /  $FAIL ❌"
[ $FAIL -eq 0 ]
