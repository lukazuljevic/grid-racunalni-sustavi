#!/usr/bin/env bash
# Vjezba 2, korak 8: WireGuard tunel domacin (10.10.10.2) <-> grs-router (10.10.10.1).
# Privatni kljuc domacina ostaje samo u /etc/wireguard/grs-router.conf (root, 600).
set -euo pipefail
P="$(cd "$(dirname "$0")/.." && pwd)"
R() { ssh -o BatchMode=yes grs-router "$@"; }
ETHER3=$(R ':put [/ip address get [find interface=ether3] address]' | tr -d '\r' | cut -d/ -f1)
echo "ether3 routera: $ETHER3"

echo "== 8.1 WireGuard sucelje na routeru (router sam generira kljuceve) =="
R '/interface wireguard add name=wg-grupa listen-port=13231 comment="VPN za udaljeni pristup"' || true
R '/ip address add address=10.10.10.1/24 interface=wg-grupa comment="VPN"' || true
ROUTER_PUB=$(R ':put [/interface wireguard get wg-grupa public-key]' | tr -d '\r')
echo "javni kljuc routera: $ROUTER_PUB"

echo "== 8.2 Tunel na domacinu =="
if ! sudo test -f /etc/wireguard/grs-router.conf; then
  HOST_PRIV=$(wg genkey)
  sudo install -m 600 /dev/null /etc/wireguard/grs-router.conf
  sudo tee /etc/wireguard/grs-router.conf >/dev/null <<EOF
[Interface]
PrivateKey = $HOST_PRIV
Address = 10.10.10.2/24

[Peer]
PublicKey = $ROUTER_PUB
Endpoint = $ETHER3:13231
AllowedIPs = 10.10.10.0/24, 192.168.88.0/24
EOF
fi
HOST_PUB=$(sudo awk '/PrivateKey/{print $3}' /etc/wireguard/grs-router.conf | wg pubkey)
echo "javni kljuc domacina: $HOST_PUB"
# kopija konfiguracije za dokumentaciju, BEZ privatnog kljuca
sudo sed 's/^PrivateKey = .*/PrivateKey = <privatni kljuc domacina, samo u \/etc\/wireguard>/' \
  /etc/wireguard/grs-router.conf > "$P/vj2/wg/grs-router.conf"

echo "== 8.3 Domacin kao peer na routeru =="
R "/interface wireguard peers add interface=wg-grupa public-key=\"$HOST_PUB\" allowed-address=10.10.10.2/32 comment=\"domacin (laptop)\"" || true

echo "== Aktivacija tunela =="
sudo wg-quick up grs-router 2>/dev/null || true
sudo wg show grs-router
