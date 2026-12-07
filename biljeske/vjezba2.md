# Vježba 2: Virtualna privatna mreža

## Što smo napravili (u jednoj rečenici)
Ispred Debiana smo stavili virtualni router `grs-router` (MikroTik CHR). Router Debianu daje adresu (DHCP), DNS i izlaz na internet (NAT). Domaćin se do Debiana, koji je sad u izoliranoj mreži, spaja **samo kroz šifrirani WireGuard tunel**.

## Topologija i adresni plan
```
            INTERNET
               │  (NAT VirtualBoxa)
        ether1 (WAN) 10.0.2.15, DHCP od VirtualBoxa
        ┌──────┴────────┐
        │  grs-router   │── ether3 (mgmt) ── Host-only ── DOMAĆIN 192.168.56.1
        │ MikroTik CHR  │   192.168.56.x       WinBox, WireGuard (10.10.10.2)
        └──────┬────────┘   wg-grupa 10.10.10.1/24
        ether2 (LAN) 192.168.88.1/24 (statička)
               │  Internal Network "lan"
          grs-debian 192.168.88.x (DHCP od routera)
```
| Uređaj | Sučelje | Mreža u VirtualBoxu | Adresa |
|---|---|---|---|
| grs-router | ether1 (WAN) | NAT | 10.0.2.15, DHCP od VirtualBoxa |
| grs-router | ether2 (LAN) | Internal `lan` | **192.168.88.1/24**, statička |
| grs-router | ether3 (mgmt) | Host-only | 192.168.56.x, DHCP |
| grs-router | wg-grupa | – | **10.10.10.1/24** |
| grs-debian | enp0s3 | Internal `lan` | 192.168.88.10–100, DHCP od routera |
| domaćin | WireGuard | – | **10.10.10.2/24** |

**Zašto tri sučelja:**
- **ether1 (WAN)** je "vanjska" mreža (internet, pružatelj usluge).
- **ether2 (LAN)** je lokalna mreža koju router poslužuje. Internal Network je izolirani virtualni switch: domaćin ga ne vidi.
- **ether3 (mgmt)** je upravljačka mreža. WAN je iza NAT-a VirtualBoxa, a LAN je izoliran, pa bez ether3 **domaćin ne bi mogao doći do routera** (ni WinBoxom ni WireGuardom).

Na ether3 DHCP klijent ima `add-default-route=no`. Inače bi router imao dvije zadane rute, a dio prometa prema internetu otišao bi u Host-only mrežu, iz koje nema izlaza.

**Stvarne adrese kod nas:**

| Što | Adresa |
|---|---|
| ether3 routera (WinBox, WireGuard Endpoint) | **192.168.56.102** |
| Debian (DHCP od routera) | **192.168.88.100**. RouterOS dijeli adrese od vrha raspona, pa je to zadnja adresa raspona .10–.100 |
| Probna licenca p1 | vrijedi do **7. 1. 2027.** |

## Kako smo to napravili (razlike u odnosu na upute)
- **Prva prijava u router** (admin, nova lozinka, ime, DHCP klijent na ether3) napravljena je skriptom preko privremenog serijskog porta VM-a. Serijski port je nakon toga maknut, pa su postavke VM-a iste kao u uputama.
- Za `admin` je dodan SSH ključ laptopa, da skripte rade bez upisivanja lozinke (`ssh grs-router`). Lozinka za WinBox je u `.tajne`.
- Sve ostalo su točno naredbe iz uputa, samo poslane preko SSH-a umjesto upisane u terminal.

## Konfiguracija routera (bitne naredbe)
```
/system identity set name=grs-router
/ip dhcp-client add interface=ether3 add-default-route=no use-peer-dns=no
/system license renew                      # razina p1 (1 Gbit/s, 60 dana)

/ip address add address=192.168.88.1/24 interface=ether2            # gateway LAN-a
/ip pool add name=lan-pool ranges=192.168.88.10-192.168.88.100
/ip dhcp-server add name=lan-dhcp interface=ether2 address-pool=lan-pool
/ip dhcp-server network add address=192.168.88.0/24 gateway=192.168.88.1 dns-server=192.168.88.1
/ip dns set allow-remote-requests=yes                                # router je DNS za LAN
/ip firewall nat add chain=srcnat out-interface=ether1 action=masquerade

/interface wireguard add name=wg-grupa listen-port=13231
/ip address add address=10.10.10.1/24 interface=wg-grupa
/interface wireguard peers add interface=wg-grupa public-key="<ključ domaćina>" allowed-address=10.10.10.2/32
```
Cijela konfiguracija: `vj2/router-export.rsc` (izlaz naredbe `/export`).

