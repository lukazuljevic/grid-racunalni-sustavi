# Vježba 4: Virtualizacija sustava za pohranu podataka

## Što smo napravili (u jednoj rečenici)
U zonu servisa smo dodali **NAS** `grs-nas` (Debian 13 + OpenMediaVault 8). Na njemu je:
- **RAID 1** od dva virtualna diska,
- datotečni sustav ext4 i dijeljena mapa `podaci`,
- dijeljenje preko **SMB-a** (urednik piše, gost samo čita) i **NFS-a** (samo za Debian, trajno montirano).

Namjerno smo "pokvarili" disk i pokazali da podaci preživljavaju, a polje se obnavlja.

## Topologija i adresni plan
```
Internet ── ether1 ─ grs-router ─ ether3 192.168.56.102 ── DOMAĆIN
                       │  :8080 → Debian (web) · :8081 → NAS (OMV web sučelje)
               ether2 = trunk ("lan")
      ┌────────────────┴───────────────┐
 ZONA SERVISI 192.168.88.0/24      ZONA IoT · VLAN 20
 grs-debian .10 (SMB/NFS klijent)  grs-iot .20.30  ──✕──> NAS: blokirano
 grs-nas    .20 (RAID 1, SMB, NFS)
```
| Uređaj | Adresa i ime |
|---|---|
| grs-nas | **192.168.88.20**, statički lease, `nas.grs.lan` |
| web sučelje NAS-a | `http://192.168.56.102:8081`, admin (lozinka u `.tajne`) |

| Disk (VDI) | Veličina | SATA port | Sada u VM-u | Namjena |
|---|---|---|---|---|
| grs-nas.vdi | 12 GB | 0 | sdc | Debian + OMV |
| grs-nas-podaci1.vdi | 8 GB | 2 | sda | RAID 1 |
| grs-nas-podaci2.vdi | 8 GB | 1 | (odspojen) | RAID 1 ("pokvaren" u koraku 10) |
| grs-nas-podaci3.vdi | 8 GB | 3 | sdb | zamjenski disk (korak 10b), sada drugi član polja |

**Imena `sda`/`sdb`/`sdc` nisu stalna:** Linux ih dodjeljuje redom kojim diskovi odgovore pri pokretanju, pa se mogu promijeniti nakon ponovnog pokretanja. Za vrijeme vježbe sistemski disk je bio `sda`, a sada je `sdc`. Zato OMV i `/etc/fstab` diskove traže po UUID-u (`/srv/dev-disk-by-uuid-…`), a polje md0 svoje članove prepoznaje po zapisu (superblock) na samom disku. Stalno ime daje `lsblk -o NAME,SIZE,HCTL` (HCTL = SATA port) ili `/dev/disk/by-path/`.

U `/proc/mdstat` piše `sda[0] sdb[2]`: broj u zagradi je uloga u polju. Zamjenski disk je dobio sljedeći slobodni broj (2), jer je 1 imao pokvareni disk.

## Slojevi pohrane (odozdo prema gore)
```
5  SMB i NFS          klijenti preko mreže (Debian)
4  dijeljena mapa     "podaci": korisnici i prava
3  datotečni sustav   ext4: imena, mape, vlasnici
2  RAID 1 polje       /dev/md0: jedan logički disk od 8 GB
1  diskovi            /dev/sda + /dev/sdb (dva VDI-ja, datoteke na laptopu; imena vidi gore)
```
Svaki sloj skriva onaj ispod sebe: Debian vidi mapu, a ne zna ništa o RAID-u.
Dijagnoza ide odozdo: `lsblk` → `cat /proc/mdstat` → `df -h` → prava → usluga.

