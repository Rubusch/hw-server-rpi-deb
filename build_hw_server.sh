#!/usr/bin/bash
#
# build_hw_server.sh
#
# Automates the full hw-server .deb build on a Raspberry Pi (trixie, arm64).
# Run this ON THE PI itself, as the "pi" user, in a real interactive terminal
# (it needs to prompt you for your sudo password once, near the start).
#
# Tested on a Raspberry Pi 3 B+ running the Raspberry Pi OS (trixie, arm64)
# version current as of this script's writing, with Vivado Lab Edition
# 2024.2 and 2025.2.
#
# Usage:
#   ./build_hw_server.sh [VERSION] [TARBALL]
#
#   VERSION  default: 24.2
#   TARBALL  default: Vivado_Lab_Lin_2024.2_1113_2356.tar
#
# ============================================================================
# FILES THIS SCRIPT NEEDS, AND WHERE IT WANTS THEM (READ THIS FIRST)
# ============================================================================
#
#   1) The packaging folder, already copied onto the Pi at:
#         ~/hw-server__<VERSION>/
#      containing:
#         ~/hw-server__<VERSION>/debian/            (control, changelog, postinst, postrm, rules, source/format)
#         ~/hw-server__<VERSION>/hw-server-<VERSION>/  (Makefile, hw_server.sh, hw_server.service, install_config.txt)
#
#      Get it there from your PC BEFORE running this script:
#         scp -r hw-server__<VERSION> pi@<pi-ip>:~/
#
#   2) The REAL Xilinx Vivado Lab installer tarball (proprietary — never
#      stored in this git repo, only a 0-byte "*__DUMMY" placeholder is),
#      placed at:
#         ~/hw-server__<VERSION>/hw-server-<VERSION>/<TARBALL>
#
#      Get it there from your PC BEFORE running this script:
#         scp <TARBALL> pi@<pi-ip>:~/hw-server__<VERSION>/hw-server-<VERSION>/
#
#      <TARBALL> must match exactly what hw-server-<VERSION>/Makefile expects
#      (its "install" target names the file explicitly).
#
# This script will refuse to continue (with a clear message) if either of
# these is missing — it will NOT silently skip a bad build.
# ============================================================================

set -euo pipefail

VERSION="${1:-24.2}"
TARBALL="${2:-Vivado_Lab_Lin_2024.2_1113_2356.tar}"

SRC_DIR="$HOME/hw-server__${VERSION}"
PKG_DIR="$SRC_DIR/hw-server-${VERSION}"
TMP_BUILD="$HOME/tmp_build"

log()  { echo -e "\n===> $*"; }
die()  { echo -e "\n!!! $*" >&2; exit 1; }

log "hw-server ${VERSION} automated build starting"
echo "    source folder : $SRC_DIR"
echo "    package dir   : $PKG_DIR"
echo "    tarball       : $TARBALL"

# ----------------------------------------------------------------------------
# 0. Preflight: make sure the two required inputs are actually there
# ----------------------------------------------------------------------------
log "Preflight: checking required files"

[ -d "$SRC_DIR" ] || die "Missing $SRC_DIR
  -> On your PC, run: scp -r hw-server__${VERSION} pi@<pi-ip>:~/"

[ -d "$SRC_DIR/debian" ] || die "Missing $SRC_DIR/debian
  -> The hw-server__${VERSION} folder is incomplete, re-copy it from the repo."

[ -d "$PKG_DIR" ] || die "Missing $PKG_DIR
  -> The hw-server__${VERSION} folder is incomplete, re-copy it from the repo."

[ -f "$PKG_DIR/$TARBALL" ] || die "Missing $PKG_DIR/$TARBALL
  -> This is the real proprietary Xilinx installer, never shipped in git.
  -> On your PC, run: scp $TARBALL pi@<pi-ip>:~/hw-server__${VERSION}/hw-server-${VERSION}/"

echo "OK: all required input files are present."

FREE_KB=$(df --output=avail "$HOME" | tail -1)
FREE_GB=$((FREE_KB / 1024 / 1024))
[ "$FREE_GB" -ge 15 ] || die "Only ${FREE_GB}GB free on disk, need 15+GB. Free up space and retry."
echo "OK: ${FREE_GB}GB free disk space."

# ----------------------------------------------------------------------------
# Ask for the sudo password once, then keep the credential alive in the
# background for the whole run so nothing prompts again later (the build in
# step 4 alone can take 30-60+ min, well past sudo's default ~15min cache).
# ----------------------------------------------------------------------------
log "Requesting sudo (you'll only be asked once for this whole run)"
sudo -v
( while true; do sudo -n true; sleep 60; kill -0 "$$" 2>/dev/null || exit; done ) &
SUDO_KEEPALIVE_PID=$!
trap 'kill "$SUDO_KEEPALIVE_PID" 2>/dev/null || true' EXIT

