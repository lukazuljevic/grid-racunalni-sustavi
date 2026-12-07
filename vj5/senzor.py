#!/usr/bin/env python3
# Simulirani senzor: svakih 10 s objavljuje temperaturu i vlagu na MQTT posrednika.
import json, os, random, time
from datetime import datetime, timezone
import paho.mqtt.client as mqtt

POSREDNIK = os.environ.get("MQTT_POSREDNIK", "debian.grs.lan")
KORISNIK = os.environ["MQTT_KORISNIK"]
LOZINKA = os.environ["MQTT_LOZINKA"]
UREDJAJ = "grs-iot"
TEMA_MJERENJE = f"senzori/{UREDJAJ}/mjerenje"
TEMA_STATUS = f"senzori/{UREDJAJ}/status"
INTERVAL = 10

def on_connect(client, userdata, flags, reason_code, properties=None):
    print(f"Spojen na {POSREDNIK}: {reason_code}", flush=True)
    # nakon (ponovnog) spajanja javi da je senzor živ; zadržana poruka
    client.publish(TEMA_STATUS, "online", qos=1, retain=True)

client = mqtt.Client(mqtt.CallbackAPIVersion.VERSION2, client_id=UREDJAJ)
client.username_pw_set(KORISNIK, LOZINKA)
# oporuka: posrednik je objavi ako veza nestane bez urednog odjavljivanja
client.will_set(TEMA_STATUS, "offline", qos=1, retain=True)
client.on_connect = on_connect
client.connect(POSREDNIK, 1883, keepalive=30)
client.loop_start()  # mrežna petlja u pozadini; sama se ponovno spaja

temperatura = 21.0
while True:
    temperatura += random.uniform(-0.3, 0.3)
    mjerenje = {
        "uredjaj": UREDJAJ,
        "vrijeme": datetime.now(timezone.utc).isoformat(timespec="seconds"),
        "temperatura": round(temperatura, 1),
        "vlaga": round(random.uniform(40, 60), 1),
    }
    client.publish(TEMA_MJERENJE, json.dumps(mjerenje), qos=1)
    print(mjerenje, flush=True)
    time.sleep(INTERVAL)
