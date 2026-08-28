#!/bin/sh
# System-sleep hook to restart asusd upon resume from sleep/suspend.
# Place in /usr/lib/systemd/system-sleep/asusd-resume.sh or /etc/systemd/system-sleep/

case "$1" in
  post)
    # Give the USB bus 500ms to re-enumerate after hardware resume
    sleep 0.5
    if systemctl is-active --quiet asusd.service 2>/dev/null; then
      # If asusd is unresponsive/stuck on old handle, force-kill before restart
      pkill -9 -x asusd 2>/dev/null || true
      systemctl restart asusd.service 2>/dev/null || true
    fi
    ;;
esac
