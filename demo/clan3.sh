#!/usr/bin/env bash
# Clan 3: IoT i MQTT (vjezba 5) i put jednog mjerenja. Oko 3,5 minute.
# Dodatne stavke (samo ako profesor pita) su u ./demo/dodatno.sh
source "$(dirname "$0")/zajednicko.sh"
SAK="$(tajna MQTT_SAKUPLJAC_PASS)"; SEN="$(tajna MQTT_SENZOR_PASS)"
NAS_CSV='"$(ls /srv/dev-disk-by-uuid-*/podaci/senzori/*.csv | tail -n 1)"'   # najnovija CSV datoteka na NAS-u
DEB_CSV='"$(ls /mnt/nfs/senzori/*.csv | tail -n 1)"'                         # ista datoteka gledana s Debiana
# usluge moraju ostati upaljene i ako se skripta prekine usred pokusa
trap 'izvrsi debian "sudo systemctl start sakupljac" >/dev/null 2>&1; izvrsi iot "sudo systemctl start senzor" >/dev/null 2>&1' EXIT
naslov "ČLAN 3 · IoT, MQTT i put jednog mjerenja (vježba 5)" \
       "Prije: VM-ovi i VPN upaljeni, otvoren crtež 'Put jednog mjerenja' iz dokumenta."

korak "Tok podataka i jedino novo pravilo vatrozida"
reci "Senzor na IoT-u svakih 10 s objavi mjerenje (JSON) posredniku Mosquitto na Debianu. Sakupljač na Debianu ga prima i piše redak u CSV na NAS-u."
reci "Senzor ne piše izravno na NAS: najmanje ovlasti. Iz IoT zone je otvoren samo port 1883 prema Debianu."
opis "jedina rupa iz IoT zone prema servisima: TCP 1883 na Debian; brojač = broj MQTT veza koje je IoT otvorio"
na router '/ip firewall filter print stats where comment="FWD: IoT -> MQTT"'
reci "Jedina rupa iz IoT zone prema servisima: TCP 1883 na 192.168.88.10, iznad 'sve ostalo -> drop'."
reci "Brojač je malen jer broji samo prvi paket svake nove veze. Senzor drži jednu stalnu vezu; njeni ostali paketi prolaze kroz pravilo 'postojeće veze'. Raste kad se senzor ponovno spoji (npr. u pokusu 10b)."

korak "Mjerenja uživo"
opis "senzor na IoT-u objavljuje mjerenje svakih 10 s"
na iot "journalctl -q -u senzor -f -n 2      (10 s)" "timeout 10 journalctl -q -u senzor -f -n 2"
opis "ista mjerenja kao redci CSV-a na RAID polju NAS-a"
na nas "tail -f -n 2 <najnoviji CSV na RAID polju>      (10 s)" "timeout 10 tail -f -n 2 $NAS_CSV"
reci "Isti podaci: senzor ih šalje, a 10 s kasnije redak je na disku NAS-a."

korak "Prava na posredniku (prijava i ACL)"
opis "klijent bez korisničkog imena: posrednik ga odbija"
na debian "mosquitto_sub -h debian.grs.lan -t '#'" "timeout 5 mosquitto_sub -h debian.grs.lan -t '#'"
reci "Anonimni klijent je odbijen: 'not authorised'."
opis "korisnik senzor smije samo pisati: čitanjem ne dobije ništa (ACL)"
na debian "mosquitto_sub -h debian.grs.lan -u senzor -P '$SEN' -t 'senzori/#' -v      (6 s)" \
          "timeout 6 mosquitto_sub -h debian.grs.lan -u senzor -P '$SEN' -t 'senzori/#' -v || echo '(6 s: nista nije stiglo)'"
reci "Korisnik senzor smije samo pisati, ne i čitati (ACL). Odbijeno čitanje je tiho: ništa ne stiže."

korak "Pokus 10a: sakupljač stoji 20 s, nijedno mjerenje se ne gubi"
opis "zaustavljamo sakupljač; senzor i dalje šalje"
prikazi debian "sudo systemctl stop sakupljac"
if pitaj; then
  OD=$(date -u -d '-15 sec' +%Y-%m-%dT%H:%M:%S)   # prikazat cemo mjerenja od malo prije zaustavljanja
  izvrsi debian "sudo systemctl stop sakupljac"; echo "  sakupljac zaustavljen u $(date -u +%T) UTC"
  odbrojavanje 20
fi
opis "palimo sakupljač: posrednik mu preda mjerenja koja je čuvao"
na debian "sudo systemctl start sakupljac"
izvrsi debian "sudo systemctl start sakupljac" >/dev/null 2>&1; echo "  sakupljac radi od $(date -u +%T) UTC"; sleep 3
opis "sva mjerenja od zaustavljanja do sada: i ona iz pauze su tu, razmak 10 s bez rupe"
if [ -n "${OD:-}" ]; then
  na debian "awk -F, 'NR > 1 && \$1 >= \"$OD\"' <najnoviji CSV>" "awk -F, -v od=$OD 'NR > 1 && \$1 >= od' $DEB_CSV"
else
  na debian "tail -n 5 <najnoviji CSV>" "tail -n 5 $DEB_CSV"
fi
reci "Mjerenja i iz vremena pauze su tu, razmak 10 s bez rupe. Trajna sesija (clean_session=False) + QoS 1: posrednik ih je čuvao."

korak "Pokus 10b: oporuka (senzor nestane -> offline)"
opis "pratimo status senzora dok ga gasimo i palimo"
prikazi debian "mosquitto_sub -h debian.grs.lan -u sakupljac -P '$SAK' -t 'senzori/+/status' -v"
prikazi iot "sudo systemctl stop senzor   ...   sudo systemctl start senzor"
if pitaj; then
  izvrsi debian "timeout 15 mosquitto_sub -h debian.grs.lan -u sakupljac -P '$SAK' -t 'senzori/+/status' -v" &
  sleep 3; echo "  -- zaustavljam senzor";  izvrsi iot "sudo systemctl stop senzor"
  sleep 6; echo "  -- pokrecem senzor";     izvrsi iot "sudo systemctl start senzor"
  wait
fi
izvrsi iot "sudo systemctl start senzor" >/dev/null 2>&1
reci "Prvi 'online' je zadržana poruka (stiže odmah). 'offline' je objavio posrednik u ime senzora: oporuka. Zatim opet 'online'."

korak "Put jednog mjerenja: isto mjerenje na tri mjesta"
LINE=$(izvrsi debian "tail -n 1 $DEB_CSV"); TS=${LINE%%,*}
echo "  Uzimamo zadnje mjerenje: ${B}$TS${X}"
opis "1) senzor ga je poslao (IoT)"
na iot "journalctl -q -u senzor -n 30 --no-pager | grep $TS"
opis "2) sakupljač ga je zapisao u /mnt/nfs (Debian)"
na debian "grep $TS /mnt/nfs/senzori/*.csv"
opis "3) redak je fizički na RAID polju (NAS)"
na nas "grep $TS /srv/dev-disk-by-uuid-*/podaci/senzori/*.csv"
reci "senzor.py (QoS 1) -> oznaka VLAN 20 -> vatrozid, pravilo 1883 -> Mosquitto (lozinka, ACL) -> sakupljac.py -> NFS -> ext4 na RAID 1."
kraj