# ----------------------------------------------------------------------------
# 1. One-time host setup: build tools + x86 chroot (idempotent, skipped if present)
# ----------------------------------------------------------------------------
log "Step 1/6: host build tools"
sudo apt install -y binutils debootstrap qemu-user-static ncurses-dev \
                     devscripts debhelper build-essential dpkg-dev

if [ -x /x86/bin/bash ]; then
  echo "OK: /x86 chroot already present, skipping debootstrap."
else
  log "Step 1/6: building /x86 amd64 chroot (this takes a while)"
  sudo mkdir -p /x86
  sudo debootstrap --arch amd64 trixie /x86 http://deb.debian.org/debian
  sudo cp -arf /usr/bin/qemu-x86_64 /x86/usr/bin/qemu-x86_64-static
  sudo sed -i 's/main/main contrib non-free non-free-firmware/g' /x86/etc/apt/sources.list
fi

mountpoint -q /x86/proc     || sudo mount -t proc /proc /x86/proc
mountpoint -q /x86/sys      || sudo mount -t sysfs /sys /x86/sys
mountpoint -q /x86/dev      || sudo mount -o bind /dev /x86/dev
mountpoint -q /x86/dev/pts  || sudo mount -t devpts /dev/pts /x86/dev/pts

sudo chroot /x86 qemu-x86_64-static /usr/bin/bash -c "apt update"
sudo chroot /x86 qemu-x86_64-static /usr/bin/bash -c \
  "apt install -y ncurses-dev libncurses5-dev libncursesw5-dev libx11-6 libxext6 libxtst6 libgtk2.0-0 libglib2.0-0 libstdc++6 libusb-0.1-4 libusb-1.0-0 libftdi1"

# ----------------------------------------------------------------------------
# 2. Fix permissions lost in transit from Windows
# ----------------------------------------------------------------------------
log "Step 2/6: restoring executable bits"
chmod +x "$SRC_DIR/debian/postinst" "$SRC_DIR/debian/postrm" "$SRC_DIR/debian/rules" \
         "$PKG_DIR/hw_server.sh"

# ----------------------------------------------------------------------------
# 3. Arrange the build tree (idempotent: skip steps already done)
# ----------------------------------------------------------------------------
log "Step 3/6: arranging build tree"

rm -f "$SRC_DIR"/*__DUMMY

ORIG_TARBALL="$SRC_DIR/hw-server_${VERSION}.orig.tar.gz"
if [ -f "$ORIG_TARBALL" ]; then
  echo "OK: $ORIG_TARBALL already exists, skipping."
else
  ( cd "$SRC_DIR" && tar -cf - "hw-server-${VERSION}/" | gzip -1 > "hw-server_${VERSION}.orig.tar.gz" )
fi

if [ -d "$PKG_DIR/debian" ]; then
  echo "OK: debian/ already inside $PKG_DIR, skipping move."
else
  mv "$SRC_DIR/debian" "$PKG_DIR/"
fi

# ----------------------------------------------------------------------------
# 4. Build (real-disk TMPDIR + dpkg-buildpackage directly, NOT debuild)
# ----------------------------------------------------------------------------
log "Step 4/6: building the .deb (30-60+ min on a Pi 3B+, be patient)"
mkdir -p "$TMP_BUILD"

( cd "$PKG_DIR" && TMPDIR="$TMP_BUILD" dpkg-buildpackage -us -uc -ui )

DEB_FILE="$SRC_DIR/hw-server_${VERSION}-1_arm64.deb"
[ -f "$DEB_FILE" ] || die "Build finished but $DEB_FILE was not produced — check the log above."
echo "OK: built $DEB_FILE ($(du -h "$DEB_FILE" | cut -f1))"

# ----------------------------------------------------------------------------
# 5. Install
# ----------------------------------------------------------------------------
log "Step 5/6: installing the package"
sudo dpkg -i "$DEB_FILE"

# ----------------------------------------------------------------------------
# 6. Start the service and verify
# ----------------------------------------------------------------------------
log "Step 6/6: starting hw_server service"
sudo systemctl enable hw_server
sudo systemctl start hw_server
sleep 2
sudo systemctl status hw_server --no-pager || true

echo
echo "Listening check (expect hw_server on port 3121):"
ss -tlnp | grep 3121 || echo "  (not listening yet — check: journalctl -u hw_server -e)"

log "Done."
