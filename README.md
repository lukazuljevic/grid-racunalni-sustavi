# Grid računalni sustavi: auditorne vježbe (grupa 8)

Cijela infrastruktura radi na jednom laptopu (Fedora 43, VirtualBox 7.2). Vježbe se nadovezuju jedna na drugu: **VM-ove ne brisati** (trebaju do prezentacije u tjednu 7).

| Mapa | Sadržaj |
|---|---|
| `upute/` | PDF-ovi s Merlina (prezentacija i upute za svaku vježbu); **nisu u repou** (materijali kolegija) |
| `biljeske/` | **za učenje:** što smo napravili, zašto i odgovori na pitanja s prezentacije. `demo-tjedan7.md` je plan prezentacije. |
| `host/` | priprema laptopa (VirtualBox, KVM, Host-only mreža) |
| `vj1/` … `vj5/` | skripte, `.rsc` naredbe, datoteke iz uputa i `test.sh` za svaku vježbu |
| `demo/clan1.sh` … `clan3.sh`, `dodatno.sh` | **prezentacija u tjednu 7:** svaka naredba se ispiše, Enter je pokrene; `dodatno.sh` je izbornik za pitanja izvan glavnog toka; `demo/reboot.sh` pokaže da se usluge same dignu nakon reboota; `host/lab.sh up/down` pali i gasi sve |
| `testovi/arhitektura.sh` | tablica iz koraka 11 vježbe 5: cijela arhitektura (vježbe 1–5) |
| `preuzimanja/` | Debian ISO, CHR slika; **nije u repou**, skida ga `host/setup-host.sh` |
| `.tajne` | lozinke lab VM-ova i servisa (samo lokalno, chmod 600); **nije u repou**, predložak je `.tajne.primjer` |

## Stanje
- [x] Vježba 1: `grs-debian` (Debian 13, SSH ključem, snapshot)
- [x] Vježba 2: `grs-router` (MikroTik CHR: DHCP, DNS, NAT, WireGuard)
- [x] Vježba 3: VLAN 20, `grs-iot`, vatrozid, port 8080 (`vj3/test.sh` 20/20)
- [x] Vježba 4: `grs-nas` (OpenMediaVault, RAID 1, SMB, NFS) (`vj4/test.sh` 17/17)
- [x] Vježba 5: MQTT (Mosquitto), senzor, sakupljač (`vj5/test.sh` 22/22, `testovi/arhitektura.sh` 13/13)

Konačno stanje su snapshotovi `router-vjezba5`, `debian-vjezba5`, `iot-vjezba5` i `nas-vjezba5`.

## Adrese
| VM | Adresa | Ime | Uloga |
|---|---|---|---|
| grs-router | ether3 **192.168.56.102** (s domaćina), .88.1, .20.1, wg 10.10.10.1 | `router.grs.lan` | DHCP, DNS, NAT, vatrozid, WireGuard |
| grs-debian | 192.168.88.10 | `debian.grs.lan` | nginx (Grupa 8), Mosquitto, sakupljač |
| grs-nas | 192.168.88.20 | `nas.grs.lan` | OMV 8, RAID 1, SMB i NFS mapa `podaci` |
| grs-iot | 192.168.20.30 (VLAN 20) | `iot.grs.lan` | senzor |

S domaćina:
- `http://192.168.56.102:8080`: web Debiana,
- `http://192.168.56.102:8081`: OMV (`admin`, lozinka u `.tajne`).

## Pokretanje (redom kako upute traže)
```bash
VBoxManage startvm grs-router --type headless      # 1. router (pricekati ~20 s)
VBoxManage startvm grs-nas    --type headless      # 2. NAS
VBoxManage startvm grs-debian --type headless      # 3. Debian (montira NFS s NAS-a)
VBoxManage startvm grs-iot    --type headless      # 4. IoT (senzor se sam pokrene)
sudo wg-quick up grs-router                        # VPN do LAN-a i VLAN-a 20 (ako vec nije gore)
ssh grs-router | ssh grs-debian | ssh grs-nas | ssh grs-iot
```
- WinBox: `~/.local/bin/WinBox`, adresa 192.168.56.102, korisnik `admin`, lozinka u `.tajne`.
- `sudo` na VM-ovima traži lozinku korisnika `student` (`DEBIAN_PASS` u `.tajne`).
- Gašenje: `VBoxManage controlvm <vm> acpipowerbutton` ili `sudo poweroff` u VM-u. Router: `/system shutdown`.
- Gasiti obrnutim redom (IoT, Debian, NAS, router).

## Provjere
```bash
./testovi/arhitektura.sh            # cijela arhitektura (tablica za tjedan 6); --reboot = stvarno ponovno pokrene Debian i IoT
./vj5/test.sh                       # posrednik, prava, vatrozid, usluge, snapshotovi
./vj4/test.sh                       # NAS, SMB, NFS, RAID
./vj3/test.sh                       # VLAN, vatrozid, port 8080 (nuliranje brojaca vatrozida!)
```
`vj1/test.sh` i `vj2/test.sh` vrijede samo za stanje nakon tih vježbi (kasnije su Debian i mreža promijenjeni).
