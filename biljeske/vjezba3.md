# Vježba 3: Virtualizacija uređaja za lokalnu mrežu

## Što smo napravili (u jednoj rečenici)
Mrežu iza routera smo podijelili na zone, uveli pravila tko smije s kim razgovarati i objavili točno jednu uslugu prema van. Konkretno:
- **VLAN 20** za IoT uređaje i novi VM `grs-iot` (povezani klon Debiana),
- statičke adrese i DNS imena,
- vatrozid (lanci input i forward, u Safe Modeu),
- nginx na Debianu, dostupan s laptopa kroz **port 8080** (dst-nat).

## Topologija i adresni plan
```
INTERNET ── NAT VirtualBoxa ── ether1 (WAN)
                                 │
                          ┌──────┴──────┐  ether3 192.168.56.102 ── DOMAĆIN
                          │ grs-router  │  (WinBox, SSH, preglednik :8080)
                          │  vatrozid   │  wg-grupa 10.10.10.1 (VPN)
                          └──────┬──────┘
                          ether2 = TRUNK (Internal Network "lan")
                ┌────────────────┴────────────────┐
           bez oznake                          VLAN 20
   ZONA SERVISI 192.168.88.0/24        ZONA IoT 192.168.20.0/24
   grs-debian .10 debian.grs.lan       grs-iot .30 iot.grs.lan
   nginx (Grupa 8)                     (budući senzor, vježba 5)
```
| Uređaj | Sučelje | Adresa i ime |
|---|---|---|
| grs-router | ether2 (trunk, bez oznake) | 192.168.88.1/24, `router.grs.lan` |
| grs-router | vlan20-iot (VLAN 20 na ether2) | 192.168.20.1/24 |
| grs-router | ether3 / wg-grupa | 192.168.56.102 / 10.10.10.1 (upravljanje) |
| grs-debian | enp0s3 (bez oznake) | 192.168.88.10, statički lease, `debian.grs.lan` |
| grs-iot | enp0s3.20 (VLAN 20) | 192.168.20.30, statički lease, `iot.grs.lan` |

DHCP raspon u VLAN-u 20 je .100–.200. Statičke adrese mogu biti i izvan raspona.

## Sigurnosna politika (najvažnija tablica)
**Zone:**

| Zona | Sučelje | Mreža |
|---|---|---|
| Upravljanje | ether3, wg-grupa | 192.168.56.0/24, 10.10.10.0/24 |
| Servisi | ether2 | 192.168.88.0/24 |
| IoT | vlan20-iot | 192.168.20.0/24 |
| Internet | ether1 | – |

**Forward (promet KROZ router), redak → stupac:**

| Od \ Prema | Internet | Servisi | IoT |
|---|---|---|---|
| Upravljanje | – | dopušteno | dopušteno |
| Servisi | dopušteno | – | dopušteno |
| IoT | dopušteno | **blokirano** | – |
| Internet | – | samo dst-nat (web) | blokirano |

**Input (promet PREMA routeru):** upravljanje routerom samo iz zone upravljanja. Servisi i IoT smiju samo DNS, DHCP i ping.

**"Blokirano" vrijedi samo za POČETAK veze.** Debian smije pingati IoT, a odgovor IoT-a prolazi jer je dio postojeće veze (established). IoT sam ne smije započeti vezu prema Debianu. Tako kompromitirani IoT uređaj ne može napasti servise.

## Pravila vatrozida (redoslijed je bitan, prvo podudaranje odlučuje)
```
INPUT                                         FORWARD
0 established,related,untracked → accept      9  established,related,untracked → accept
1 invalid → drop                              10 invalid → drop
2 icmp → accept                               11 ether2 → ether1 (servisi → internet)
3 in ether3 → accept (upravljanje)            12 vlan20-iot → ether1 (IoT → internet)
4 in wg-grupa → accept (VPN)                  13 ether2 → vlan20-iot (servisi → IoT)
5 ether2 udp 53,67 → accept (DNS, DHCP)       14 in wg-grupa → accept (VPN → sve)
6 ether2 tcp 53 → accept (DNS)                15 in ether3 → accept (upravljanje → sve)
7 vlan20-iot udp 53,67 → accept               16 connection-nat-state=dstnat → accept
8 sve ostalo → drop                           17 sve ostalo → drop
```
Za IoT → servisi **nema** pravila, pa takav promet padne na zadnje pravilo (drop). Upravo to traži politika.
Datoteke: `vj3/vatrozid-input.rsc`, `vj3/vatrozid-forward.rsc`. Brojači nakon testova su u `vj3/brojaci.txt`.

