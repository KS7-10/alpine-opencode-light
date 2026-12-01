#Requires -Version 5.1
# Alpine cloudinit + NoCloud + networked QEMU + SSH (no serial, no VirtualBox hardening). Test inside emulator.
param(
  [string]$Name="aol-poker",[string]$Repo="C:\Users\Karan\Documents\opencode light",[string]$Work="$env:TEMP\aol-qemu",
  [int]$MemoryMB=4096,[int]$SshPort=2222,[string]$Qemu="C:\Program Files\qemu\qemu-system-x86_64.exe"
)
$ErrorActionPreference="Continue"
if(-not (Test-Path $Qemu)){ throw "QEMU not found at $Qemu" }
$alpine="alpine-3.24.2-x86_64-cloudinit-metal-r0.qcow2"; $url="https://dl-cdn.alpinelinux.org/alpine/latest-stable/releases/cloud/$alpine"
New-Item -ItemType Directory -Force $Work|Out-Null
$qcow2=Join-Path $Work $alpine; $disk=Join-Path $Work "alpine-qemu.qcow2"; $seed=Join-Path $Work "seed"; $seedIso=Join-Path $Work "seed.iso"; $key=Join-Path $Work "id_ed25519"; $repoTar=Join-Path $Work "repo.tar"
Write-Host "[1] fetch Alpine cloudinit + sha512"
if(-not (Test-Path $qcow2)){ curl.exe -fsSL -o $qcow2 $url 2>$null; curl.exe -fsSL -o "$qcow2.sha512" "$url.sha512" 2>$null }
if(Test-Path "$qcow2.sha512"){ $want=(Get-Content "$qcow2.sha512").Split()[0]; $got=(Get-FileHash $qcow2 -Algorithm SHA512).Hash.ToLower(); if($want -and ($want.ToLower() -ne $got)){ throw "sha512 mismatch" } }
Write-Host "[2] copy disk to scratch"
if(-not (Test-Path $disk)){ Copy-Item $qcow2 $disk -Force }
Write-Host "[3] NoCloud seed (cidata; temporary key + pw; nothing committed)"
New-Item -ItemType Directory -Force $seed|Out-Null
ssh-keygen.exe -t ed25519 -f $key -N '' -q 2>$null|Out-Null
$pub=(Get-Content "$key.pub" -Raw).Trim()
@"
#cloud-config
hostname: aol
ssh_pwauth: true
disable_root: false
users:
  - name: root
    ssh_authorized_keys: [ "$pub" ]
chpasswd: { expire: false, list: "root:aol" }
package_update: true
packages: [ nodejs, npm, git, ca-certificates, openssh, xz, curl, busybox ]
write_files:
  - path: /etc/ssh/sshd_config.d/00-aol.conf
    content: |
      PermitRootLogin yes
      PubkeyAuthentication yes
      PasswordAuthentication yes
runcmd:
  - [ rc-update, add, sshd, default ]
  - [ rc-service, sshd, start ]
"@ | Set-Content (Join-Path $seed "user-data") -NoNewline
Set-Content (Join-Path $seed "meta-data") "instance-id: aol`nlocal-hostname: aol`n" -NoNewline
# no custom network-config; rely on cloudinit + QEMU user-net DHCP
$mk=Join-Path $Work "make-seed.py"
@'
import pycdlib,sys,os,io
d=sys.argv[1]; out=sys.argv[2]; iso=pycdlib.PyCdlib(); iso.new(joliet=3,rock_ridge="1.09",vol_ident="cidata")
for name in ("user-data","meta-data"):
    p=os.path.join(d,name)
    if os.path.exists(p):
        data=open(p,"rb").read(); iso.add_fp(io.BytesIO(data),len(data),"/"+name.upper().replace("-","_"),rr_name=name,joliet_path="/"+name)
iso.write(out); iso.close()
'@|Set-Content $mk -NoNewline
python $mk $seed $seedIso
Write-Host "[4] start networked QEMU (4096 MB, hostfwd ssh, no GPU, no serial automation)"
$p=Start-Process $Qemu -PassThru -WindowStyle Hidden -ArgumentList @(
  "-m",$MemoryMB,"-smp","2","-machine","accel=tcg","-cpu","max",
  "-drive","file=$disk,if=virtio,format=qcow2","-drive","file=$seedIso,if=virtio,format=raw,readonly=on",
  "-netdev","user,id=n0,hostfwd=tcp::$SshPort-:22","-device","virtio-net-pci,netdev=n0",
  "-display","none","-vnc",":1","-monitor","none","-no-reboot","-serial","file:" + $Work + "\serial.log")
$sshBase=@("-i",$key,"-o","StrictHostKeyChecking=no","-o","UserKnownHostsFile=/dev/null","-o","BatchMode=yes","-o","ConnectTimeout=5","-p",$SshPort,"root@127.0.0.1")
Write-Host "[5] wait for SSH"; $deadline=(Get-Date).AddSeconds(300); $ready=$false
while((Get-Date)-lt $deadline -and -not $p.HasExited){ & ssh.exe @sshBase "true" 2>$null; if($LASTEXITCODE -eq 0){$ready=$true;break}; Start-Sleep -Seconds 3 }
if(-not $ready){ try{$p.Kill()}catch{}; throw "SSH not ready inside QEMU Alpine" }
Write-Host "[6] copy repo + run tests inside emulator"
tar.exe -cf $repoTar -C $Repo --exclude=.git --exclude=dist --exclude=node_modules .
& scp.exe -i $key -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -P $SshPort $repoTar "root@127.0.0.1:/tmp/repo.tar" 2>$null|Out-Null
& ssh.exe @sshBase "mkdir -p /mnt/aol && tar xf /tmp/repo.tar -C /mnt/aol && git config --global --add safe.directory /mnt/aol || true"
Write-Host "== alpine-vm-test =="; & ssh.exe @sshBase "REPO=/mnt/aol sh /mnt/aol/test/alpine-vm-test.sh"; $t1=$LASTEXITCODE
Write-Host "== alpine-poker (offline) =="; & ssh.exe @sshBase "SCRATCH=/tmp/aol-poker sh /mnt/aol/test/alpine-poker.sh"; $t2=$LASTEXITCODE
Write-Host "== qemu-poker-test (OpenCode; honest) =="; & ssh.exe @sshBase "REPO=/mnt/aol sh /mnt/aol/test/qemu-poker-test.sh"; $t3=$LASTEXITCODE
try{$p.Kill()}catch{}; Write-Host "RESULT vm=$t1 poker=$t2 opencode=$t3"
if($t1 -ne 0 -or $t2 -ne 0){ throw "test inside QEMU failed" }
