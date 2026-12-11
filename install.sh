#!/bin/sh
# Install or remove fw-fan-smooth. Run as root:
#   sudo ./install.sh            install and start
#   sudo ./install.sh uninstall  stop, remove, hand the fan back to the EC
set -eu
cd "$(dirname "$0")"

if [ "$(id -u)" != 0 ]; then
  echo "run as root: sudo $0 $*" >&2
  exit 1
fi

if [ "${1:-}" = uninstall ]; then
  systemctl disable --now fw-fan-smooth.service 2>/dev/null || true
  rm -f /usr/local/bin/fw-fan-smooth /etc/systemd/system/fw-fan-smooth.service
  systemctl daemon-reload
  echo "removed (kept /etc/fw-fan-smooth.conf if you had one)"
  exit 0
fi

found=
for d in /sys/class/hwmon/hwmon*; do
  [ "$(cat "$d/name")" = cros_ec ] && [ -e "$d/pwm1_enable" ] && found=1
done
if [ -z "$found" ]; then
  echo "no cros_ec fan control in /sys/class/hwmon; needs a kernel whose" >&2
  echo "cros_ec_hwmon driver exposes pwm1_enable" >&2
  exit 1
fi
command -v python3 >/dev/null || { echo "python3 is required" >&2; exit 1; }
if ! command -v framework_tool >/dev/null; then
  echo "warning: framework_tool not found; set BASELINE in /etc/fw-fan-smooth.conf" >&2
fi

install -m755 fw-fan-smooth /usr/local/bin/fw-fan-smooth
install -m644 fw-fan-smooth.service /etc/systemd/system/fw-fan-smooth.service
[ -e /etc/fw-fan-smooth.conf ] || install -m644 fw-fan-smooth.conf /etc/fw-fan-smooth.conf
systemctl daemon-reload
systemctl enable fw-fan-smooth.service
systemctl restart fw-fan-smooth.service
sleep 2
systemctl --no-pager --lines=5 status fw-fan-smooth.service
