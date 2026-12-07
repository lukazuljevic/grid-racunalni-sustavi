# Vjezba 5, korak 4: IoT zona smije samo MQTT prema Debianu (ispred "FWD: sve ostalo")
/ip firewall filter add chain=forward in-interface=vlan20-iot dst-address=192.168.88.10 protocol=tcp dst-port=1883 action=accept comment="FWD: IoT -> MQTT" place-before=[find comment="FWD: sve ostalo"]
