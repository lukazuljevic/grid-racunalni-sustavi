# Prezentacija u tjednu 7: cjelovita arhitektura (grupa 8)

Upute traže:
- da grupa **uživo** predstavi okolinu u stanju snapshotova `*-vjezba5`,
- da **svaki član objasni jedan dio**.

Pitanja mogu biti postavljena **bilo kome i iz bilo koje vježbe 1–5**, pa svatko mora proći sve bilješke (`vjezba1.md` … `vjezba5.md`), a ne samo svoj dio.

## Prije dolaska (15 minuta ranije)
1. Laptop na struju. Pokrenuti VM-ove redom: router, NAS, Debian, IoT (vidi README).
2. `sudo wg-quick up grs-router` (ako tunel nije gore).
3. `./testovi/arhitektura.sh`: svih 13 testova mora proći. Ako nešto ne prolazi, popravak je u "Ako nešto zapne" na dnu.
4. Otvoriti unaprijed:
   - Chrome: `http://192.168.56.102:8080` i `http://192.168.56.102:8081` (prijava u OMV),
   - WinBox na 192.168.56.102,
   - 4 terminala: `ssh grs-debian`, `ssh grs-iot`, `ssh grs-nas`, `ssh grs-router`.

## Cijela arhitektura na jednoj slici (uvod, 1 minuta, govori član 1)
Slika za projektor: `demo/topologija.svg` (otvara je prvi korak `./demo/clan1.sh`). Ispod je ista stvar kao tekst.
```
                    Internet
                       │ (NAT VirtualBoxa)
                    ether1
 DOMAĆIN ── ether3 ─ grs-router (MikroTik CHR) ─ wg-grupa 10.10.10.1 ◄── WireGuard s domaćina
 192.168.56.1   .56.102  │  :8080 → Debian web   :8081 → NAS web
                       ether2 (trunk, mreža "lan")
          ┌──────────────┴──────────────┐
  ZONA SERVISI 192.168.88.0/24      ZONA IoT · VLAN 20 · 192.168.20.0/24
  grs-debian .10  nginx, Mosquitto,  grs-iot .20.30  senzor.py
                  sakupljač    ◄──────── samo TCP 1883 (MQTT)
  grs-nas    .20  OMV, RAID 1,
                  SMB, NFS  ◄── NFS ── sakupljač → podaci/senzori/*.csv
```
Politika vatrozida: IoT smije samo na internet i na MQTT kod Debiana. Servisi smiju u IoT. Upravljanje je samo s ether3 i kroz VPN.

## Podjela (svaki ~5 minuta)

**Naredbe ne treba pamtiti:** svaki član pokreće svoju skriptu (`./demo/clan1.sh`, `clan2.sh`, `clan3.sh`). Na ekranu se vide samo koraci, naredbe i rezultati; Enter pokreće naredbu (`s` = preskoči, `q` = kraj). Što reći piše u šalabahteru u Claude dokumentu; za vježbanje kod kuće `PROBA=1 ./demo/clan1.sh` prikazuje i natuknice. Ukupno je 15 minuta s pitanjima: glavni koraci (6 + 7 + 6) traju oko 10 minuta s govorom, a ostatak ostaje za pitanja. Ako profesor pita nešto izvan glavnog toka, `./demo/dodatno.sh` pokaže numerirani popis od 10 dodatnih stavki (licenca, Torch, `/export`, IoT → NAS, OMV, NFS, systemd, završni test …): upišete broj i stavka se pokrene.

### Član 1: virtualizacija i mreža (vježbe 1 i 2)
Pojmovi: hipervizor tipa 1/2, VM vs. kontejner, snapshot, NAT, DHCP, DNS, VPN/WireGuard, CHR licenca.
1. VirtualBox: 4 VM-a, postavke jednog (RAM, CPU, adapteri), snapshotovi (`VBoxManage snapshot grs-debian list`).
2. Topologija (slika gore) i uloga svakog sučelja routera: WinBox, pa `/ip address print`.
3. `/ip dhcp-server lease print`: statičke dodjele (.10, .20, .20.30); `/ip dns static print`.
4. NAT pokus: na Debianu `ping debian.org`. Zatim `/ip firewall nat disable [find action=masquerade]`, pa ping staje. Zatim `enable`.
5. VPN: `ssh grs-debian` kroz tunel, `sudo wg-quick down grs-router`, ssh više ne radi, `up`.
6. `/system license print` daje `level: p1`.