## Kako smo to napravili (i odstupanja)
- **VLAN, statičke adrese, DNS, nginx, dst-nat:** naredbe iz uputa, poslane preko SSH-a.
- **Klon:** `VBoxManage clonevm grs-debian --snapshot debian-prije-vj3 --options link --name grs-iot`. To je isto kao Clone → Linked Clone u GUI-ju, a nove MAC adrese su zadane. RAM je 512 MB.
- **Identitet klona** (hostname, machine-id, SSH ključevi) je napravljen po uputama, uz dva dodatna koraka:
  1. `systemd-machine-id-setup` je vratio **stari** ID, jer ga je kopirao iz `/var/lib/dbus/machine-id` (u klonu je to stara datoteka). Obrisali smo i nju, pa je klon dobio novi, jedinstveni ID.
  2. Debian 13 koristi `dhcpcd`, koji čuva svoj DHCP identifikator (DUID) u `/var/lib/dhcpcd/duid`. Klon bi se routeru predstavljao istim DUID-om kao Debian, pa smo ga obrisali (stvorio se novi).

  Oba koraka služe istom cilju kao i upute: klon mora biti zaseban uređaj.
- **Safe Mode:** pravila su dodana preko skripte `vj3/safe-mode.exp`:
  1. Ctrl+X uključi Safe Mode (router javi "Taking Safe Mode session... Success!"),
  2. dodaju se pravila,
  3. provjeri se da laptop i dalje može upravljati routerom,
  4. Ctrl+X trajno spremi promjene. Da veza nije radila, Ctrl+D bi ih poništio.
- **WireGuard AllowedIPs** na laptopu je proširen s `192.168.20.0/24`, kako upute savjetuju u koraku 6. Tako `ssh grs-iot` radi s laptopa.
- **Nedosljednost u uputama (može se pitati!):** upute kažu da pravilo "FWD: prosljedeni portovi" broji posjete stranici na :8080. Kod nas taj brojač ostaje 0.
  - Posjet s laptopa ulazi na **ether3**, a pravilo 15 "FWD: upravljanje → sve zone" (`in-interface=ether3`) je **iznad** pravila 16 i prvo ga propusti.
  - Pravilo 16 bi radilo za prosljeđivanje s WAN-a (ether1), kao u stvarnoj mreži.
  - Pravila nismo mijenjali. Brojač pravila 15 raste pri posjetu.

## Pitanja s prezentacije (i odgovori)

**1. Što je NFV? Koje virtualne mrežne uređaje (switch, router, vatrozid) ima vaša okolina?**
- **NFV** (Network Functions Virtualization) znači da mrežne funkcije (router, vatrozid, VPN, balanser) rade kao softver na običnim poslužiteljima umjesto kao zasebne kutije. Novi vatrozid je novi VM, a ne narudžba hardvera.
- **SDN** odvaja upravljačku ravninu (odluke) od podatkovne (prosljeđivanje), pa se mrežom upravlja centralno i programski.
- Kod nas:

  | Fizički uređaj | Virtualni kod nas |
  |---|---|
  | kabel | virtualne mrežne kartice (adapteri VM-ova) |
  | switch | Internal Network `lan` i Host-only `vboxnet0` |
  | router i vatrozid | `grs-router` (MikroTik CHR) |
  | VPN uređaj | WireGuard na routeru |

- Isto je u cloudu (AWS):

  | AWS | Kod nas |
  |---|---|
  | VPC | mreža iza routera |
  | subnet | servisi i VLAN 20 |
  | security group | vatrozid |
  | NAT gateway | masquerade |
  | load balancer | dst-nat |

**2. Zašto je ether2 trunk i koji je njegov native VLAN? Zašto IoT VM sam označava okvire?**
- ether2 nosi **dvije mreže istim kabelom**: okvire bez oznake (servisi) i okvire s oznakom VID 20 (IoT). Port koji nosi više VLAN-ova je trunk.
- **Native VLAN** je mreža servisa (okviri bez oznake).
- Internal Network u VirtualBoxu je "glupi" switch koji ne zna za VLAN-ove i prosljeđuje okvire nepromijenjene. Zato oznake moraju dodavati sami VM-ovi:
  - IoT preko sučelja `enp0s3.20` (jezgra dodaje oznaku),
  - router preko sučelja `vlan20-iot`.
- U tcpdumpu na `enp0s3` vidi se `ethertype 802.1Q (0x8100) … vlan 20, p 0`. Na `enp0s3.20` oznake nema, jer je jezgra skine (`vj3/tcpdump-vlan20.txt`).

**3. Na koje sučelje routera ulazi okvir s oznakom VID 20 i zašto je to važno za vatrozid?**
- Na **`vlan20-iot`**, a ne na `ether2`.
- Pravilo s `in-interface=ether2` zato vrijedi **samo za mrežu servisa**, a za IoT treba pravilo s `in-interface=vlan20-iot`.
- Da su obje mreže "ether2", vatrozid ih ne bi mogao razlikovati.

**4. Koja je razlika između lanaca input i forward? Koji štiti router, a koji uređaje iza njega?**
- **input** je promet upućen **samom routeru** (WinBox, SSH na router, DNS upit routeru, WireGuard). Štiti router.
- **forward** je promet **kroz** router (Debian → internet, IoT → Debian, laptop → Debian). Štiti uređaje iza routera.
- Najčešća zabluda je da input štiti sve.