**Zašto probna licenca:** besplatni CHR ograničava brzinu na 1 Mbit/s po sučelju. To je dovoljno za podešavanje, ali bi kasnija preuzimanja (OMV, paketi) trajala satima.

## WireGuard na domaćinu (`/etc/wireguard/grs-router.conf`)
```
[Interface]
PrivateKey = <generirano, ne napušta laptop>
Address = 10.10.10.2/24
[Peer]
PublicKey = <javni ključ routera>
Endpoint = <adresa ether3>:13231
AllowedIPs = 10.10.10.0/24, 192.168.88.0/24
```
Uključivanje: `sudo wg-quick up grs-router`, isključivanje: `sudo wg-quick down grs-router`, stanje: `sudo wg show`.

## Pitanja s prezentacije (i odgovori)

**1. Zašto router ima tri sučelja i što bi se dogodilo bez upravljačkog sučelja?**
WAN služi za internet, LAN za lokalnu mrežu, a mgmt za upravljanje. Bez mgmt sučelja domaćin nema put do routera: WAN je iza NAT-a VirtualBoxa (domaćin ga ne vidi), a LAN je Internal mreža izolirana od domaćina. Ne bi radio ni WinBox ni WireGuard, jer WireGuard Endpoint je upravo adresa ether3.

**2. Koja je razlika između DHCP klijenta i DHCP poslužitelja? Gdje na routeru radi koji?**
- **Klijent traži** adresu, a **poslužitelj je dijeli**.
- Router je **klijent na ether1** (adresu mu daje VirtualBoxov NAT) i **na ether3** (adresu daje DHCP Host-only mreže).
- Router je **poslužitelj na ether2**: dijeli adrese .10–.100 Debianu i ostalim uređajima u LAN-u, zajedno s gatewayem i DNS-om.

**3. Što radi NAT pravilo masquerade i zašto bez njega Debian nema internet?**
- Debian ima privatnu adresu 192.168.88.x, koja se ne usmjerava na internetu.
- Masquerade (srcnat) u odlaznom paketu zamijeni izvornu adresu adresom ether1 i zapamti vezu, pa odgovor zna vratiti Debianu.
- Bez njega paket izlazi s adresom 192.168.88.x i odgovor nema put natrag.
- Pokus: `/ip firewall nat disable 0`, pa ping s Debiana prestaje; `enable 0`, pa se vraća.

**4. Što je VPN? Koja je razlika između VPN-a za udaljeni pristup i site-to-site VPN-a?**
- **VPN** je privatna mreža izgrađena nad javnom. Promet putuje kroz šifrirani tunel (enkapsulacija: paket u paketu), pa udaljeni uređaj djeluje kao da je u istoj lokalnoj mreži.
- **Udaljeni pristup (remote access):** jedan uređaj se spaja na mrežu organizacije (rad od kuće, administracija). To je **naš slučaj**: laptop prema routeru.
- **Site-to-site:** spajaju se dvije cijele mreže preko routera (npr. dva podatkovna centra). Uređaji u njima ne znaju da tunel postoji.

**5. Zašto je WireGuard danas zamijenio starije protokole poput PPTP-a? Koju ulogu imaju privatni i javni ključ?**
- **PPTP je nesiguran:** njegova autentifikacija MS-CHAPv2 je probijena.
- **WireGuard** ima oko 4000 linija koda (malo mjesta za greške, lako se pregleda), koristi jedan UDP port i nema pregovaranja o algoritmima. Kriptografija je fiksna: Curve25519, ChaCha20-Poly1305, BLAKE2s. Dio je Linux jezgre od verzije 5.6 i brz je.
- **Ključevi rade kao kod SSH-a.** Svaka strana ima **privatni ključ**, koji nikad ne napušta uređaj i služi za dešifriranje i dokaz identiteta. **Javni ključ** daje drugoj strani. Razmjenjuju se samo javni ključevi, a certifikata ni korisničkih imena nema.

