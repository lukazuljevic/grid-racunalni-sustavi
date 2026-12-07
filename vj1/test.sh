#!/usr/bin/env bash
# Vjezba 1: provjere iz poglavlja "Demonstracija" u uputama.
# Pokretanje: ./vj1/test.sh   (VM grs-debian mora biti pokrenut, Adapter 1 = NAT)
set -u  # bez pipefail: "| grep -q" inace zna javiti lazni neuspjeh (SIGPIPE)
VM=grs-debian
OK=0; FAIL=0
ok()   { echo "  ✅ $1"; OK=$((OK+1)); }
fail() { echo "  ❌ $1"; FAIL=$((FAIL+1)); }
check() { local opis="$1"; shift; if "$@" >/dev/null 2>&1; then ok "$opis"; else fail "$opis"; fi; }
r() { ssh -o BatchMode=yes -o ConnectTimeout=5 grs-debian "$@"; }

echo "== Postavke u VirtualBoxu =="
INFO=$(VBoxManage showvminfo $VM --machinereadable)
grep -q '^memory=2048' <<<"$INFO" && ok "RAM 2048 MB" || fail "RAM 2048 MB"
grep -q '^cpus=2' <<<"$INFO" && ok "2 procesora" || fail "2 procesora"
grep -q '^nic1="nat"' <<<"$INFO" && ok "Adapter 1: NAT" || fail "Adapter 1: NAT"
grep -q '^nic2="hostonly"' <<<"$INFO" && ok "Adapter 2: Host-only" || fail "Adapter 2: Host-only"

echo "== Mreza u VM-u =="
check "SSH kljucem s domacina (bez lozinke)" r true
check "hostname = grs-debian" bash -c '[ "$(ssh -o BatchMode=yes grs-debian hostname)" = grs-debian ]'
check "enp0s3 ima 10.0.2.15 (NAT)" bash -c 'ssh -o BatchMode=yes grs-debian ip -4 a show enp0s3 | grep -q 10.0.2.15'
check "enp0s8 ima adresu iz 192.168.56.0/24 (Host-only)" bash -c 'ssh -o BatchMode=yes grs-debian ip -4 a show enp0s8 | grep -q "inet 192.168.56."'
check "zadana ruta preko 10.0.2.2 (enp0s3)" bash -c 'ssh -o BatchMode=yes grs-debian ip route | grep -q "default via 10.0.2.2 dev enp0s3"'
check "ping debian.org" r ping -c 3 -W 3 debian.org
check "curl -I https://www.debian.org" r curl -sfI https://www.debian.org

echo "== Snapshot =="
VBoxManage snapshot $VM list 2>/dev/null | grep -q 'cista-instalacija' && ok "postoji snapshot cista-instalacija" || fail "postoji snapshot cista-instalacija"

echo; echo "Rezultat: $OK ✅  /  $FAIL ❌"
[ $FAIL -eq 0 ]
