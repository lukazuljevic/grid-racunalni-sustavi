#!/usr/bin/env bash
# Faza 0: priprema domacina (Fedora 43) za vjezbe iz Grid racunalnih sustava.
# Idempotentno: moze se pokrenuti vise puta.
set -euo pipefail
P="$(cd "$(dirname "$0")/.." && pwd)"

echo "== Paketi =="
sudo dnf install -y VirtualBox akmod-VirtualBox wireguard-tools expect xorriso

echo "== VirtualBox kernel modul =="
sudo akmods --force --kernels "$(uname -r)"
sudo usermod -aG vboxusers "$USER"

echo "== KVM ne smije zauzeti AMD-V/VT-x pri ucitavanju (inace VirtualBox ne radi) =="
echo 'options kvm enable_virt_at_load=0' | sudo tee /etc/modprobe.d/kvm-vbox.conf >/dev/null
if lsmod | grep -q '^kvm_amd'; then sudo modprobe -r kvm_amd kvm && sudo modprobe kvm_amd; fi
if lsmod | grep -q '^kvm_intel'; then sudo modprobe -r kvm_intel kvm && sudo modprobe kvm_intel; fi
sudo systemctl restart vboxdrv

echo "== Host-only mreza vboxnet0 (192.168.56.0/24) s DHCP-om =="
VBoxManage list hostonlyifs | grep -q '^Name: *vboxnet0' || VBoxManage hostonlyif create
VBoxManage hostonlyif ipconfig vboxnet0 --ip 192.168.56.1 --netmask 255.255.255.0
NET=HostInterfaceNetworking-vboxnet0
DHCP_ARGS=(--network=$NET --server-ip=192.168.56.100 --netmask=255.255.255.0 \
           --lower-ip=192.168.56.101 --upper-ip=192.168.56.254 --enable)
VBoxManage dhcpserver modify "${DHCP_ARGS[@]}" 2>/dev/null || VBoxManage dhcpserver add "${DHCP_ARGS[@]}"

echo "== Preuzimanja =="
cd "$P/preuzimanja"
DEB=debian-13.7.0-amd64-netinst.iso
B=https://cdimage.debian.org/debian-cd/current/amd64/iso-cd
[ -f SHA256SUMS ] || curl -sLO "$B/SHA256SUMS"
[ -f "$DEB" ] || curl -sLO "$B/$DEB"
grep " $DEB\$" SHA256SUMS | sha256sum -c
CHR=7.25.1
[ -f "chr-$CHR.vdi" ] || { curl -sLO "https://download.mikrotik.com/routeros/$CHR/chr-$CHR.vdi.zip"; unzip -o -q "chr-$CHR.vdi.zip"; }
echo "Gotovo."
