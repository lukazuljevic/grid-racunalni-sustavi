#!/usr/bin/env bash
# Vjezba 1: VM grs-debian (Debian 13, bez GUI-ja, SSH) s NAT + Host-only adapterom.
# Instalacija je automatska: preseed.cfg je ugraden u kopiju netinst ISO-a.
set -euo pipefail
P="$(cd "$(dirname "$0")/.." && pwd)"
VM=grs-debian
ISO="$P/preuzimanja/debian-13.7.0-amd64-netinst.iso"
AUTO_ISO="$P/preuzimanja/debian-13-grs-auto.iso"
VMDIR="$HOME/VirtualBox VMs/$VM"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

echo "== 1. ISO s preseedom (automatska instalacija) =="
cat > "$WORK/isolinux.cfg" <<'EOF'
# Automatska instalacija za Grid racunalne sustave (preseed na /cdrom/preseed.cfg)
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
xorriso -indev "$ISO" -outdev "$AUTO_ISO" \
  -map "$P/vj1/preseed.cfg" /preseed.cfg \
  -map "$WORK/authorized_keys" /authorized_keys \
  -map "$WORK/isolinux.cfg" /isolinux/isolinux.cfg \
  -boot_image any replay >/dev/null 2>&1

echo "== 2. VM: 2048 MB, 2 CPU, 20 GB dinamicki disk, NAT + Host-only =="
VBoxManage createvm --name "$VM" --ostype Debian_64 --register
VBoxManage modifyvm "$VM" --memory 2048 --cpus 2 --firmware bios \
  --graphicscontroller vmsvga --vram 16 --audio-enabled off \
  --nic1 nat --nic2 hostonly --hostonlyadapter2 vboxnet0 \
  --boot1 dvd --boot2 disk --boot3 none --boot4 none
VBoxManage createmedium disk --filename "$VMDIR/$VM.vdi" --size 20480 --variant Standard
VBoxManage storagectl "$VM" --name SATA --add sata --controller IntelAhci --portcount 2
VBoxManage storageattach "$VM" --storagectl SATA --port 0 --device 0 --type hdd --medium "$VMDIR/$VM.vdi"
VBoxManage storageattach "$VM" --storagectl SATA --port 1 --device 0 --type dvddrive --medium "$AUTO_ISO"

echo "== 3. Instalacija (VM se sam ugasi kad zavrsi) =="
VBoxManage startvm "$VM" --type headless
SECONDS=0
until VBoxManage showvminfo "$VM" --machinereadable | grep -q '^VMState="poweroff"'; do
  sleep 20; printf '\r  instalacija traje %d min...' $((SECONDS/60))
done
echo

echo "== 4. Makni ISO iz pogona i pokreni s diska =="
VBoxManage storageattach "$VM" --storagectl SATA --port 1 --device 0 --type dvddrive --medium emptydrive
VBoxManage modifyvm "$VM" --boot1 disk --boot2 none
VBoxManage startvm "$VM" --type headless
echo "VM $VM je instaliran i pokrenut."
