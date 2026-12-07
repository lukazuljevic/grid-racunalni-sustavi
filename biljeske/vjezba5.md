# Vježba 5: Virtualizacija IoT uređaja i razmjena poruka (MQTT)

## Što smo napravili (u jednoj rečenici)
IoT VM `grs-iot` sada je **senzor**. Mjerenja temperature i vlage objavljuje svakih 10 s na **MQTT posrednika** (Mosquitto na Debianu). **Sakupljač** na Debianu ih prima i zapisuje u dnevne CSV datoteke na **NAS** (preko NFS-a iz vježbe 4).

## Tok podataka i zašto je otvoren samo port 1883
```
 IoT · VLAN 20                 SERVISI 192.168.88.0/24
 grs-iot .20.30                grs-debian .10                         grs-nas .20
 senzor.py ──TCP 1883──► [vatrozid] ──► Mosquitto ──► sakupljac.py ──NFS──► podaci/senzori/2026-11-08.csv
 (smije samo pisati           jedno novo     (lozinke + ACL)  (smije samo čitati     (RAID 1)
  senzori/#)                  pravilo                          senzori/#)
```
- Senzor **ne piše izravno na NAS**. On smije samo predati mjerenje posredniku, i ništa više (načelo najmanjih ovlasti).
- Zato je u vatrozidu otvorena **jedna** ćelija: IoT → 192.168.88.10, TCP 1883 (`FWD: IoT -> MQTT`).
- Ako napadač preuzme senzor, može slati lažna mjerenja na `senzori/`, ali **ne može** čitati ni brisati podatke na NAS-u, ni se spojiti SSH-om na Debian.