## Kako smo to napravili (i odstupanja)
- **Debian na NAS-u** je instaliran istim preseedom kao u vježbi 1: hostname `grs-nas`, bez Host-only adaptera, odmah u mreži `lan` (adresu i internet dobiva od routera).
- **OMV:** naredba `wget -O - https://get.openmediavault.io | sh -` je upisana **u konzolu VM-a**, kako upute traže (tipkanjem kroz VirtualBox).
- Uz nju je dodano `usermod -aG _ssh student`. OMV preuzme SSH i dopušta prijavu samo članovima grupe `_ssh`, a skripte trebaju SSH na NAS.
- **Postavke OMV-a** (lozinka, dodatak md, RAID, ext4, mapa, korisnici, prava, SMB, NFS, Recover) su napravljene **klikanjem u web sučelju**, kao u uputama.
- **Diskovi** su dodani i odspojeni s `VBoxManage storageattach`. To je isto kao Settings → Storage → Add Hard Disk / Remove Attachment.

### Stvarne vrijednosti
| Što | Vrijednost |
|---|---|
| OMV | 8.6.1 (Synchrony), dodatak `openmediavault-md` 8.1.6 |
| polje | `/dev/md0`, raid1, 7.99 GiB, `[2/2] [UU]`, clean (`vj4/mdstat-*.txt`) |
| datotečni sustav | ext4, `/srv/dev-disk-by-uuid-f3f05113-fd38-4fff-9b11-2c0acacbfd17` |
| mapa | `podaci`, `drwxrwsr-x root users` |
| korisnici | `urednik` UID **1001**, `gost` UID 1002, oba u grupi `users` (GID 100) |
| NFS izvoz | `/export/podaci 192.168.88.10(rw,…,all_squash,anonuid=1001,anongid=100)` |
| `/etc/fstab` na Debianu | `nas.grs.lan:/podaci /mnt/nfs nfs4 defaults,_netdev 0 0` |
| lozinke | admin, urednik i gost su u `.tajne` |

Snimke zaslona za prezentaciju su u `vj4/slike/`:
- `omv-degraded.jpg`: polje bez jednog diska,
- `omv-recovering.jpg`: obnova u tijeku.

### Što je zapelo i kako je riješeno (za obranu)
1. **System → Plugins javlja "index of available plugins does not exist".** Prvo treba kliknuti ikonu povećala (*Check for new plugins*), pa se tek onda pojavi `openmediavault-md`.
2. **Nakon odspajanja `podaci2` polje nije krenulo samo, nego je ostalo `inactive`.** Upute očekuju da krene kao `degraded` nakon pola minute.
   - Uzrok: na Debianu 13 initramfs sklopi nepotpuno polje, ali ga ne pokrene.
   - Rješenje je jedna naredba na NAS-u, koja polje pokrene bez diska koji nedostaje:
     ```
     sudo mdadm --run /dev/md0
     sudo systemctl start "$(systemd-escape -p --suffix=mount /srv/dev-disk-by-uuid-f3f05113-fd38-4fff-9b11-2c0acacbfd17)"
     sudo systemctl restart nfs-server smbd
     ```
   - Nakon toga je stanje točno kao u uputama: `[2/1] [U_]`, `clean, degraded`. `prije-kvara.txt` je čitljiv, a `tijekom-kvara.txt` je zapisan.
   - Kad je spojen `podaci3`, polje se samo pokrenulo kao degraded i Recover je prošao normalno.
   - **Na demonstraciji:** ako polje nakon odspajanja pokaže `inactive`, pokreće se ova naredba (ili se pokaže snimka zaslona).
3. **Nakon hladnog pokretanja Debian nije montirao NFS** (mount je istekao nakon 90 s).
   - Uzrok: OMV je u svojoj bazi imao `enp0s3` na DHCP-u, ali tu postavku nikad nije zapisao u sustav (`/etc/netplan` je bio prazan). Sučelje je i dalje vodio stari ifupdown.
   - Zbog toga je `systemd-networkd-wait-online` na NAS-u čekao 2 minute i odustao, pa je NFS poslužitelj krenuo tek tada, prekasno za Debian.
   - Rješenje je ekvivalent onoga što upute nude za probleme s mrežom nakon OMV-a (`omv-firstaid → Configure network interface → enp0s3, DHCP`): u web sučelju **Network → Interfaces → enp0s3 → Save → Apply**.
   - Sada OMV vodi sučelje (`networkctl`: `configured`), a NFS se na NAS-u podigne ~7 s nakon pokretanja.