**6. Što određuju AllowedIPs na domaćinu i allowed-address na routeru?**
To je *cryptokey routing*: AllowedIPs je istovremeno tablica usmjeravanja i popis dozvola.
- **AllowedIPs na domaćinu** (10.10.10.0/24, 192.168.88.0/24) određuje **koji promet ide u tunel**. Bez 192.168.88.0/24 promet prema Debianu išao bi mimo tunela i ne bi stigao. Sav ostali promet domaćina ide normalnim putem.
- **allowed-address na routeru** (10.10.10.2/32) određuje **s koje izvorne adrese taj peer smije slati**. Paket dešifriran ključem domaćina s bilo koje druge adrese router odbacuje.

**7. Što je VLAN i po čemu se razlikuje od VPN-a?**

| | VPN | VLAN |
|---|---|---|
| Što radi | **spaja** udaljene mreže i uređaje | **dijeli** jednu mrežu na više logičkih |
| Doseg | preko interneta, bilo gdje | unutar lokalne mreže |
| Sloj | najčešće L3 (WireGuard, IPsec) | L2: oznaka 802.1Q od 4 bajta u Ethernet okviru (VID 12 bita, 4094 VLAN-a) |
| Šifriranje | da, to mu je svrha | ne, samo odvajanje |
| U vježbama | vježba 2 (WireGuard) | vježba 3 (VLAN 20 za IoT) |

## Dodatni pojmovi (mogu pitati)
- **Tuneliranje i enkapsulacija:** izvorni paket (10.10.10.2 → 192.168.88.x, SSH) putuje šifriran kao teret UDP paketa na port 13231. Usmjerivači na putu vide samo vanjsko zaglavlje. Zaglavlje dodaje oko 60 B, pa je MTU WireGuard sučelja 1420 umjesto 1500.
- **VPN protokoli:**

  | Protokol | Status |
  |---|---|
  | PPTP | nesiguran |
  | L2TP/IPsec | zastarijeva |
  | IPsec IKEv2 | standard za site-to-site |
  | OpenVPN | TLS, prolazi gotovo svugdje |
  | SSTP | Microsoftov, TCP 443 |
  | WireGuard | današnji standard |

- **L2 i L3 tunel:**
  - **L2** nosi Ethernet okvire, pa su strane u istoj broadcast domeni (EoIP, VXLAN).
  - **L3** nosi IP pakete (GRE, IPIP, IPsec, WireGuard).
  - EoIP, GRE, IPIP i VXLAN **ne šifriraju**.
- **Mesh VPN** (Tailscale, Headscale, ZeroTier) spaja više uređaja svakog sa svakim, bez javnih adresa.
- **Access, trunk i native VLAN:**
  - **access** port pripada jednom VLAN-u, okviri idu bez oznake,
  - **trunk** nosi više VLAN-ova s oznakama,
  - **native** VLAN ide bez oznake na trunku.
- **VXLAN:** 24-bitni broj mreže (oko 16 milijuna mreža), L2 preko UDP-a, za cloud.
- **RouterOS i CHR:** CHR je RouterOS kao VM. Upravlja se preko WinBoxa, WebFiga, CLI-ja ili REST API-ja, a sva četiri mijenjaju istu konfiguraciju. `/export` daje cijelu konfiguraciju kao tekst (dokumentacija i ponovljivost).

## Redoslijed demonstracije
1. Topologija i adresni plan (dijagram iznad), uloga svakog sučelja.
2. WinBox s domaćina na adresu ether3, pa `/ip address print`.
3. `/ip dhcp-server lease print` na routeru, a u Debianu `ip a` i `ip route` (default via 192.168.88.1).
4. `/tool torch interface=ether1` dok Debian pinga debian.org.
5. NAT pokus: `/ip firewall nat disable 0`, pa ping staje; `/ip firewall nat enable 0`, pa ping se vraća.
6. `/system license print`, mora pokazati `level: p1`.
7. `ssh grs-debian` kroz tunel, pa `sudo wg-quick down grs-router`, ssh više ne radi, pa `up`.
8. `/export`.

Automatska provjera: `./vj2/test.sh`.
