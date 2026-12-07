# Vježba 1: Virtualna računalna okolina

## Što smo napravili (u jednoj rečenici)
Na laptopu (domaćin) radi VirtualBox (hipervizor tipa 2). U njemu je VM `grs-debian` s Debianom 13 bez grafičkog sučelja. VM ima dva mrežna adaptera: NAT za internet i Host-only da mu domaćin može pristupiti SSH-om. Prije pokusa smo napravili snapshot `cista-instalacija` i na njemu provjerili povratak.

## Postavke VM-a
| Postavka | Vrijednost | Zašto |
|---|---|---|
| RAM / CPU | 2048 MB / 2 | prema uputama |
| Disk | 20 GB, dinamički VDI | *thin provisioning*: na domaćinu zauzima samo ono što je stvarno zapisano |
| Adapter 1 | NAT → `enp0s3`, 10.0.2.15 | izlaz na internet (apt, ping, curl) |
| Adapter 2 | Host-only `vboxnet0` → `enp0s8`, 192.168.56.10x | stalna adresa na kojoj domaćin vidi VM (SSH) |
| Korisnik | `student` (lozinka u `.tajne`), root lozinka prazna | Debian tada instalira `sudo` i stavi korisnika u grupu sudo |
| Paketi | SSH server + standard system utilities, bez desktopa | VM se koristi samo preko SSH-a |

**Napomena:** Debian smo instalirali automatski, preko preseed datoteke (`vj1/preseed.cfg`). Ona sadrži točno one odgovore koje upute traže u ručnoj instalaciji (jezik, lokacija, particije, paketi). Rezultat je isti kao ručna instalacija. Preseed usput upiše `enp0s8` u `/etc/network/interfaces` (korak 4.3 iz uputa) i doda javni SSH ključ domaćina.

**Ostale razlike u odnosu na upute:**
- `curl` nije dio paketa "standard utilities" u Debianu 13, pa smo ga doinstalirali (`sudo apt install curl`), jer ga upute koriste za provjeru.
- **Privremeno:** `student` ima `sudo` bez lozinke (`/etc/sudoers.d/student`), da skripte mogu raditi same. **To ćemo maknuti** kad završimo sve vježbe, pa će `sudo` opet tražiti lozinku kao u uputama.

**Stanje danas:** od vježbe 2 Debian više nije na NAT + Host-only, nego u mreži `lan` iza routera. Stanje iz vježbe 1 je sačuvano u snapshotovima `cista-instalacija` i `prije-routera`. `vj1/test.sh` vrijedi samo za to stanje.

## Mreža: zašto dva adaptera
```
Internet ── NAT (VirtualBox) ── enp0s3 10.0.2.15 ┐
                                                 grs-debian
Domaćin 192.168.56.1 ── Host-only ── enp0s8 .10x ┘
```
| Način | VM → internet | Domaćin → VM | VM ↔ VM |
|---|---|---|---|
| NAT | da | samo port forward | ne |
| NAT Network | da | samo port forward | da |
| Bridged | da | da | da |
| **Host-only** | ne | **da** | da |
| Internal | ne | ne | da (koristimo od vježbe 2) |

- **NAT** daje internet, ali VM je "skriven" iza VirtualBoxa: domaćin ne može inicirati vezu prema njemu.
- **Host-only** daje adresu dostupnu s domaćina, ali nema internet.
- Zajedno: jedna mreža za promet prema van, druga za upravljanje. Tako se radi i na pravim poslužiteljima.
- **S jednim adapterom:**
  - samo NAT: nema SSH-a s domaćina (osim uz port forwarding),
  - samo Host-only: nema interneta, pa ni `apt install`.

`ip route` pokazuje `default via 10.0.2.2 dev enp0s3`, dakle promet prema internetu ide kroz NAT.