4. **Nakon toga je NAS dobio adresu .11 umjesto .20.**
   - Uzrok: statički lease na routeru bio je vezan i uz *client-id* starog dhcpcd-a, a networkd šalje drugi client-id.
   - Rješenje: `/ip dhcp-server lease set [find comment="grs-nas"] client-id=""`. Sada lease vrijedi po MAC adresi, kako upute pretpostavljaju ("adresa će opet biti .20 jer je lease statički").
5. **Neispravna jedinica `quotaon@…` na NAS-u** (`systemctl --failed`) je bezopasna. Poruka je `File exists`, jer jezgra uključi kvote već pri montiranju (opcije `usrquota,grpquota`).
6. **Snapshot `nas-prije-kvara` je obrisan** nakon uspješne obnove, kako upute dopuštaju. Stari `grs-nas-podaci2.vdi` je ostavljen na disku (nije spojen).

## Pitanja s prezentacije (i odgovori)

**1. Koja je razlika između NAS-a i SAN-a? Što klijent dobiva od jednog, a što od drugog?**
- **NAS dijeli datoteke, SAN dijeli diskove.**
- **NAS** je poslužitelj u mreži koji zna što je datoteka, tko joj je vlasnik i tko je smije čitati. Klijent dobiva **mape i datoteke** preko SMB-a ili NFS-a.
- **SAN** klijentu daje "sirov" disk (**blokove**) preko posebne mreže (iSCSI, Fibre Channel). Datotečni sustav na njemu klijent napravi i održava sam.
- **DAS** je disk izravno u računalu ili spojen kabelom (USB, SATA), pa ga koristi samo to računalo.

**2. Što je blokovna, datotečna, a što objektna pohrana? Navedite primjer svake u cloudu.**

| Vrsta | Kako se traži podatak | Primjer u cloudu (AWS) |
|---|---|---|
| Blokovna | "daj blok broj 81 532"; značenje zna samo klijent | **EBS** (disk VM-a) |
| Datotečna | "otvori /podaci/izvjestaj.pdf"; poslužitelj zna mape i prava | **EFS** (dijeljena mapa, NFS) |
| Objektna | "daj objekt 2026/senzor-17.json" preko HTTP-a; nema mapa, samo ključevi | **S3** |

Disk VM-a je blokovna pohrana, a naš NAS daje datotečnu.

**3. Što je thin provisioning i koja mu je opasnost?**
- *Tanko dodjeljivanje* znači **obećati više prostora nego što fizički postoji**, uz pretpostavku da ga korisnici neće odmah potrošiti.
- Naši dinamički VDI-jevi su takvi: disk od 20 GB na laptopu zauzima samo ono što je zapisano.
- **Opasnost:** ako svi zajedno zapišu više nego što ima stvarnog prostora (npr. obećano 60 GB, a slobodno 40 GB), **svi ostaju bez prostora odjednom**. Obećani kapacitet treba stalno pratiti.

**4. Koliko korisnog prostora i koliku otpornost na kvar daju RAID 0, 1, 5, 6 i 10 s četiri diska od 8 GB?**

| Razina | Tehnika | Min. diskova | Kapacitet (4 × 8 GB) | Podnosi kvar |
|---|---|---|---|---|
| RAID 0 | raspodjela (striping) | 2 | **32 GB** | nijednog: kvar bilo kojeg uništava sve |
| RAID 1 | zrcaljenje (mirroring) | 2 | **8 GB** | svih osim jednog (3 diska) |
| RAID 5 | raspodjela + paritet | 3 | **24 GB** | 1 diska |
| RAID 6 | dvostruki paritet | 4 | **16 GB** | 2 diska |
| RAID 10 | zrcaljeni parovi + raspodjela | 4 | **16 GB** | 1 u svakom paru |

