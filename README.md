# Xilinx hw-server (x86) wrapped into .deb for RPi 3b/4/5 (arm64)

Create a .deb to install on Raspberry Pi with Vivado hw_server.

## Quick start (automated, via `build_hw_server.sh`)

**Required files, and where they must go on the Pi** (the script checks and aborts if any are missing):

| File | Path on the Pi | How it gets there |
|---|---|---|
| Packaging folder `hw-server__<VERSION>/` | `~/hw-server__<VERSION>/` | `scp -r hw-server__<VERSION> pi@<ip>:~/` |
| Real Xilinx tarball (proprietary, never in git) | `~/hw-server__<VERSION>/hw-server-<VERSION>/<TARBALL>` | `scp <TARBALL> pi@<ip>:~/hw-server__<VERSION>/hw-server-<VERSION>/` |

**Commands:**

```
# 1. from your PC: copy the folder, tarball, and script to the Pi
scp -r hw-server__<VERSION> pi@<pi-ip>:~/
scp <TARBALL> pi@<pi-ip>:~/hw-server__<VERSION>/hw-server-<VERSION>/
scp build_hw_server.sh pi@<pi-ip>:~/

# 2. on the Pi (interactive terminal — it will ask for your sudo password once,
#    then keeps it alive in the background for the whole run)
chmod +x build_hw_server.sh
./build_hw_server.sh <VERSION> <TARBALL>
```

The script (`build_hw_server.sh`) does everything on its own: sets up the x86 chroot, fixes permissions, builds the `.deb`, installs it, starts the service, and verifies port 3121. It's idempotent — safe to re-run if it gets interrupted, and reuses the existing chroot if you install a second Vivado version alongside an already-installed one (same package name, so it upgrades in place).

### Example: Vivado Lab 2024.2

```
scp -r hw-server__24.2 pi@192.168.0.108:~/
scp Vivado_Lab_Lin_2024.2_1113_2356.tar pi@192.168.0.108:~/hw-server__24.2/hw-server-24.2/
scp build_hw_server.sh pi@192.168.0.108:~/

ssh pi@192.168.0.108
chmod +x build_hw_server.sh
./build_hw_server.sh 24.2 Vivado_Lab_Lin_2024.2_1113_2356.tar
```

### Example: Vivado Lab 2025.2

```
scp -r hw-server__25.2 pi@192.168.0.108:~/
scp Vivado_Lab_Lin_2025.2_1114_2157_1.tar pi@192.168.0.108:~/hw-server__25.2/hw-server-25.2/
scp build_hw_server.sh pi@192.168.0.108:~/

ssh pi@192.168.0.108
chmod +x build_hw_server.sh
./build_hw_server.sh 25.2 Vivado_Lab_Lin_2025.2_1114_2157_1.tar
```

## Manual build (without the script)

If you'd rather not use `build_hw_server.sh`, or need to understand/reproduce what it does step by step:

### Preparation

on the RPi prepare
```
# sudo apt install -y binutils debootstrap qemu-user-static ncurses-dev libncurses5
# mkdir -p /x86
# debootstrap --arch amd64 trixie /x86 http://deb.debian.org/debian
# cp -arf /usr/bin/qemu-x86_64 /x86/usr/bin/qemu-x86_64-static
# sed -i 's/main/main contrib non-free non-free-firmware/g' /x86/etc/apt/sources.list
```
make sure to mount the functional libraries as below for start/stop
```
# test -z $( mount | grep "/x86/proc" ) && mount -t proc /proc /x86/proc || true
# test -z $( mount | grep "/x86/sys" ) && mount -t sysfs /sys /x86/sys || true
# test -z $( mount | grep "/x86/dev" ) && mount -o bind /dev /x86/dev || true
# test -z $( mount | grep "/x86/dev/pts" ) && mount -t devpts /dev/pts /x86/dev/pts || true
```

```
# chroot /x86 qemu-x86_64-static /usr/bin/bash -c "apt update"
# chroot /x86 qemu-x86_64-static /usr/bin/bash -c "apt install -y ncurses-dev libncurses5-dev libncursesw5-dev libx11-6 libxext6 libxtst6 libgtk2.0-0 libglib2.0-0 libstdc++6 libusb-0.1-4 libusb-1.0-0 libftdi1"
```

### Build .deb package

we need to have arm64 .deb packages: on the RPi either mount this folder into e.g. using sshfs, or execute the following steps on the RPi. Note, it will take some space because of the Xilinx Lab edition package, lintian,
etc.  

as an example the 22.1
- first download Xilinx Lab Edition, find the name of the particular packages that where used (in case of name differs, easiest is to rename to this name)

```
$ cd ./hw-server__22.1

$ mv Xilinx_Vivado_Lab_Lin_2022.1_0420_0327.tar.gz ./hw-server-22.1/
$ tar czvf hw-server_22.1.orig.tar.gz hw-server-22.1/

$ mv ./debian ./hw-server-22.1/
```

the following steps need to be done on the RPi
```
$ cd ./hw-server__22.1/hw-server-22.1/
$ debuild -us -uc
``` 
takes around 40min, then find the .deb package one level up [actually can be stopped at lintian, the packages then is already created]


## Usage

install the hw-server .deb package
```
$ sudo dpkg -i ./hw-server*.deb
```

start/stop/enable/disable the hw-server
```
$ sudo systemctl start hw_server
...
$ sudo systemctl stop hw_server
...
$ sudo systemctl enable hw_server
...
$ sudo systemctl disable hw_server
```

uninstall the hw-server .deb package
```
$ sudo dpkg --purge hw-server
```
