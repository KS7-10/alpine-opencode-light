#Requires -Version 5.1
# Seamless Alpine Linux on VirtualBox (no serial automation!): cloudinit + NoCloud + NAT SSH + run tests inside.
# Nothing personal; nothing hardware persisted; NO secrets committed. Temporary scratch VM. `mobile os` untouched.
# OpenCode itself is NOT offline; offline poker test is. Honest: prints PASS/WARN/FAIL; doesn't fake.
param(
  [string]$Name = "aol-poker",
  [string]$Repo = "C:\Users\Karan\Documents\opencode light",
  [string]$Work = "$env:TEMP\aol-vbox",
  [int]$MemoryMB = 4096,
  [int]$SshPort = 2222,
  [string]$VBoxManage = "C:\Program Files\Oracle\VirtualBox\VBoxManage.exe",
  [string]$QemuImg = "C:\Program Files\qemu\qemu-img.exe"
)
$ErrorActionPreference = "Continue"
if(-not (Test-Path $VBoxManage)){ throw "VBoxManage not found at $VBoxManage (VirtualBox 7; adjust -VBoxManage)" }
$vb = $VBoxManage

$alpine = "alpine-3.24.2-x86_64-cloudinit-metal-r0.qcow2"
$url = "https://dl-cdn.alpinelinux.org/alpine/latest-stable/releases/cloud/$alpine"
New-Item -ItemType Directory -Force $Work | Out-Null
$qcow2 = Join-Path $Work $alpine
$vdi   = Join-Path $Work "alpine.vdi"
$seed  = Join-Path $Work "seed"
$seedIso = Join-Path $Work "seed.iso"
$key   = Join-Path $Work "id_ed25519"
$repoTar = Join-Path $Work "repo.tar"
$serial = Join-Path $Work "serial.log"

Write-Host "[1] fetch Alpine cloudinit + sha512"
if(-not (Test-Path $qcow2)){ curl.exe -fsSL -o $qcow2 $url 2>$null; curl.exe -fsSL -o "$qcow2.sha512" "$url.sha512" 2>$null }
# verify sha512 if available
if(Test-Path "$qcow2.sha512"){
  $want = (Get-Content "$qcow2.sha512").Split()[0]
  $got  = (Get-FileHash $qcow2 -Algorithm SHA512).Hash.ToLower()
  if($want -and ($want.ToLower() -ne $got)){ throw "sha512 mismatch" }
}

Write-Host "[2] convert qcow2 -> vdi"
if(-not (Test-Path $vdi)){
  $raw = Join-Path $Work "alpine.raw"
  if(Test-Path $QemuImg){ & $QemuImg convert -O raw $qcow2 $raw } else { throw "qemu-img needed at $QemuImg" }
  & $vb convertfromraw $raw $vdi --format VDI 2>$null
  Remove-Item $raw -Force -ErrorAction SilentlyContinue
}

Write-Host "[3] NoCloud seed (cloud-init; no secrets committed; temporary pw + key in scratch)"
New-Item -ItemType Directory -Force $seed | Out-Null
ssh-keygen.exe -t ed25519 -f $key -N '""' -q 2>$null | Out-Null
$pub = (Get-Content "$key.pub" -Raw).Trim()
$userData = @"
#cloud-config
hostname: aol
ssh_pwauth: true
disable_root: false
users:
  - name: root
    ssh_authorized_keys:
      - $pub
chpasswd:
  expire: false
  list: |
    root:aol
package_update: true
packages:
  - nodejs
  - npm
  - git
  - ca-certificates
  - openssh
  - xz
  - curl
  - busybox
  - virtualbox-guest-additions
write_files:
  - path: /etc/ssh/sshd_config.d/00-aol.conf
    content: |
      PermitRootLogin yes
      PubkeyAuthentication yes
      PasswordAuthentication yes
runcmd:
  - [ rc-update, add, sshd, default ]
  - [ rc-service, sshd, start ]
  - [ modprobe, vboxsf ]
