# Vjezba 3, korak 1: VLAN 20 (IoT zona) na ether2, s vlastitim DHCP-om
# Primjena: grep -v '^#' vj3/router-vj3-vlan.rsc | grep -v '^$' | while read -r c; do ssh -n grs-router "$c"; done

# VLAN sucelje: okviri s oznakom VID 20 na ether2
/interface vlan add name=vlan20-iot vlan-id=20 interface=ether2
# adresa routera u IoT mrezi
/ip address add address=192.168.20.1/24 interface=vlan20-iot comment="IoT"
# DHCP za IoT mrezu
/ip pool add name=iot-pool ranges=192.168.20.100-192.168.20.200
/ip dhcp-server add name=iot-dhcp interface=vlan20-iot address-pool=iot-pool
/ip dhcp-server network add address=192.168.20.0/24 gateway=192.168.20.1 dns-server=192.168.20.1
