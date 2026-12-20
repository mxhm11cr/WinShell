#!/bin/bash
# WinShell emergency restore — STANDALONE.
# Depends on nothing but /bin/bash, defaults, killall, launchctl. Does not need the
# WinShell app, the winshell CLI, or the source tree. Safe to run any number of times.
#
#   bash "~/Library/Application Support/WinShell/emergency-restore.sh"
#
# Works from Terminal, over SSH (if Remote Login was already enabled), or from a
# recovery user session for the same account.

trap '' TERM HUP INT   # survive launchctl bootout of the WinShell job (we run inside it)

STATE="${WINSHELL_STATE:-$HOME/Library/Application Support/WinShell}"
BACKUP="$STATE/backups"
LOG="$STATE/transactions.log"
LABEL="com.winshell.session"
AGENT="$HOME/Library/LaunchAgents/$LABEL.plist"
UIDN="$(id -u)"

mkdir -p "$STATE" 2>/dev/null
log() { printf '%s\temergency\t%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$*" >> "$LOG" 2>/dev/null; echo "[restore] $*"; }

# Keys WinShell may change. If a backup is missing, fall back to the Apple default (delete key).
MANAGED=(
  "com.apple.dock|autohide"
  "com.apple.dock|autohide-delay"
  "com.apple.finder|CreateDesktop"
  "NSGlobalDomain|_HIHideMenuBar"
)

log "begin (reason: ${1:-manual})"

# 1. Stop the watchdog from relaunching anything.
rm -f "$STATE/enabled"

# 2. Kill the shell UI (by name; the watchdog sees 'enabled' gone and exits).
pkill -x WinShell 2>/dev/null && log "killed WinShell"

# 3. Restore every managed preference.
for entry in "${MANAGED[@]}"; do
  domain="${entry%%|*}"; key="${entry##*|}"
  f="$BACKUP/$domain.$key"
  if [ -f "$f" ]; then
    kind="$(sed -n 1p "$f")"
    if [ "$kind" = "absent" ]; then
      defaults delete "$domain" "$key" 2>/dev/null
      log "restored $domain $key -> (absent)"
    else
      type="$(sed -n 2p "$f")"; val="$(sed -n 3p "$f")"
      case "$type" in
        boolean) [ "$val" = "1" ] && val=true || val=false; defaults write "$domain" "$key" -bool "$val" ;;
        float)   defaults write "$domain" "$key" -float "$val" ;;
        integer) defaults write "$domain" "$key" -int "$val" ;;
        string)  defaults write "$domain" "$key" -string "$val" ;;
        *) log "WARNING unknown type '$type' for $domain $key; left as is"; continue ;;
      esac
      log "restored $domain $key -> $type $val"
    fi
    rm -f "$f"
  else
    if [ -f "$STATE/modified.$domain.$key" ]; then
      defaults delete "$domain" "$key" 2>/dev/null
      log "no backup for $domain $key; reset to Apple default"
    fi
  fi
  rm -f "$STATE/modified.$domain.$key"
done

# 3b. Restore the macOS wallpaper store if WinShell matched it.
WALL="$HOME/Library/Application Support/com.apple.wallpaper/Store/Index.plist"
if [ -f "$BACKUP/wallpaper-Index.plist" ]; then
  cp "$BACKUP/wallpaper-Index.plist" "$WALL" && rm -f "$BACKUP/wallpaper-Index.plist" && log "restored wallpaper store"
  killall WallpaperAgent 2>/dev/null
fi

# 4. Restart the native desktop components so the restored settings apply.
killall Dock 2>/dev/null
killall Finder 2>/dev/null
killall SystemUIServer 2>/dev/null
osascript -l JavaScript -e 'ObjC.import("Foundation"); $.NSDistributedNotificationCenter.defaultCenter.postNotificationNameObjectUserInfoDeliverImmediately("AppleInterfaceMenuBarHidingChangedNotification", $(), $(), true)' >/dev/null 2>&1   # menu bar re-reads _HIHideMenuBar
log "restarted Dock, Finder, SystemUIServer"

# 5. Remove the session agent last (this may terminate our own process group).
rm -f "$AGENT"
log "done; removing launch agent"
launchctl bootout "gui/$UIDN/$LABEL" 2>/dev/null
exit 0
