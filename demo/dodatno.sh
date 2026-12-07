#!/usr/bin/env bash
# Dodatne stavke: pokrecu se samo ako profesor pita o necemu sto nije u glavnom toku.
# Izbornik: upisite broj stavke i Enter (m = popis, q = kraj). Stavka se pokrene odmah.
#   ./demo/dodatno.sh        izbornik
#   ./demo/dodatno.sh 5      odmah pokreni stavku 5
source "$(dirname "$0")/zajednicko.sh"
pitaj() { return 0; }   # broj stavke je vec potvrda, bez dodatnog Entera za svaku naredbu

NASLOVI=(
  "Postavke VM-a (Debian)"                          # 1  clan 1
  "Licenca routera"                                 # 2  clan 1
  "Torch: NAT uživo na ether1"                      # 3  clan 1
  "Cijela konfiguracija routera (/export)"          # 4  clan 1
  "IoT ne može do NAS-a"                            # 5  clan 2
  "Upravljanje routerom samo s laptopa"             # 6  clan 2
  "Web sučelje OMV-a (:8081)"                       # 7  clan 2
  "NFS: mapa s NAS-a na Debianu"                    # 8  clan 2
  "Usluge systemd-a (senzor, sakupljac)"            # 9  clan 3
  "Završna provjera cijele arhitekture (13 testova)" # 10 clan 3
)

s1() {
  opis "RAM, CPU i mreža Debiana; od vježbe 2 je u internoj mreži 'lan' iza routera"
  na laptop "VBoxManage showvminfo grs-debian --machinereadable | grep -E '^(memory|cpus|nic1|intnet1)='"
  reci "Debian: 2 GB RAM, 2 CPU. U vježbi 1 imao je NAT (internet) + Host-only (SSH s laptopa); od vježbe 2 je iza routera u mreži 'lan'."
}
s2() {
  opis "probna licenca p1: bez nje CHR ograničava brzinu na 1 Mbit/s"
  na router "/system license print"
  reci "Probna licenca p1: bez nje CHR ograničava brzinu na 1 Mbit/s."
}
s3() {
  opis "promet na ether1 dok Debian pinga debian.org: izlazi s adresom routera (NAT)"
  prikazi router "/tool torch interface=ether1   (dok Debian pinga debian.org)"
  izvrsi debian "ping -c 6 -i 0.5 debian.org" >/dev/null &
  izvrsi router "/tool torch interface=ether1 duration=4s" | tail -6; wait
  reci "Promet Debiana izlazi na ether1 s adresom routera (10.0.2.15): to je NAT."
}
s4() {
  opis "cijela konfiguracija routera kao tekst"
  na router "/export"
}
s5() {
  opis "IoT pokušava SMB na NAS-u (port 445): vatrozid odbacuje"
  na iot "timeout 3 bash -c '</dev/tcp/192.168.88.20/445' && echo otvoreno || echo 'blokirano (nema odgovora)'"
  reci "IoT -> NAS ide kroz router, a vatrozid IoT-u ne dopušta započeti vezu prema servisima."
}
s6() {
  opis "SSH na router iz zone servisa: ne prolazi (smije samo DNS, DHCP, ping)"
  na debian "ssh -T -o ConnectTimeout=5 -o BatchMode=yes admin@router.grs.lan"
  opis "s laptopa preko ether3: radi"
  na laptop "ssh grs-router /system identity print"
}
s7() {
  opis "OMV: Storage -> Multiple Device, File Systems, Shared Folders, Users -> Privileges"
  na laptop "xdg-open http://192.168.56.102:8081" "xdg-open http://192.168.56.102:8081 >/dev/null 2>&1"
  reci "Lozinka admina je OMV_ADMIN_PASS u .tajne."
}
s8() {
  opis "mapa 'podaci' s NAS-a montirana na Debianu preko NFS-a"
  na debian "grep nfs /etc/fstab; findmnt /mnt/nfs"
  opis "vlasnik 1001 = urednik na NAS-u (all_squash)"
  na debian "ls -ln /mnt/nfs/senzori | tail -3"
  reci "all_squash sve što Debian zapiše pretvara u urednika. NFS pušta samo Debianovu adresu; Debian -> NAS ne ide kroz vatrozid, pa se NAS štiti sam."
}
s9() {
  opis "senzor radi kao systemd usluga, pokreće se sam pri paljenju"
  na iot "systemctl status senzor --no-pager -n 0"
  opis "sakupljac: radi kao student, sam se ponovno digne, čeka NFS"
  na debian "grep -E 'User|Restart|RequiresMountsFor' /etc/systemd/system/sakupljac.service"
}
s10() {
  opis "13 testova iz tablice koraka 11: što mora raditi radi, što ne smije ne prolazi"
  na laptop "./testovi/arhitektura.sh"
}

popis() {
  echo
  echo "${B}Dodatno${X}"
  local i clan
  for i in "${!NASLOVI[@]}"; do
    case $i in 0) clan=1 ;; 4) clan=2 ;; 8) clan=3 ;; *) clan= ;; esac
    [ -n "$clan" ] && echo "  ${D}član $clan${X}"
    printf '  %2d. %s\n' $((i+1)) "${NASLOVI[$i]}"
  done
}

pokreni() {
  local n="$1"
  if [[ "$n" =~ ^[0-9]+$ ]] && [ "$n" -ge 1 ] && [ "$n" -le ${#NASLOVI[@]} ]; then
    N=$((n-1)); korak "${NASLOVI[$((n-1))]}"; "s$n"
  else
    echo "  nema stavke '$n'"
  fi
}

if [ -n "${1:-}" ]; then pokreni "$1"; exit; fi
if [ -n "${DEMO_AUTO:-}" ]; then   # proba: sve stavke redom
  for n in $(seq 1 ${#NASLOVI[@]}); do pokreni "$n"; done; kraj; exit
fi

clear; popis
while true; do
  echo; read -r -p "  Stavka (m = popis, q = kraj): " o </dev/tty || exit 0
  case "$o" in
    q|Q) exit 0 ;;
    m|M|"") popis ;;
    *) pokreni "$o" ;;
  esac
done
