# 2026-11-08 18:20:39 by RouterOS 7.25.1
# system id = EKXYwPhKqCP
#
/ip dhcp-server network
add address=192.168.88.0/24 dns-server=192.168.88.1 gateway=192.168.88.1
/ip pool
add name=lan-pool ranges=192.168.88.10-192.168.88.100
/interface ethernet
set [ find default-name=ether1 ] disable-running-check=no
set [ find default-name=ether2 ] disable-running-check=no
set [ find default-name=ether3 ] disable-running-check=no
/interface wireguard
add comment="VPN za udaljeni pristup" listen-port=13231 mtu=1420 name=\
    wg-grupa
/interface wireguard peers
add allowed-address=10.10.10.2/32 !client-listen-port comment=\
    "domacin (laptop)" interface=wg-grupa name=peer1 public-key=\
    "lrRcaYUHPnhTV4s3Gk6doYUZPAynWPVsNaFLDZCbeR8="
/ip address
add address=192.168.88.1/24 comment=LAN interface=ether2 network=192.168.88.0
add address=10.10.10.1/24 comment=VPN interface=wg-grupa network=10.10.10.0
/ip dhcp-client
add interface=ether1 name=client1
add add-default-route=no interface=ether3 name=client2 use-peer-dns=no
/ip dhcp-server
add address-pool=lan-pool interface=ether2 name=lan-dhcp
/ip dns
set allow-remote-requests=yes
/ip firewall nat
add action=masquerade chain=srcnat comment="NAT prema internetu" \
    out-interface=ether1
/system identity
set name=grs-router
/user ssh-keys
add info=Luka@DESKTOP-PB3JBL1 key="ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJgHWeR\
    6DhOF0o6ciXQcw/rf8cotPGli4/2cNMHYdkEC Luka@DESKTOP-PB3JBL1" user=admin