Mi imamo 2 × 8 GB u RAID 1, dakle 8 GB korisnog prostora.

**5. Kako paritet omogućuje obnovu izgubljenog diska?**
- Paritet je **XOR** podataka s ostalih diskova (XOR daje 1 kad su bitovi različiti, 0 kad su isti).
- Ako otkaže bilo koji disk, njegov sadržaj se izračuna kao XOR preostalih:
  ```
  Disk 1: 1 0 1 1
  Disk 2: 0 1 1 0      ← otkaže
  Paritet: 1 1 0 1     (= D1 XOR D2)
  D1 XOR P = 0 1 1 0   = Disk 2 ✔
  ```
- Prednost: troši manje prostora od zrcaljenja (3 diska, a kapacitet kao 2).
- Cijena: računanje pri svakom zapisu i spora obnova.

**6. Što znače stanja polja clean, degraded i recovering? Zašto je polje u obnovi ranjivo?**
- **resyncing:** usklađuje diskove nakon stvaranja.
- **clean:** svi diskovi rade i usklađeni su (`[2/2] [UU]`).
- **degraded:** disk nedostaje. Podaci su dostupni, ali **zaštite nema** (`[2/1] [U_]`).
- **recovering:** sadržaj se kopira na novi disk.
- Obnova velikih diskova traje satima, a preostali diskovi tada rade pod punim opterećenjem, pa **često otkaže još jedan**. Zato se za velike diskove koristi RAID 6 i rezervni disk (*hot spare*).

**7. Zašto RAID nije sigurnosna kopija? Što je pravilo 3-2-1?**
- RAID štiti **samo od kvara diska**. Obrisanu datoteku, ransomware ili pogrešan zapis aplikacije vjerno i odmah zapisuje na **sve** diskove.
- **Pravilo 3-2-1:** **3** kopije podataka, na **2** različite vrste medija, od kojih je **1** izvan lokacije.

**8. Zašto vaš RAID u VM-u ne štiti od kvara diska domaćina?**
Oba "diska" su samo dvije **datoteke na istom fizičkom disku laptopa**. Ako otkaže disk laptopa, nestaju obje kopije. Ono što se uči (kako polje radi, kako izgleda kvar, kako se obnavlja) potpuno je isto kao na pravom poslužitelju.

**9. Kako SMB, a kako NFS utvrđuje tko je korisnik? Što radi all_squash?**
- **SMB** traži prijavu **imenom i lozinkom** (`smbclient -U urednik`).
- **NFS** vjeruje računalu (popis dopuštenih klijenata: samo 192.168.88.10) i **broju korisnika (UID)** koji mu klijent pošalje. Za Linux su korisnici brojevi.
- **all_squash** sve korisnike s klijenta obrađuje kao **jednog** korisnika poslužitelja (`anonuid=1001` = urednik, `anongid=100` = users). Sve što Debian zapiše preko NFS-a na NAS-u pripada uredniku, bez oslanjanja na slučajno podudaranje UID-ova.
- **root_squash** (zadano) root s klijenta pretvara u `nobody`.
- Na Debianu `ls -ln /mnt/nfs` pokazuje vlasnika brojem (`1001 100`), jer na Debianu korisnik 1001 ne postoji.

**10. Zašto gost ne može pisati iako ga POSIX prava mape ne sprječavaju?**
- Pristup se provjerava **dva puta** i oba sloja moraju pustiti:
  1. **prava dijeljenja** (Samba, OMV "Privileges"): gost = Read-only,
  2. **prava datotečnog sustava** (POSIX, provjerava jezgra): mapa `drwxrwsr-x root users`, grupa users smije pisati.
