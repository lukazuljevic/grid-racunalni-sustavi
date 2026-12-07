# Vjezba 3, korak 5: lanac INPUT (stiti sam router). Primjenjuje se u Safe Modeu:
#   ./vj3/safe-mode.exp vj3/vatrozid-input.rsc
/ip firewall filter add chain=input connection-state=established,related,untracked action=accept comment="IN: postojece veze"
/ip firewall filter add chain=input connection-state=invalid action=drop comment="IN: neispravni paketi"
/ip firewall filter add chain=input protocol=icmp action=accept comment="IN: ping"
/ip firewall filter add chain=input in-interface=ether3 action=accept comment="IN: upravljanje (ether3)"
/ip firewall filter add chain=input in-interface=wg-grupa action=accept comment="IN: upravljanje kroz VPN"
/ip firewall filter add chain=input in-interface=ether2 protocol=udp dst-port=53,67 action=accept comment="IN: DNS i DHCP servisi"
/ip firewall filter add chain=input in-interface=ether2 protocol=tcp dst-port=53 action=accept comment="IN: DNS (TCP) servisi"
/ip firewall filter add chain=input in-interface=vlan20-iot protocol=udp dst-port=53,67 action=accept comment="IN: DNS i DHCP IoT"
/ip firewall filter add chain=input action=drop comment="IN: sve ostalo"
