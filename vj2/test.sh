#!/usr/bin/env bash
# Vjezba 2: provjere iz "Provjera prije demonstracije" + demo tocke.
# Pokretanje: ./vj2/test.sh   (grs-router i grs-debian pokrenuti)
set -u  # bez pipefail: "| grep -q" inace zna javiti lazni neuspjeh (SIGPIPE)
OK=0; FAIL=0
ok()   { echo "  ✅ $1"; OK=$((OK+1)); }
fail() { echo "  ❌ $1"; FAIL=$((FAIL+1)); }
check() { local opis="$1"; shift; if "$@" >/dev/null 2>&1; then ok "$opis"; else fail "$opis"; fi; }
R() { ssh -o BatchMode=yes -o ConnectTimeout=5 grs-router "$@" | tr -d '\r'; }
D() { ssh -o BatchMode=yes -o ConnectTimeout=5 grs-debian "$@"; }

echo "== Router =="
ADDR=$(R '/ip address print terse')
grep -q 'interface=ether1' <<<"$ADDR" && grep -q '10.0.2.15' <<<"$ADDR" && ok "ether1 (WAN) ima 10.0.2.15" || fail "ether1 (WAN) ima 10.0.2.15"
grep -q 'address=192.168.88.1/24.*interface=ether2' <<<"$ADDR" && ok "ether2 (LAN) ima 192.168.88.1/24" || fail "ether2 (LAN) ima 192.168.88.1/24"
grep -q 'address=192.168.56.*interface=ether3' <<<"$ADDR" && ok "ether3 (mgmt) ima adresu iz Host-only mreze" || fail "ether3 (mgmt) ima adresu iz Host-only mreze"
grep -q 'address=10.10.10.1/24.*interface=wg-grupa' <<<"$ADDR" && ok "wg-grupa ima 10.10.10.1/24" || fail "wg-grupa ima 10.10.10.1/24"
N=$(R '/ip route print count-only where dst-address=0.0.0.0/0 active')
[ "$N" = "1" ] && ok "samo jedna aktivna zadana ruta" || fail "samo jedna aktivna zadana ruta (ima: $N)"
R '/system license print' | grep -q 'level: p1' && ok "probna licenca aktivna (level: p1)" || fail "probna licenca aktivna (level: p1)"
R '/ip dhcp-server lease print terse' | grep -q 'host-name=grs-debian' && ok "Debian ima DHCP lease od routera" || fail "Debian ima DHCP lease od routera"
R '/ip firewall nat print terse' | grep -q 'action=masquerade' && ok "postoji NAT masquerade na ether1" || fail "postoji NAT masquerade na ether1"
check "WinBox port 8291 na ether3 dostupan s domacina" bash -c "timeout 3 bash -c '</dev/tcp/$(R ':put [/ip address get [find interface=ether3] address]' | cut -d/ -f1)/8291'"

echo "== VPN (WireGuard) =="
check "tunel aktivan na domacinu" sudo wg show grs-router
check "ping 10.10.10.1 (router kroz tunel)" ping -c 2 -W 2 10.10.10.1
check "SSH u Debian kroz tunel" D true
R '/interface wireguard peers print detail' | grep -q 'last-handshake' && ok "handshake s domacinom postoji" || fail "handshake s domacinom postoji"

echo "== Debian iza routera =="
check "Debian ima adresu iz 192.168.88.10-100" bash -c 'ssh -o BatchMode=yes grs-debian ip -4 a show enp0s3 | grep -qE "inet 192\.168\.88\.([1-9][0-9]|100)/"'
check "zadana ruta preko 192.168.88.1" bash -c 'ssh -o BatchMode=yes grs-debian ip route | grep -q "default via 192.168.88.1"'
check "ping 1.1.1.1 iz Debiana" D ping -c 2 -W 3 1.1.1.1
check "DNS: ping debian.org iz Debiana" D ping -c 2 -W 3 debian.org
check "curl -I https://www.debian.org iz Debiana" D curl -sfI https://www.debian.org

echo "== Snapshotovi =="
VBoxManage snapshot grs-router list 2>/dev/null | grep -q router-vjezba2 && ok "snapshot router-vjezba2" || fail "snapshot router-vjezba2"
VBoxManage snapshot grs-debian list 2>/dev/null | grep -q debian-vjezba2 && ok "snapshot debian-vjezba2" || fail "snapshot debian-vjezba2"

echo; echo "Rezultat: $OK ✅  /  $FAIL ❌"
[ $FAIL -eq 0 ]