- Vrijedi **strože** od dvaju slojeva. Gost staje već na sloju 1, pa dobiva `NT_STATUS_ACCESS_DENIED`.
- NFS ne koristi sloj 1, samo POSIX prava.

**11. Zašto promet Debian → NAS ne prolazi kroz vatrozid i kako se NAS onda štiti?**
- Debian i NAS su u **istoj mreži** (192.168.88.0/24) i razgovaraju izravno preko virtualnog switcha, a ne kroz router: `ip route get 192.168.88.20` nema "via". **Vatrozid ne vidi promet unutar zone.**
- NAS se zato štiti **sam** (obrana u dubinu, *defense in depth*):
  - NFS dopušta samo adresu Debiana,
  - SMB traži lozinku,
  - gost ima samo čitanje.
- Upravljačko sučelje NAS-a se u stvarnoj mreži nikad ne objavljuje na internet. Kod nas je :8081 na ether3 (zona upravljanja).
- IoT ne može do NAS-a, jer taj promet ide kroz router i vatrozid ga blokira (IoT ne smije započeti vezu prema servisima).

**12. Zašto je jedan NAS za grid premalo? Što su replikacija i raspodijeljeni datotečni sustav?**
- Jedan NAS je **usko grlo** (svi klijenti idu kroz jedan poslužitelj) i **jedinstvena točka kvara**: RAID štiti od kvara diska, ali ne i od kvara cijelog poslužitelja.
- **Raspodijeljeni datotečni sustav** (Ceph, Lustre, HDFS, GPFS) koristi mnogo poslužitelja, a korisnik vidi jedno stablo mapa. Blokovi i kopije su raspoređeni po diskovima više čvorova (RAID preko mreže).
- **Replikacija** znači iste datoteke na više lokacija, uz katalog replika koji prati gdje je koja kopija. Primjer: podaci s LHC-a (WLCG) se repliciraju iz Tier-0 u Tier-1 i Tier-2 centre.
- Grid koji daje jedinstven pogled na pohranu više računala je **podatkovni grid** (*data grid*).

## Dodatni pojmovi
- **Datotečni sustavi:**
  - **ext4:** dnevnik, provjeren; mi ga koristimo,
  - **XFS:** velike datoteke, ne može se smanjiti,
  - **Btrfs** i **ZFS:** copy-on-write, snimke, kontrolni zbrojevi; ZFS ima i vlastiti RAID.
- **Dnevnik (journaling):** prije promjene zapiše u dnevnik što namjerava, pa nakon nestanka struje promjenu dovrši ili poništi.
- **OMV i Apply:** promjena se spremi u bazu, ali se primijeni tek klikom na **Apply** u žutoj traci. Konfiguracijske datoteke se ne uređuju ručno, jer ih OMV prepiše.
- **/dev/md127 umjesto md0** nakon reboota nije greška: OMV montira po UUID-u.

## Redoslijed demonstracije
1. Mjesto NAS-a u topologiji i politici (tablica gore).
2. Slojevi: `lsblk`, `cat /proc/mdstat`, `df -h` na NAS-u.
3. Web sučelje `http://192.168.56.102:8081`: polje, datotečni sustav, mapa, prava korisnika.
4. SMB: `smbclient //nas.grs.lan/podaci -U urednik` piše, a `-U gost -c "put …"` daje ACCESS_DENIED.
5. NFS: `findmnt /mnt/nfs` (iz `/etc/fstab`) i `ls -ln /mnt/nfs`, gdje je vlasnik `1001 100`.
6. Kvar diska uživo: odspojiti `podaci2`, pa `[2/1] [U_]`, `degraded`, a podaci su i dalje dostupni s Debiana.
7. Obnova: novi disk, pa Recover, pa `[2/2] [UU]` (može i snimka zaslona).
8. IoT ne može do NAS-a (ping i port 445).

Automatska provjera: `./vj4/test.sh`.
