# Xilinx hw-server (x86) wrapped into .deb for RPi 3b/4/5 (arm64)

## Preparation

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

## Build .deb package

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
