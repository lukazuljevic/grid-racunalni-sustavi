#!/usr/bin/env python3
# Sakupljač: prima mjerenja s posrednika i zapisuje ih u dnevne CSV datoteke na NAS-u.
import csv, json, os
from pathlib import Path
import paho.mqtt.client as mqtt

POSREDNIK = os.environ.get("MQTT_POSREDNIK", "debian.grs.lan")
KORISNIK = os.environ["MQTT_KORISNIK"]
LOZINKA = os.environ["MQTT_LOZINKA"]
MAPA = Path(os.environ.get("MAPA", "/mnt/nfs/senzori"))
POLJA = ["vrijeme", "uredjaj", "temperatura", "vlaga"]

def on_connect(client, userdata, flags, reason_code, properties=None):
    print(f"Spojen na {POSREDNIK}: {reason_code}", flush=True)
    client.subscribe("senzori/+/mjerenje", qos=1)
    client.subscribe("senzori/+/status", qos=1)

def on_message(client, userdata, msg):
    tekst = msg.payload.decode()
    if msg.topic.endswith("/status"):
        print(f"{msg.topic} = {tekst}", flush=True)
        return
    mjerenje = json.loads(tekst)
    datoteka = MAPA / (mjerenje["vrijeme"][:10] + ".csv")  # npr. 2026-11-10.csv
    nova = not datoteka.exists()
    with datoteka.open("a", newline="") as f:
        pisac = csv.DictWriter(f, fieldnames=POLJA, extrasaction="ignore")
        if nova:
            pisac.writeheader()
        pisac.writerow(mjerenje)

MAPA.mkdir(parents=True, exist_ok=True)
# stalni ID i clean_session=False: trajna sesija, posrednik čuva poruke dok nas nema
client = mqtt.Client(mqtt.CallbackAPIVersion.VERSION2, client_id="sakupljac",
                     clean_session=False)
client.username_pw_set(KORISNIK, LOZINKA)
client.on_connect = on_connect
client.on_message = on_message
client.connect(POSREDNIK, 1883, keepalive=30)
client.loop_forever()  # mrežna petlja u glavnoj niti; sama se ponovno spaja