## SSH
- `ssh grs-debian`: alias iz `~/.ssh/config`, prijava **ključem** (ed25519), bez lozinke.
- Javni ključ je na VM-u u `~/.ssh/authorized_keys`, a privatni nikad ne napušta laptop.
- Upute kažu da će prijava ključem biti obavezna u završnom projektu.

## Snapshot
1. VM ugašen, pa snapshot `cista-instalacija`.
2. Pokvarili smo ga: `sudo apt purge -y openssh-server`, pa SSH javlja `Connection refused`.
3. Ugasili VM, vratili snapshot (Restore), pokrenuli ga, i SSH opet radi.

Snapshot ne kopira cijeli disk. Od trenutka snimanja VirtualBox promjene piše u zasebnu *differencing* datoteku, a izvorni disk ostaje netaknut.

## Pitanja s prezentacije (i odgovori)

**1. Koja je razlika između hipervizora tipa 1 i tipa 2? Kojeg je tipa VirtualBox?**
- **Tip 1 (bare-metal)** radi izravno na hardveru, bez OS-a ispod sebe. Primjeri: VMware ESXi, Hyper-V, KVM/Proxmox, Xen. Koristi se u poslužiteljima i podatkovnim centrima.
- **Tip 2 (hosted)** je obična aplikacija na OS-u domaćina. Primjeri: VirtualBox, VMware Workstation, Parallels. Koristi se za razvoj, testiranje i učenje.
- **VirtualBox je tip 2.**
- Granica je danas mutna: KVM je modul Linux jezgre, a WSL2 je VM na Hyper-V-u.

**2. Što je hardverski potpomognuta virtualizacija i zašto je potrebna?**
- Procesor ima posebne instrukcije za virtualizaciju: **Intel VT-x** ili **AMD-V** (naš laptop ima AMD-V).
- Gostujući OS izvršava privilegirane instrukcije, a CPU ih sam "uhvati" i preda hipervizoru. Hipervizor ih zato ne mora prevoditi softverski (binarno prevođenje), što je bilo sporo i složeno.
- Bez nje VirtualBox danas uopće ne pokreće 64-bitne goste. Uključuje se u BIOS/UEFI-ju.
- Linux provjera: `grep -cE 'vmx|svm' /proc/cpuinfo` (rezultat > 0 znači da je podržano).

**3. Po čemu se virtualni stroj razlikuje od kontejnera?**

| | VM | Kontejner |
|---|---|---|
| Jezgra | svaki VM ima **svoju** | svi dijele jezgru **domaćina** |
| Izolacija | jača (hardverska granica) | slabija (namespaces + cgroups) |
| Veličina | gigabajti | megabajti |
| Pokretanje | desetci sekundi | ispod sekunde |

Demo: u VM-u `uname -r` pokazuje Debianovu jezgru. `docker run --rm debian:13 uname -r` pokazuje jezgru domaćina.

**4. Zašto VM ima dva mrežna adaptera i što bi se dogodilo sa samo jednim?**
Vidi odjeljak "Mreža" iznad. NAT služi za internet, a Host-only za pristup s domaćina. Sa samo NAT-om nema SSH-a s domaćina, a sa samo Host-onlyjem nema interneta.

**5. Zašto snapshot nije zamjena za backup?**
- Snapshot živi **na istom disku** kao VM. Ako disk domaćina otkaže, nestanu i VM i snapshot.
- Svaki snapshot usporava disk VM-a, jer se čita kroz lanac datoteka.
- Backup je kopija na **drugom** mediju ili lokaciji.
- Ista ideja vraća se u vježbi 4: RAID nije backup.

## Redoslijed demonstracije
1. VirtualBox: postavke VM-a (RAM, CPU, oba adaptera).
2. `ip a` i `ip route` u VM-u, uz objašnjenje svake adrese.
3. `ping -c 3 debian.org` i `curl -I https://www.debian.org`.
4. `ssh grs-debian` s domaćina.
5. Popis snapshotova (`VBoxManage snapshot grs-debian list`) i objašnjenje povratka.

Automatska provjera: `./vj1/test.sh`.