| Uređaj | Što radi | Datoteke |
|---|---|---|
| grs-iot | usluga `senzor` (korisnik student) | `/opt/senzor/senzor.py`, `/etc/senzor/senzor.env` (600, root) |
| grs-debian | Mosquitto (posrednik) | `/etc/mosquitto/conf.d/grs.conf`, `/etc/mosquitto/passwd`, `/etc/mosquitto/acl` (600, mosquitto) |
| grs-debian | usluga `sakupljac` (korisnik student) | `/opt/sakupljac/sakupljac.py`, `/etc/sakupljac/sakupljac.env` (600, root) |
| grs-nas | pohrana | `podaci/senzori/<datum UTC>.csv`, vlasnik `urednik` (all_squash) |
| grs-router | vatrozid | `FWD: IoT -> MQTT` (pravilo #8, iznad `FWD: sve ostalo` #9) |

Kopije svih datoteka iz uputa su u `vj5/`: `grs.conf`, `acl`, `senzor.py`, `senzor.service`, `sakupljac.py`, `sakupljac.service`, `vatrozid-mqtt.rsc`.
Lozinke MQTT korisnika `senzor` i `sakupljac` su u `.tajne`.

## Kako smo to napravili (i odstupanja)
- Programi i jedinice systemd-a su **doslovno iz uputa**.
- Pravilo vatrozida je dodano u **Safe Modeu** (`vj3/safe-mode.exp vj5/vatrozid-mqtt.rsc`): Ctrl+X, pravilo, provjera upravljanja, Ctrl+X.
- Lozinke za `mosquitto_passwd` su upisane opcijom `-b` (iz skripte), a ne interaktivno. Rezultat je isti: sažetak `$7$…` u `/etc/mosquitto/passwd`.
- Ctrl+C kod ručnog pokretanja senzora je simuliran s `timeout -s INT 25`.
- "Power off" IoT VM-a u pokusu 10b napravljen je s `VBoxManage controlvm grs-iot poweroff`, što je isto kao Close → Power off u VirtualBoxu.

## Rezultati koraka (stvarni ispisi)
**Korak 3, prava na posredniku** (pretplata kao `sakupljac` na `senzori/#`):

| Pokus | Rezultat |
|---|---|
| `senzor` objavi `senzori/test pozdrav` | stiže ✔ |
| anonimni `mosquitto_pub` | `Connection Refused: not authorised.` (izlaz 5) |
| `sakupljac` objavi `lazno` | naredba "uspije" (izlaz 0), poruka ne stiže |
| `senzor` objavi na `drugo/test` | naredba "uspije" (izlaz 0), poruka ne stiže |

**Korak 5, s IoT VM-a:** poruka `pozdrav iz VLAN-a 20` stiže. Ping na Debian daje izlaz 1, a portovi 22 i 2049 daju 124 (timeout). Brojač pravila je > 0.

**Korak 9, na NAS-u:**
```
-rw-r--r-- 1 urednik users 170 Nov  8 20:02 2026-11-08.csv
vrijeme,uredjaj,temperatura,vlaga
2026-11-08T19:02:19+00:00,grs-iot,20.9,54.3
```

**Pokusi 10a–c** (cijeli ispis u `vj5/pokusi.txt`):
- **10a:** sakupljač je zaustavljen 19:03:03–19:04:03 UTC. U CSV-u su sva mjerenja iz te minute (19:03:09 … 19:04:00), razmaci 10 s, **bez rupe**. Posrednik ih je čuvao za trajnu sesiju i predao čim se sakupljač vratio.
- **10b:**
  - `stop senzor` u 20:04:20 daje `offline` u 20:04:21, odmah.
  - `start` daje `online`.
  - Naglo gašenje VM-a u 20:04:34 daje `offline` tek u 20:05:12. To je ~45 s od zadnjeg paketa senzora (1,5 × keepalive 30 s), jer TCP veza nije uredno zatvorena.
  - Nakon pokretanja IoT VM-a senzor se sam pokrene i objavi `online`.
- **10c:** `restart mosquitto` u 19:06:08 UTC. Obje usluge u istoj sekundi ispišu `Spojen na debian.grs.lan: Success`, a mjerenja nastave stizati.

## Pitanja s prezentacije (i odgovori)

**1. Koji su slojevi IoT sustava i koji dio vaše arhitekture odgovara kojem sloju?**

| Sloj | Što radi | Kod nas |
|---|---|---|
| Uređaj | mjeri i šalje | `senzor.py` na grs-iot |
| Rub i pristupnik | skuplja s uređaja u blizini i prosljeđuje | Mosquitto na grs-debian |
| Fog | obrada bliže izvoru | `sakupljac.py` na Debianu |
| Cloud / grid | trajna pohrana i analiza | NAS iz vježbe 4 (RAID 1) |

Hwang i suradnici to opisuju troslojno: osjetilni sloj, mrežni sloj (obrada u cloudu/gridu) i aplikacijski sloj. Rub i fog su međukoraci.

**2. Zašto se IoT uređaji smještaju u zasebnu zonu?**
- IoT uređaj je **najslabija karika mreže**: tvorničke lozinke, rijetka ažuriranja, slab procesor bez mjesta za zaštitu. Botnet Mirai je 2016. tako preuzeo stotine tisuća kamera i usmjerivača.
- U zasebnoj zoni (VLAN 20) vatrozid odlučuje kamo smije. Kod nas smije samo na internet i na port 1883 Debiana. Preuzeti uređaj ne može napasti servise ni NAS.

**3. Koja je razlika između modela zahtjev-odgovor i objavi-pretplati? Što znači referencijalno i vremensko razdvajanje?**
- **Zahtjev-odgovor** (HTTP): klijent zna poslužitelja i čeka odgovor, a oba moraju raditi istodobno.
- **Objavi-pretplati:** pošiljatelj objavi poruku na **temu** posredniku, a posrednik je dostavi svim pretplatnicima. *Pošiljatelj ne zna tko čita, primatelj ne zna tko piše.*
- **Referencijalno razdvajanje:** ne znaju jedan za drugoga (senzor ne zna za sakupljač).
- **Vremensko razdvajanje:** ne moraju raditi istodobno. Osnovni MQTT je referencijalno razdvojen, ali vremenski povezan (poruka stiže samo onima koji su upravo spojeni). **Trajna sesija** i **zadržane poruke** ga pomiču prema vremenskom razdvajanju (pokus 10a).

**4. Što pogađaju pretplate `senzori/+/mjerenje` i `senzori/#`?**
- `+` zamjenjuje **točno jednu razinu**: `senzori/+/mjerenje` pogađa `senzori/grs-iot/mjerenje` i `senzori/bilo-koji/mjerenje`, ali ne `senzori/grs-iot/status` ni `senzori/a/b/mjerenje`.
- `#` zamjenjuje **sve ispod** (bilo koliko razina, uključujući samu `senzori`): `senzori/test`, `senzori/grs-iot/status`, `senzori/a/b/c`…

**5. Koja je razlika između QoS 0, 1 i 2? Zašto poruka s QoS 1 može stići dvaput?**

| QoS | Jamstvo | Razmjena |
|---|---|---|
| 0 | najviše jednom (može se izgubiti) | PUBLISH |
| 1 | **barem jednom** (koristimo ga) | PUBLISH → PUBACK |
| 2 | točno jednom | PUBLISH → PUBREC → PUBREL → PUBCOMP |

Kod QoS 1 pošiljatelj šalje poruku ponovno dok ne dobije PUBACK. Ako se izgubi **potvrda** (a ne poruka), primatelj dobije istu poruku dvaput. Za mjerenja je to prihvatljivo: duplikat se lako prepozna po vremenu.

**6. Što je zadržana poruka, a što oporuka? Zašto je status senzora zadržan?**
- **Zadržana poruka (retained):** posrednik čuva zadnju takvu poruku na temi i **odmah** je šalje svakom novom pretplatniku.
- **Oporuka (Last Will):** klijent je ostavi pri spajanju (`will_set`). Posrednik je objavi u njegovo ime ako veza nestane **bez urednog odjavljivanja**: odmah kad se veza zatvori ili nakon 1,5 × keepalive (45 s) ako uređaj samo nestane.
- Status je zadržan da novi pretplatnik **odmah** zna je li senzor živ, bez čekanja sljedeće objave. Na `mosquitto_sub … -t senzori/+/status` odmah se ispiše `online`.

**7. Zašto se nakon pauze sakupljača nije izgubilo nijedno mjerenje? Što bi se dogodilo s clean_session=True?**
- Sakupljač ima **stalni client_id** (`sakupljac`), **`clean_session=False`** (trajna sesija) i pretplatu s **QoS 1**. Mjerenja se objavljuju s QoS 1.
- Posrednik zato pamti pretplatu i **čuva poruke** dok sakupljač nije spojen. Kad se vrati, dobije ih sve odjednom (pokus 10a: 6 mjerenja, bez rupe).
- S `clean_session=True` (ili QoS 0) posrednik bi zaboravio sesiju čim se sakupljač odspoji, pa bi tih šest mjerenja **zauvijek nestalo**.

**8. Koja je razlika između autentikacije, autorizacije i šifriranja? Što od toga vaš posrednik nema i zašto je to rizik?**

| Pitanje | Mehanizam | Kod nas |
|---|---|---|
| Tko si? (**autentikacija**) | ime + lozinka ili certifikat | ✔ `senzor`/`sakupljac`, anonimni odbijeni |
| Što smiješ? (**autorizacija**) | ACL po korisniku i temi | ✔ senzor samo piše, sakupljač samo čita `senzori/#` |
| Može li netko prisluškivati? (**povjerljivost**) | TLS, port 8883 | ✘ svjesni kompromis |

Bez TLS-a lozinke i mjerenja putuju **kao čisti tekst**. Tko prisluškuje mrežu između VLAN-a 20 i Debiana, može ih pročitati i lozinkom senzora slati lažna mjerenja.

**9. Zašto senzor ne piše izravno na NAS? Što je načelo najmanjih ovlasti?**
- **Načelo najmanjih ovlasti:** svaki dio sustava dobije samo ono što mu treba za njegov posao, i ništa više.
- Da senzor piše izravno na NAS, IoT zona bi trebala NFS/SMB prema NAS-u. Preuzeti senzor mogao bi tada čitati, mijenjati i brisati sve podatke.
- Ovako IoT zona vidi samo port 1883, a korisnik `senzor` smije samo **pisati** na `senzori/#`. Na NAS piše samo sakupljač, iz zone servisa.

**10. Čemu služe `Restart=on-failure` i `RequiresMountsFor=` u jedinici systemd-a?**
- **`Restart=on-failure`** (uz `RestartSec=5`): ako program padne (izlazni kod ≠ 0, iznimka, signal), systemd ga nakon 5 s ponovno pokrene. Usluga se sama oporavlja.
- **`RequiresMountsFor=/mnt/nfs`**: sakupljač se pokreće tek kad je `/mnt/nfs` montiran, i ovisi o tom mountu. Bez NAS-a nema smisla zapisivati.
- `After=… mosquitto.service` čeka posrednika. `After=/Wants=network-online.target` čeka mrežu.
- Usluge rade kao `User=student`, a ne root. Lozinku iz `EnvironmentFile` (600, root) systemd učita kao root, prije nego pokrene program.

**11. Po čemu se MQTT razlikuje od Kafke?**

| | MQTT (Mosquitto) | Apache Kafka |
|---|---|---|
| Namjena | razmjena poruka s uređajima, na rubu | raspodijeljeni **zapisnik događaja** u podatkovnom centru |
| Klijenti | slabi uređaji, nestabilne veze | poslužitelji |
| Čuvanje | dok pretplatnik ne preuzme | danima ili trajno; može se čitati ispočetka |
| Razmjer | jedan lagani posrednik | klaster brokera, particije, replikacija |

U praksi se kombiniraju: MQTT skuplja s uređaja na rubu, a Kafka prima u centru za obradu (vježba 9).

## Dodatni pojmovi
- **Tema (topic):** hijerarhijski niz razdvojen s `/` (`senzori/grs-iot/mjerenje`). Ne treba je unaprijed stvoriti.
- **keepalive 30 s:** klijent se javlja barem svakih 30 s. Posrednik ga proglasi mrtvim nakon 1,5 × keepalive.
- **JSON i CSV:** senzor šalje JSON (`{"uredjaj": …}`), a sakupljač zapisuje CSV (jedan redak po mjerenju, otvara se u tabličnom kalkulatoru).
- **UTC:** ime CSV datoteke je datum u UTC-u, pa nova datoteka počinje u 1:00 po zimskom računanju vremena.
- **Tok podataka (data stream):** neprekidan niz mjerenja koji treba prihvatiti, pohraniti i obraditi. Upravo to radi sakupljač.

## Redoslijed demonstracije (tjedan 7, dio za vježbu 5)
1. Tok podataka od senzora do NAS-a i zašto je otvoren samo port 1883 (dijagram gore).
2. Mjerenja uživo:
   - `journalctl -u senzor -f` na IoT-u,
   - `tail -f /srv/dev-disk-by-uuid-*/podaci/senzori/*.csv` na NAS-u.
3. Prava posrednika:
   - anonimni klijent: `mosquitto_sub -h debian.grs.lan -t "#"` daje `not authorised`,
   - `senzor` se pretplati, ali ništa ne dobiva.
4. Pravilo `FWD: IoT -> MQTT` i njegov brojač: `/ip firewall filter print stats where comment="FWD: IoT -> MQTT"`.
5. Pokus 10a: `systemctl stop sakupljac`, minuta, `start`, `tail -12` bez rupe.
6. Pokus 10b: `systemctl stop senzor` daje `offline` odmah, `start` daje `online`.
7. `systemctl status senzor` / `sakupljac`; nakon `sudo reboot` obje usluge rade same.

Automatske provjere:
- `./vj5/test.sh`: posrednik, prava, vatrozid, usluge, snapshotovi,
- `./testovi/arhitektura.sh [--reboot]`: tablica iz koraka 11 za cijelu arhitekturu (vježbe 1–5).