**5. Što znači da je vatrozid sa stanjem i zašto je prvo pravilo established,related?**
- Router vodi tablicu praćenja veza (*connection tracking*) i za svaki paket zna je li:
  - **new**: prvi paket nove veze,
  - **established**: dio postojeće veze,
  - **related**: povezana veza, npr. ICMP greška,
  - **invalid**: ne pripada nijednoj vezi.
- Prvo pravilo propušta sve što pripada već dopuštenim vezama. Tako ne treba posebno pravilo za odgovore, a većina paketa se obradi odmah na prvom pravilu (brže).
- O ostalim pravilima odlučuje se samo za **prvi** paket veze.

**6. Koja je razlika između akcija drop i reject? Što se dogodi s paketom koji ne odgovara nijednom pravilu?**
- **drop** paket tiho odbaci: pošiljatelj čeka do isteka vremena (zato SSH s Debiana javlja *timed out*).
- **reject** paket odbaci i pošiljatelju **javi** grešku (ICMP), pa on odmah zna.
- Paket bez podudaranja se **propušta** (RouterOS je po zadanom otvoren). Zato svaki lanac završava pravilom "sve ostalo → drop" (*default deny*).

**7. Kako radi dst-nat i zašto ga lanac forward mora izričito propustiti?**
- dst-nat mijenja **odredišnu** adresu i port dolaznog paketa: `192.168.56.102:8080` postaje `192.168.88.10:80`. Laptop vidi router, a odgovara nginx na Debianu.
- dst-nat se događa **prije** lanca forward, pa forward vidi paket s već promijenjenim odredištem (Debian). Bez pravila koje ga propušta (`connection-nat-state=dstnat`) završio bi na "sve ostalo → drop".
- (Vidi napomenu o brojaču gore: kod nas ga zbog ether3 prvo propusti pravilo 15.)
- **srcnat** (masquerade) radi suprotno: mijenja **izvornu** adresu odlaznog prometa.

**8. Zašto IoT ne može pingati Debian, a Debian IoT može, iako između njih postoji samo jedno pravilo?**
- Postoji samo pravilo "servisi → IoT" (13). Kad Debian pinga IoT, prvi paket prolazi pravilom 13.
- Odgovor IoT-a pripada već postojećoj vezi (**established**) i prolazi pravilom 9.
- Kad IoT sam započne ping prema Debianu, to je **nova** veza za koju nema pravila, pa padne na "sve ostalo → drop".

**9. Čemu služi Safe Mode, a čemu konzola VM-a?**
- **Safe Mode** (Ctrl+X): ako se veza prekine dok je uključen (npr. zbog pravila koje nas zaključa), router **sam poništi** sve promjene napravljene u Safe Modeu, najkasnije za oko 9 minuta. Ctrl+X ponovno trajno sprema, a Ctrl+D izlazi i odmah poništava.
- **Konzola VM-a** (prozor VM-a u VirtualBoxu) je **izvanpojasni pristup**: ne ide kroz mrežu, pa je vatrozid ne može blokirati. To je rezervni ključ ako se zaključamo bez Safe Modea.

## Dodatni pojmovi
- **Broadcast domena:** svi uređaji do kojih stigne broadcast (ARP, DHCP Discover). **Segmentacija** je dijeljenje na manje domene, između kojih promet ide kroz router, gdje ga kontrolira vatrozid.
- **Router-on-a-stick:** router s jednim kabelom prema switchu i više VLAN-ova na njemu. Prima okvir iz jednog VLAN-a i šalje ga natrag istim kabelom s oznakom drugog (naš ether2).
- **DORA:** DHCP u četiri koraka: Discover → Offer → Request → Acknowledge.
- **Statički lease:** DHCP određenoj MAC adresi uvijek daje istu IP adresu.
- **Statički DNS zapis:** `debian.grs.lan → 192.168.88.10` na routeru.
- **Povezani klon (linked clone):** dijeli disk s originalom i sprema samo razlike, pa je malen i nastaje u sekundi. Treba nove MAC adrese, jer dva VM-a s istom MAC adresom na istom switchu dobivaju istu adresu i ruše si promet.

## Redoslijed demonstracije
1. Topologija i tablica politike (iznad).
2. Na IoT-u `sudo tcpdump -e -n -i enp0s3 -c 4 icmp`, dok Debian radi `ping -c 2 iot.grs.lan`. Pokazati `vlan 20`.
3. `/ip firewall filter print` na routeru, uz objašnjenje redoslijeda.
4. Debian → `ping iot.grs.lan` radi; IoT → `ping debian.grs.lan` ne radi.
5. S Debiana `ssh admin@router.grs.lan` daje timeout; WinBox s laptopa radi.
6. U pregledniku `http://192.168.56.102:8080`, pa stranica "Grupa 8".
7. `/ip firewall filter print stats` (brojači nakon testova).
8. Objasniti Safe Mode (Ctrl+X u WinBox terminalu) i konzolu VM-a kao rezervu.

Automatska provjera: `./vj3/test.sh` (20 testova).
