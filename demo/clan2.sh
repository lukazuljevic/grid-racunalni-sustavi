#!/usr/bin/env bash
# Clan 2: zone i vatrozid (vjezba 3) te pohrana (vjezba 4). Oko 3,5 minute.
# Dodatne stavke (samo ako profesor pita) su u ./demo/dodatno.sh
source "$(dirname "$0")/zajednicko.sh"
UREDNIK="$(tajna NAS_UREDNIK_PASS)"; GOST="$(tajna NAS_GOST_PASS)"
naslov "ČLAN 2 · Zone, vatrozid i pohrana (vježbe 3 i 4)" \
       "Prije: VM-ovi i VPN upaljeni."

korak "Oznaka VLAN-a 20 (tcpdump na IoT-u dok ga Debian pinga)"
reci "Debian i IoT su na istom virtualnom kabelu, ali u različitim mrežama: IoT okvire označava brojem 20 (802.1Q)."
opis "hvatamo okvire na IoT-u dok ga Debian pinga: svaki nosi oznaku vlan 20"
prikazi iot "sudo tcpdump -e -n -i enp0s3 -c 4 icmp"
prikazi debian "ping -c 2 iot.grs.lan"
if pitaj; then
  izvrsi iot "sudo timeout 15 tcpdump -e -n -i enp0s3 -c 4 icmp" 2>/dev/null &
  sleep 3; izvrsi debian "ping -c 2 iot.grs.lan" >/dev/null; wait
fi
reci "U ispisu 'ethertype 802.1Q ... vlan 20'. VirtualBoxov switch ne zna za VLAN-ove, pa oznaku dodaje sam VM (sučelje enp0s3.20)."

korak "Politika zona: Debian -> IoT radi, IoT -> Debian ne radi"
opis "servisi -> IoT: dopušteno"
na debian "ping -c 2 -W 2 iot.grs.lan"
opis "IoT -> servisi: vatrozid odbacuje"
na iot "ping -n -c 2 -W 2 debian.grs.lan"
reci "Postoji samo pravilo 'servisi -> IoT'. Odgovor IoT-a prolazi kao postojeća veza (vatrozid sa stanjem)."
reci "Kad IoT sam započne vezu, za nju nema pravila i pada na 'sve ostalo -> drop'. Preuzeti IoT ne može napasti servise."

korak "Pravila vatrozida i brojači"
opis "pravila redom (prvo podudaranje odlučuje) i koliko je paketa pogodilo koje"
na router "/ip firewall filter print stats"
reci "Čita se odozgo, prvo podudaranje odlučuje. Prvo 'postojeće veze', zadnje 'sve ostalo -> drop'."
reci "input štiti sam router, forward štiti uređaje iza njega. Brojači pokazuju koliko je paketa pogodilo koje pravilo."
reci "Pravila smo dodavali u Safe Modeu (Ctrl+X): ako se zaključamo, router sam poništi promjene. Rezerva je konzola VM-a."

korak "Web stranica Debiana kroz port 8080 (dst-nat)"
opis "router prosljeđuje 192.168.56.102:8080 na nginx Debiana (192.168.88.10:80)"
na laptop "xdg-open http://192.168.56.102:8080" "xdg-open http://192.168.56.102:8080 >/dev/null 2>&1"
reci "Router mijenja odredište 192.168.56.102:8080 u 192.168.88.10:80: odgovara nginx na Debianu ('Grupa 8')."

korak "NAS: slojevi pohrane (vježba 4)"
opis "dva diska od 8 GB spojena u RAID 1 polje md0"
na nas "lsblk -o NAME,SIZE,TYPE,MOUNTPOINT"
opis "stanje polja: [2/2] [UU] = oba diska rade"
na nas "cat /proc/mdstat"
opis "ext4 na polju, montiran pod /srv"
na nas "df -h /srv/dev-disk-by-uuid-*"
reci "Odozdo: dva diska od 8 GB -> RAID 1 polje md0 ([2/2] [UU] = oba rade) -> ext4 -> mapa 'podaci' -> SMB i NFS."
reci "RAID 1 preživi kvar jednog diska, ali nije backup: brisanje se zrcali na oba diska. Pravilo 3-2-1."

korak "SMB: urednik piše, gost ne smije"
opis "urednik smije pisati: stvori, pokaži i obriši datoteku"
na debian "smbclient //nas.grs.lan/podaci -U 'urednik%$UREDNIK' -c 'put /etc/hostname demo.txt; ls demo.txt; del demo.txt'"
opis "gost smije samo čitati: pisanje je odbijeno"
na debian "smbclient //nas.grs.lan/podaci -U 'gost%$GOST' -c 'put /etc/hostname gost.txt'"
reci "Gost je u grupi users koja po POSIX pravima smije pisati, ali Samba (Privileges) mu daje samo čitanje. Vrijedi strože."

korak "Kvar diska i obnova polja"
reci "Odspojili smo jedan disk: polje 'degraded' [2/1] [U_], podaci i dalje dostupni. Novi disk + Recover -> obnova -> [2/2] [UU]."
opis "spremljeno stanje polja dok je jedan disk bio odspojen: [2/1] [U_]"
na laptop "cat vj4/mdstat-kvar.txt | head -4"
opis "snimke zaslona iz OMV-a: polje degraded, zatim obnova na novi disk"
na laptop "xdg-open vj4/slike/omv-degraded.jpg; xdg-open vj4/slike/omv-recovering.jpg" \
          "xdg-open vj4/slike/omv-degraded.jpg >/dev/null 2>&1; xdg-open vj4/slike/omv-recovering.jpg >/dev/null 2>&1"
kraj
