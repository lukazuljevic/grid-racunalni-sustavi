#!/usr/bin/env bash
# Vjezba 4, korak 1: VM grs-nas (Debian 13, 1 GB RAM, 1 CPU, 12 GB disk), odmah u mrezi "lan".
# Instalacija ide kroz router (DHCP + internet od grs-router), automatski preko preseeda.
set -euo pipefail
P="$(cd "$(dirname "$0")/.." && pwd)"
VM=grs-nas
ISO="$P/preuzimanja/debian-13.7.0-amd64-netinst.iso"
AUTO_ISO="$P/preuzimanja/debian-13-grs-nas-auto.iso"
VMDIR="$HOME/VirtualBox VMs/$VM"
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT

cat > "$WORK/isolinux.cfg" <<'EOF'
path
prompt 0
timeout 1
default auto
label auto
	kernel /install.amd/vmlinuz
	append auto=true priority=critical preseed/file=/cdrom/preseed.cfg vga=788 initrd=/install.amd/initrd.gz --- quiet
EOF
cp "$HOME/.ssh/id_ed25519.pub" "$WORK/authorized_keys"
rm -f "$AUTO_ISO"
xorriso -indev "$ISO" -outdev "$AUTO_ISO" -map "$P/vj4/preseed-nas.cfg" /preseed.cfg \
  -map "$WORK/authorized_keys" /authorized_keys -map "$WORK/isolinux.cfg" /isolinux/isolinux.cfg \
  -boot_image any replay >/dev/null 2>&1

VBoxManage createvm --name "$VM" --ostype Debian_64 --register
VBoxManage modifyvm "$VM" --memory 1024 --cpus 1 --firmware bios \
  --graphicscontroller vmsvga --vram 16 --audio-enabled off \
  --nic1 intnet --intnet1 lan --boot1 dvd --boot2 disk --boot3 none --boot4 none
VBoxManage createmedium disk --filename "$VMDIR/$VM.vdi" --size 12288 --variant Standard
# SATA s 4 porta: 0 = sistemski disk, 1 = DVD, 2 i 3 = podatkovni diskovi (korak 5)
VBoxManage storagectl "$VM" --name SATA --add sata --controller IntelAhci --portcount 4
VBoxManage storageattach "$VM" --storagectl SATA --port 0 --device 0 --type hdd --medium "$VMDIR/$VM.vdi"
VBoxManage storageattach "$VM" --storagectl SATA --port 1 --device 0 --type dvddrive --medium "$AUTO_ISO"

VBoxManage startvm "$VM" --type headless
until VBoxManage showvminfo "$VM" --machinereadable | grep -q '^VMState="poweroff"'; do sleep 20; done
VBoxManage storageattach "$VM" --storagectl SATA --port 1 --device 0 --type dvddrive --medium emptydrive
VBoxManage modifyvm "$VM" --boot1 disk --boot2 none
VBoxManage startvm "$VM" --type headless
echo "VM $VM je instaliran i pokrenut."
