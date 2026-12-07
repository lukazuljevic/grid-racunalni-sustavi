#!/usr/bin/env bash
# Vjezba 2, koraci 1-3: VM grs-router (MikroTik CHR) s tri adaptera,
# prva prijava preko serijske konzole, ime routera, DHCP klijent na ether3, SSH kljuc.
set -euo pipefail
P="$(cd "$(dirname "$0")/.." && pwd)"
VM=grs-router
CHR_VDI="$P/preuzimanja/chr-7.25.1.vdi"
VMDIR="$HOME/VirtualBox VMs/$VM"
SOCK="$VMDIR/konzola.sock"

echo "== Korak 1: VM, 512 MB, 1 CPU, CHR disk, 3 adaptera =="
if VBoxManage list vms | grep -q "\"$VM\""; then
  echo "VM $VM vec postoji, preskacem izradu."
  VBoxManage list runningvms | grep -q "\"$VM\"" || VBoxManage startvm "$VM" --type headless
else
VBoxManage createvm --name "$VM" --ostype Other_64 --register
mkdir -p "$VMDIR"
cp "$CHR_VDI" "$VMDIR/$VM.vdi"
VBoxManage modifyvm "$VM" --memory 512 --cpus 1 --firmware bios --audio-enabled off \
  --graphicscontroller vmsvga --vram 16 \
  --nic1 nat \
  --nic2 intnet --intnet2 lan \
  --nic3 hostonly --hostonlyadapter3 vboxnet0 \
  --nictype1 82540EM --nictype2 82540EM --nictype3 82540EM \
  --uart1 0x3F8 4 --uart-mode1 server "$SOCK" \
  --boot1 disk --boot2 none --boot3 none --boot4 none
VBoxManage storagectl "$VM" --name SATA --add sata --controller IntelAhci --portcount 1
VBoxManage storageattach "$VM" --storagectl SATA --port 0 --device 0 --type hdd --medium "$VMDIR/$VM.vdi"
VBoxManage startvm "$VM" --type headless
fi

echo "== Korak 2: prva prijava (admin, prazna lozinka -> nova lozinka) =="
ADMIN_PASS="$(grep '^ROUTER_PASS=' "$P/.tajne" | cut -d= -f2-)"
PUBKEY="$(cat "$HOME/.ssh/id_ed25519.pub")"
sleep 25
expect <<EOF
set timeout 120
spawn socat - {UNIX-CONNECT:$SOCK}
send "\r"
expect "Login:"
send "admin\r"
expect "Password:"
send "\r"
expect {
  -re {software license.*\[Y/n\]} { send "n\r"; exp_continue }
  -re {new password>} { send "$ADMIN_PASS\r"; exp_continue }
  -re {repeat new password>} { send "$ADMIN_PASS\r"; exp_continue }
  -re {\] >} {}
}
send "/system identity set name=grs-router\r"
expect -re {\] >}
send "/ip dhcp-client add interface=ether3 add-default-route=no use-peer-dns=no\r"
expect -re {\] >}
send "/user ssh-keys add user=admin key=\"$PUBKEY\"\r"
expect -re {\] >}
send "/interface ethernet print\r"
expect -re {\] >}
send "/ip dhcp-client print\r"
expect -re {\] >}
send "/quit\r"
expect "Login:"
EOF
echo
echo "Router je podesen za upravljanje preko ether3."
