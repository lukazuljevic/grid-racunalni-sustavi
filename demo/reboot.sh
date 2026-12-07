#!/usr/bin/env bash
# Vjezba 5, stavka 7: usluge systemd-a same se dignu nakon ponovnog pokretanja. Oko 2 minute.
#   ./demo/reboot.sh        ponovno pokrene IoT i Debian (senzor i sakupljac)
#   ./demo/reboot.sh iot    samo IoT (senzor), kao u uputama
source "$(dirname "$0")/zajednicko.sh"
DEB_CSV='"$(ls /mnt/nfs/senzori/*.csv | tail -n 1)"'
if [ "${1:-}" = "iot" ]; then VM=(iot); else VM=(iot debian); fi

BOOT=/proc/sys/kernel/random/boot_id   # mijenja se pri svakom paljenju
declare -A STARI

# ceka da se VM javi na SSH s novim boot_id, tj. da se stvarno ponovno upalio (najvise 3 minute)
cekaj() {
  local h="$1" t=0 b
  while :; do
    b="$(ssh -n -o BatchMode=yes -o ConnectTimeout=3 "grs-$h" cat $BOOT 2>/dev/null)"
    [ -n "$b" ] && [ "$b" != "${STARI[$h]}" ] && break
    [ $t -ge 180 ] && { echo "  grs-$h se ne javlja ni nakon 3 min (vidi 'Ako nešto zapne' u demo-tjedan7.md)"; return 1; }
    printf '\r  cekam grs-%s ... %3d s ' "$h" "$t"; sleep 3; t=$((t+3))
  done
  printf '\r  grs-%s se javio nakon %d s      \n' "$h" "$t"
}

naslov "REBOOT · usluge se same pokreću nakon ponovnog pokretanja (vježba 5)" \
       "Prije: VM-ovi i VPN upaljeni. Ponovno se pokreću: ${VM[*]}."

korak "Prije: usluge su enabled i rade"
opis "enabled = pokreće se pri paljenju (WantedBy=multi-user.target), active = radi sada"
na iot "systemctl is-enabled senzor; systemctl is-active senzor; uptime -s"
[[ " ${VM[*]} " == *" debian "* ]] && na debian "systemctl is-enabled sakupljac; systemctl is-active sakupljac; uptime -s"
reci "enable je napravio poveznicu u multi-user.target.wants, pa systemd pokreće uslugu pri svakom paljenju. uptime -s je vrijeme paljenja: nakon reboota mora biti novije."

korak "Ponovno pokretanje"
opis "nitko nakon toga ne pokreće programe ručno"
prikazi "${VM[0]}" "sudo systemctl reboot   (${VM[*]})"
if pitaj; then
  for h in "${VM[@]}"; do
    STARI[$h]="$(izvrsi "$h" "cat $BOOT")"
    izvrsi "$h" "sudo systemctl reboot" >/dev/null 2>&1; echo "  grs-$h: reboot"
  done
  sleep 5
  for h in "${VM[@]}"; do cekaj "$h"; done
  sleep 10   # usluge trebaju par sekundi nakon SSH-a (sakupljac ceka NFS)
fi
reci "Dok se VM-ovi pale: senzor čeka mrežu (After=network-online.target), a sakupljač i NFS mapu (RequiresMountsFor=/mnt/nfs)."

korak "Nakon: usluge rade same"
opis "novo vrijeme paljenja, a usluga je active"
na iot "uptime -s; systemctl status senzor --no-pager -n 2"
[[ " ${VM[*]} " == *" debian "* ]] && na debian "uptime -s; systemctl status sakupljac --no-pager -n 2"
reci "Vrijeme paljenja je novo, a usluge rade iako ih nitko nije pokrenuo. Restart=on-failure ih digne i ako se sruše."

korak "Mjerenja opet stižu na NAS"
opis "senzor objavljuje svakih 10 s"
na iot "journalctl -q -u senzor -f -n 2      (10 s)" "timeout 10 journalctl -q -u senzor -f -n 2"
opis "zadnji redci CSV-a na NAS-u (gledano s Debiana): vremena su od nakon reboota"
na debian "tail -n 3 <najnoviji CSV>" "tail -n 3 $DEB_CSV"
reci "Cijeli lanac radi bez ičijeg pokretanja: senzor -> Mosquitto -> sakupljač -> NFS -> RAID na NAS-u."
kraj
