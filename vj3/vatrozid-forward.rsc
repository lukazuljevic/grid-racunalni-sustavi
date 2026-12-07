# Vjezba 3, korak 6: lanac FORWARD (promet kroz router, prema politici iz 2.9). Safe Mode:
#   ./vj3/safe-mode.exp vj3/vatrozid-forward.rsc
/ip firewall filter add chain=forward connection-state=established,related,untracked action=accept comment="FWD: postojece veze"
/ip firewall filter add chain=forward connection-state=invalid action=drop comment="FWD: neispravni paketi"
/ip firewall filter add chain=forward in-interface=ether2 out-interface=ether1 action=accept comment="FWD: servisi -> internet"
/ip firewall filter add chain=forward in-interface=vlan20-iot out-interface=ether1 action=accept comment="FWD: IoT -> internet"
/ip firewall filter add chain=forward in-interface=ether2 out-interface=vlan20-iot action=accept comment="FWD: servisi -> IoT"
/ip firewall filter add chain=forward in-interface=wg-grupa action=accept comment="FWD: VPN -> sve zone"
/ip firewall filter add chain=forward in-interface=ether3 action=accept comment="FWD: upravljanje -> sve zone"
/ip firewall filter add chain=forward connection-nat-state=dstnat action=accept comment="FWD: prosljedeni portovi"
/ip firewall filter add chain=forward action=drop comment="FWD: sve ostalo"
