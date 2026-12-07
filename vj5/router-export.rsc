# 2026-11-08 20:19:29 by RouterOS 7.25.1
# system id = EKXYwPhKqCP
#
/ip dhcp-server network
add address=192.168.20.0/24 dns-server=192.168.20.1 gateway=192.168.20.1
add address=192.168.88.0/24 dns-server=192.168.88.1 gateway=192.168.88.1
/ip dns static
add address=192.168.88.1 name=router.grs.lan type=A
add address=192.168.88.10 name=debian.grs.lan type=A
add address=192.168.20.30 name=iot.grs.lan type=A
add address=192.168.88.20 name=nas.grs.lan type=A
/ip pool
add name=lan-pool ranges=192.168.88.10-192.168.88.100
add name=iot-pool ranges=192.168.20.100-192.168.20.200
/interface ethernet
set [ find default-name=ether1 ] disable-running-check=no
set [ find default-name=ether2 ] disable-running-check=no
set [ find default-name=ether3 ] disable-running-check=no
/interface wireguard
add comment="VPN za udaljeni pristup" listen-port=13231 mtu=1420 name=\
    wg-grupa
/interface vlan
add interface=ether2 name=vlan20-iot vlan-id=20
/interface wireguard peers
add allowed-address=10.10.10.2/32 !client-listen-port comment=\
    "domacin (laptop)" interface=wg-grupa name=peer1 public-key=\
    "lrRcaYUHPnhTV4s3Gk6doYUZPAynWPVsNaFLDZCbeR8="
/ip address
add address=192.168.88.1/24 comment=LAN interface=ether2 network=192.168.88.0
add address=10.10.10.1/24 comment=VPN interface=wg-grupa network=10.10.10.0
add address=192.168.20.1/24 comment=IoT interface=vlan20-iot network=\
    192.168.20.0
/ip dhcp-client
add interface=ether1 name=client1
add add-default-route=no interface=ether3 name=client2 use-peer-dns=no
/ip dhcp-server
add address-pool=lan-pool interface=ether2 name=lan-dhcp
add address-pool=iot-pool interface=vlan20-iot name=iot-dhcp
/ip dhcp-server lease
add address=192.168.88.10 client-id=\
    ff:27:95:66:21:0:1:0:1:32:83:6a:3e:8:0:27:64:d3:b0 comment=grs-debian \
    mac-address=08:00:27:95:66:21 server=lan-dhcp
add address=192.168.20.30 client-id=\
    ff:ff:0:0:14:0:1:0:1:32:83:6d:d3:8:0:27:fa:11:a5 comment=grs-iot \
    mac-address=08:00:27:FA:11:A5 server=iot-dhcp
add address=192.168.88.20 comment=grs-nas mac-address=08:00:27:6B:9B:77 \
    server=lan-dhcp
/ip dns
set allow-remote-requests=yes
/ip firewall filter
add action=accept chain=input comment="IN: postojece veze" connection-state=\
    established,related,untracked
add action=drop chain=input comment="IN: neispravni paketi" connection-state=\
    invalid
add action=accept chain=input comment="IN: ping" protocol=icmp
add action=accept chain=input comment="IN: upravljanje (ether3)" \
    in-interface=ether3
add action=accept chain=input comment="IN: upravljanje kroz VPN" \
    in-interface=wg-grupa
add action=accept chain=input comment="IN: DNS i DHCP servisi" dst-port=53,67 \
    in-interface=ether2 protocol=udp
add action=accept chain=input comment="IN: DNS (TCP) servisi" dst-port=53 \
    in-interface=ether2 protocol=tcp
add action=accept chain=input comment="IN: DNS i DHCP IoT" dst-port=53,67 \
    in-interface=vlan20-iot protocol=udp
add action=drop chain=input comment="IN: sve ostalo"
add action=accept chain=forward comment="FWD: postojece veze" \
    connection-state=established,related,untracked
add action=drop chain=forward comment="FWD: neispravni paketi" \
    connection-state=invalid
add action=accept chain=forward comment="FWD: servisi -> internet" \
    in-interface=ether2 out-interface=ether1
add action=accept chain=forward comment="FWD: IoT -> internet" in-interface=\
    vlan20-iot out-interface=ether1
add action=accept chain=forward comment="FWD: servisi -> IoT" in-interface=\
    ether2 out-interface=vlan20-iot
add action=accept chain=forward comment="FWD: VPN -> sve zone" in-interface=\
    wg-grupa
add action=accept chain=forward comment="FWD: upravljanje -> sve zone" \
    in-interface=ether3
add action=accept chain=forward comment="FWD: prosljedeni portovi" \
    connection-nat-state=dstnat
add action=accept chain=forward comment="FWD: IoT -> MQTT" dst-address=\
    192.168.88.10 dst-port=1883 in-interface=vlan20-iot protocol=tcp
add action=drop chain=forward comment="FWD: sve ostalo"
/ip firewall nat
add action=masquerade chain=srcnat comment="NAT prema internetu" \
    out-interface=ether1
add action=dst-nat chain=dstnat comment="web na Debianu" dst-port=8080 \
    in-interface=ether3 protocol=tcp to-addresses=192.168.88.10 to-ports=80
add action=dst-nat chain=dstnat comment="web sucelje NAS-a" dst-port=8081 \
    in-interface=ether3 protocol=tcp to-addresses=192.168.88.20 to-ports=80
/system identity
set name=grs-router
/user ssh-keys
add info=Luka@DESKTOP-PB3JBL1 key="ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJgHWeR\
    6DhOF0o6ciXQcw/rf8cotPGli4/2cNMHYdkEC Luka@DESKTOP-PB3JBL1" user=admin