"@
Set-Content (Join-Path $seed "user-data") $userData -NoNewline
Set-Content (Join-Path $seed "meta-data") "instance-id: aol`nlocal-hostname: aol`n" -NoNewline
Set-Content (Join-Path $seed "network-config") "version: 1`nconfig:`n  - type: physical`n    name: eth0`n    subnets: [ { type: dhcp } ]`n" -NoNewline
$mk = Join-Path $Work "make-seed.py"
@'
import pycdlib,sys,os
d=sys.argv[1]; out=sys.argv[2]
iso=pycdlib.PyCdlib(); iso.new(joliet=3, rock_ridge="1.09", vol_ident="cidata")
for name in ("user-data","meta-data","network-config"):
    p=os.path.join(d,name)
    if os.path.exists(p):
        with open(p,"rb") as f: data=f.read()
        iso.add_fp(__import__("io").BytesIO(data), len(data), "/"+name.upper().replace("-","_"), rr_name=name, joliet_path="/"+name)
iso.write(out); iso.close()
'@ | Set-Content $mk -NoNewline
python $mk $seed $seedIso

Write-Host "[4] register + start VirtualBox VM (4096 MB, NAT ssh, no GPU, no serial automation)"
& $vb unregistervm $Name --delete 2>$null | Out-Null
& $vb createvm --name $Name --ostype Linux26_64 --register | Out-Null
& $vb modifyvm $Name --memory $MemoryMB --vram 16 --nic1 nat --natpf1 "ssh,tcp,127.0.0.1,$SshPort,,22" --graphicscontroller vmsvga --audio-driver none --usb off --uart1 0x3F8 4 --uartmode1 file "$serial" | Out-Null
& $vb storagectl $Name --name SATA --add sata --controller IntelAhci | Out-Null
& $vb storageattach $Name --storagectl SATA --port 0 --device 0 --type hdd --medium $vdi | Out-Null
& $vb storageattach $Name --storagectl SATA --port 1 --device 0 --type dvddrive --medium $seedIso | Out-Null
& $vb startvm $Name --type headless 2>&1 | Out-Null

Write-Host "[5] wait for SSH"
$sshBase = @("-i",$key,"-o","StrictHostKeyChecking=no","-o","UserKnownHostsFile=/dev/null","-o","BatchMode=yes","-o","ConnectTimeout=5","-p",$SshPort,"root@127.0.0.1")
$deadline=(Get-Date).AddSeconds(240); $ready=$false
while((Get-Date)-lt $deadline){ if((& ssh.exe @sshBase "true" 2>$null) -eq $null -and $LASTEXITCODE -eq 0){ $ready=$true; break }; Start-Sleep -Seconds 3 }
if(-not $ready){ Write-Host "SSH not ready; dumping serial log"; if(Test-Path $serial){ Get-Content $serial -Tail 30 }; & $vb controlvm $Name poweroff 2>$null|Out-Null; throw "SSH not ready inside VirtualBox Alpine" }

Write-Host "[6] copy repo (excluding .git/dist/node_modules) read-only-ish + run tests INSIDE emulator"
tar.exe -cf $repoTar -C $Repo --exclude=.git --exclude=dist --exclude=node_modules .
& scp.exe -i $key -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -P $SshPort $repoTar "root@127.0.0.1:/tmp/repo.tar" | Out-Null
& ssh.exe @sshBase "mkdir -p /mnt/aol && tar xf /tmp/repo.tar -C /mnt/aol && git config --global --add safe.directory /mnt/aol || true"

Write-Host "== test/alpine-vm-test.sh =="
& ssh.exe @sshBase "REPO=/mnt/aol sh /mnt/aol/test/alpine-vm-test.sh"
$t1=$LASTEXITCODE
Write-Host "== test/alpine-poker.sh (offline poker, no network) =="
& ssh.exe @sshBase "SCRATCH=/tmp/aol-poker sh /mnt/aol/test/alpine-poker.sh"
$t2=$LASTEXITCODE

Write-Host "== test/qemu-poker-test.sh (OpenCode-in-Alpine attempt; honest) =="
& ssh.exe @sshBase "REPO=/mnt/aol sh /mnt/aol/test/qemu-poker-test.sh"
$t3=$LASTEXITCODE

Write-Host "[7] poweroff + cleanup"
& $vb controlvm $Name poweroff 2>$null | Out-Null
Start-Sleep -Seconds 3
& $vb unregistervm $Name --delete 2>$null | Out-Null
Write-Host "RESULT vm-test=$t1 poker=$t2 opencode-poker=$t3"
if($t1 -ne 0 -or $t2 -ne 0){ throw "a test inside VirtualBox failed" }
