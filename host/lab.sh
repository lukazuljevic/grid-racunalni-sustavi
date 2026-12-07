#!/usr/bin/env bash
# Paljenje i gasenje cijele okoline (4 VM-a + WireGuard VPN).
#   ./host/lab.sh up          upali sve: router, VPN, NAS, Debian, IoT (tim redom)
#   ./host/lab.sh down        ugasi sve: IoT, Debian, NAS, router, VPN (obrnutim redom)
#   ./host/lab.sh status      stanje VM-ova i VPN-a
#   ./host/lab.sh vpn [up|down]   samo VPN (bez argumenta: prebaci)
#   ./host/lab.sh satovi      poravnaj sat NAS-a i routera s laptopom (radi se i u 'up')
#
# Zasto ovaj redoslijed: router daje mrezu svima, VPN treba router, Debian pri pokretanju
# montira NFS s NAS-a (pa NAS mora biti gore prije Debiana), a senzor salje na Debian.
set -euo pipefail
TUNEL=grs-router
ETHER3=192.168.56.102
VMOVI=(grs-router grs-nas grs-debian grs-iot)   # redoslijed paljenja; gasi se obrnuto

vm_radi()   { VBoxManage list runningvms | grep -q "\"$1\""; }
vpn_radi()  { ip link show "$TUNEL" >/dev/null 2>&1; }
ssh_radi()  { ssh -o BatchMode=yes -o ConnectTimeout=3 "$1" true >/dev/null 2>&1; }

# cekaj <opis> <sekunde> <naredba...>: ponavlja naredbu dok ne uspije
cekaj() {
  local opis="$1" max="$2"; shift 2
  echo -n "  cekam $opis"
  for _ in $(seq "$max"); do
    if "$@" >/dev/null 2>&1; then echo " ok"; return 0; fi
    echo -n "."; sleep 1
  done
  echo " NIJE USPJELO (nakon $max s)"; return 1
}

pokreni_vm() {
  if vm_radi "$1"; then echo "$1 vec radi."; else echo "Pokrecem $1..."; VBoxManage startvm "$1" --type headless >/dev/null; fi
}

vpn_up() {
  if vpn_radi; then echo "VPN je vec upaljen."; return; fi
  vm_radi grs-router || { echo "Router ne radi: prvo ./host/lab.sh up"; exit 1; }
  cekaj "router na $ETHER3" 60 ping -c1 -W1 "$ETHER3"
  sudo wg-quick up "$TUNEL" 2>/dev/null
  echo "VPN upaljen."
}

vpn_down() {
  if ! vpn_radi; then echo "VPN je vec ugasen."; return; fi
  sudo wg-quick down "$TUNEL" 2>/dev/null
  echo "VPN ugasen."
}

# Satovi: ako je laptop bio uspavan ili je VM nastavljen iz spremljenog stanja, sat VM-a zaostaje.
# Debian i IoT se sami isprave (systemd-timesyncd), ali chrony na NAS-u veliku razliku ne preskace
# (makestep samo pri pokretanju), a router nema NTP. Zato ih poravnamo s laptopom.
satovi() {
  local pw; pw="$(grep '^DEBIAN_PASS=' "$(dirname "$0")/../.tajne" | cut -d= -f2-)"
  printf '%s\n' "$pw" | ssh -o BatchMode=yes grs-nas 'sudo -S -p "" chronyc makestep' >/dev/null 2>&1 \
    && echo "  sat NAS-a poravnat" || echo "  sat NAS-a NIJE poravnat"
  ssh -n -o BatchMode=yes grs-router "/system clock set date=$(date -u +%F) time=$(date -u +%T)" >/dev/null 2>&1 \
    && echo "  sat routera poravnat (UTC)" || echo "  sat routera NIJE poravnat"
}

up() {
  pokreni_vm grs-router
  vpn_up
  pokreni_vm grs-nas
  cekaj "NAS (ssh grs-nas)" 180 ssh_radi grs-nas
  pokreni_vm grs-debian
  cekaj "Debian (ssh grs-debian)" 180 ssh_radi grs-debian
  pokreni_vm grs-iot
  cekaj "IoT (ssh grs-iot)" 180 ssh_radi grs-iot
  satovi
  echo
  status
  echo
  echo "Provjera cijele arhitekture: ./testovi/arhitektura.sh"
}

ugasi_vm() {
  if ! vm_radi "$1"; then echo "$1 je vec ugasen."; return; fi
  echo "Gasim $1..."
  VBoxManage controlvm "$1" acpipowerbutton
  cekaj "da se $1 ugasi" 120 bash -c "! VBoxManage list runningvms | grep -q '\"$1\"'" \
    || echo "  $1 se nije ugasio sam. Na silu: VBoxManage controlvm $1 poweroff"
}

down() {
  for ((i=${#VMOVI[@]}-1; i>=0; i--)); do ugasi_vm "${VMOVI[i]}"; done
  vpn_down
}

status() {
  for vm in "${VMOVI[@]}"; do
    if vm_radi "$vm"; then printf '  %-11s radi\n' "$vm"; else printf '  %-11s ugasen\n' "$vm"; fi
  done
  if vpn_radi; then echo "  VPN         upaljen"; else echo "  VPN         ugasen"; fi
}

case "${1:-}" in
  up) up ;;
  down) down ;;
  status) status ;;
  satovi) satovi ;;
  vpn)
    case "${2:-toggle}" in
      up) vpn_up ;;
      down) vpn_down ;;
      toggle) if vpn_radi; then vpn_down; else vpn_up; fi ;;
      *) echo "Upotreba: $0 vpn [up|down]"; exit 1 ;;
    esac ;;
  *) sed -n '2,7p' "$0" | sed 's/^# \{0,1\}//'; exit 1 ;;
esac