### Član 2: zone, vatrozid i pohrana (vježbe 3 i 4)
Pojmovi: VLAN/802.1Q, trunk, zone, stateful vatrozid, input/forward, prvo podudaranje, Safe Mode, dst-nat; NAS/SAN, RAID, paritet, SMB/NFS, all_squash, 3-2-1.
1. Na IoT-u `sudo tcpdump -e -n -i enp0s3 -c 4 icmp`, dok Debian radi `ping -c 2 iot.grs.lan`. Pokazati oznaku `vlan 20`.
2. `/ip firewall filter print`: redoslijed pravila, "postojeće veze" prve, "sve ostalo" zadnje. Objasniti Safe Mode.
3. Debian → `ping iot.grs.lan` radi; IoT → `ping debian.grs.lan` ne radi. S Debiana `ssh admin@router.grs.lan` daje timeout.
4. Preglednik `:8080` ("Grupa 8") i `:8081` (OMV).
5. NAS slojevi: na NAS-u `lsblk`, `cat /proc/mdstat` (`[2/2] [UU]`), `df -h`. U OMV-u: Multiple Device, File Systems, Shared Folders, Privileges.
6. SMB: `smbclient //nas.grs.lan/podaci -U urednik` piše, a `-U gost -c "put /etc/hostname g.txt"` daje `ACCESS_DENIED`.
7. NFS: `findmnt /mnt/nfs`, `ls -ln /mnt/nfs`, gdje je vlasnik `1001 100` (all_squash).
8. Kvar diska: pokazati snimke zaslona `vj4/slike/omv-degraded.jpg` i `omv-recovering.jpg` te `vj4/mdstat-*.txt`. Uživo samo ako ima vremena (vidi upozorenje dolje).

### Član 3: IoT i razmjena poruka (vježba 5) + završna provjera
Pojmovi: slojevi IoT-a, objavi-pretplati, tema i `+`/`#`, QoS 0/1/2, zadržana poruka, oporuka, keepalive, trajna sesija, autentikacija/autorizacija/šifriranje, najmanje ovlasti, systemd, MQTT vs. Kafka.
1. Tok podataka senzor → posrednik → sakupljač → NAS i zašto je otvoren **samo port 1883** (dijagram u `vjezba5.md`).
2. Uživo:
   - IoT: `journalctl -u senzor -f`,
   - NAS: `tail -f /srv/dev-disk-by-uuid-*/podaci/senzori/*.csv` (novi redak svakih 10 s).
3. Prava:
   - `mosquitto_sub -h debian.grs.lan -t "#"` daje `not authorised`,
   - `senzor` se pretplati i ništa ne dobiva.
4. Router: `/ip firewall filter print stats where comment="FWD: IoT -> MQTT"`, brojač > 0.
5. Pokus 10a:
   - u drugom terminalu `mosquitto_sub … -t "senzori/+/status" -v` (odmah pokaže zadržani `online`),
   - `sudo systemctl stop sakupljac; date -u`, minuta, `start`,
   - `tail -12 /mnt/nfs/senzori/*.csv` pokazuje da nema rupe.
6. Pokus 10b: na IoT-u `sudo systemctl stop senzor` daje `offline` odmah, a `start` daje `online`.
7. `systemctl status senzor` / `sakupljac` (enabled, active, `User=student`). Reboot uživo: `./demo/reboot.sh` (IoT i Debian, ~2 min) ili `./demo/reboot.sh iot` (samo IoT, kao u uputama).
8. Završno: `./testovi/arhitektura.sh` pred svima, 13 ✅.

Lozinke MQTT korisnika (za `-P`) su u `.tajne`: `MQTT_SENZOR_PASS`, `MQTT_SAKUPLJAC_PASS`.

## Ako nešto zapne
| Simptom | Popravak |
|---|---|
| `ssh grs-debian` ne radi s domaćina | `sudo wg-quick up grs-router`; router se možda još pokreće (pričekati 20 s) |
| `/mnt/nfs` prazan na Debianu | NAS je kasnio: na Debianu `sudo mount -a`, pa `sudo systemctl restart sakupljac` |
| CSV ne raste | `systemctl status sakupljac` (Debian) i `systemctl status senzor` (IoT); `journalctl -u … -n 30` |
| OMV traži prijavu | `admin`, lozinka `OMV_ADMIN_PASS` iz `.tajne` |
| Nakon odspajanja diska polje je `inactive` (Debian 13) | na NAS-u `sudo mdadm --run /dev/md0`, pa mount i restart nfs/smbd (vidi `vjezba4.md`) |
| Nešto je potpuno pokvareno | ugasiti VM, `VBoxManage snapshot <vm> restore <ime>-vjezba5`, pokrenuti |

**Upozorenje za kvar diska uživo:** odspajanje diska mijenja stanje VM-a. Nakon pokusa vratiti `nas-vjezba5` (snapshot) ili napraviti Recover. Zato je sigurnije pokazati snimke zaslona.

## Najčešća pitanja (brzi podsjetnik; detalji u bilješkama)
- Zašto IoT u zasebnoj zoni? Najslabija karika. Preuzeti uređaj ne smije doći do servisa (vježbe 3 i 5).
- Zašto promet Debian → NAS ne ide kroz vatrozid? Ista mreža, izravno kroz switch. NAS se štiti sam (vježba 4).
- Zašto "FWD: prosljeđeni portovi" ima brojač 0? Posjet :8080 s domaćina prvo pogodi "upravljanje → sve zone" (ether3) (vježba 3).
- Zašto RAID nije backup? Briše i ransomware zrcali na oba diska; pravilo 3-2-1 (vježba 4).
- Zašto se nije izgubilo mjerenje? Trajna sesija + QoS 1 + stalni client_id (vježba 5).
