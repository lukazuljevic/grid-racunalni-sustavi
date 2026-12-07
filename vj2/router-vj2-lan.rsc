# Vjezba 2, korak 6: lokalna mreza iza routera (DHCP, DNS, NAT)
# Primjena (svaka naredba posebno; -n da ssh ne pojede ostatak datoteke):
#   grep -v '^#' vj2/router-vj2-lan.rsc | grep -v '^$' | while read -r c; do ssh -n grs-router "$c"; done
# ili rucno: kopirati naredbe u WinBox -> New Terminal

# 1. adresa routera u lokalnoj mrezi (router postaje gateway)
/ip address add address=192.168.88.1/24 interface=ether2 comment="LAN"
# 2. raspon adresa koje se dijele uredajima
/ip pool add name=lan-pool ranges=192.168.88.10-192.168.88.100
# 3. DHCP posluzitelj na ether2
/ip dhcp-server add name=lan-dhcp interface=ether2 address-pool=lan-pool
/ip dhcp-server network add address=192.168.88.0/24 gateway=192.168.88.1 dns-server=192.168.88.1
# 4. router odgovara na DNS upite iz lokalne mreze
/ip dns set allow-remote-requests=yes
# 5. NAT: lokalne adrese prevode se u adresu ether1
/ip firewall nat add chain=srcnat out-interface=ether1 action=masquerade comment="NAT prema internetu"
