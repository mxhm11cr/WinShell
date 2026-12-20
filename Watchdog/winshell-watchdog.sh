#!/bin/bash
# WinShell crash watchdog. Run by the com.winshell.session LaunchAgent.
# Launches the shell, checks its heartbeat, relaunches after a crash, and restores the
# standard macOS desktop if the shell crashes repeatedly or fails its health check.

STATE="${WINSHELL_STATE:-$HOME/Library/Application Support/WinShell}"
APP_BIN="${WINSHELL_APP_BIN:-$HOME/Applications/WinShell.app/Contents/MacOS/WinShell}"
HB="$STATE/heartbeat"
WLOG="$STATE/watchdog.log"
MAX_FAILS=3          # consecutive fast failures before auto-restore
FAST_WINDOW=60       # a run shorter than this counts as a failure
STARTUP_GRACE=20     # seconds to produce a first heartbeat
HB_TIMEOUT=30        # heartbeat older than this = hung

log() { printf '%s\t%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$*" >> "$WLOG"; }
restore() { log "AUTO-RESTORE: $1"; /bin/bash "$STATE/emergency-restore.sh" "watchdog: $1"; exit 0; }

fails=0
log "watchdog start (pid $$)"
while :; do
  [ -f "$STATE/enabled" ] || { log "not enabled; watchdog exits"; exit 0; }
  [ -x "$APP_BIN" ] || restore "shell binary missing at $APP_BIN"

  rm -f "$HB"
  started=$(date +%s)
  launches=$(( ${launches:-0} + 1 ))
  # WINSHELL_LAUNCH=1 marks the first start after login/enable (logon sound, Welcome).
  WINSHELL_ROLE=shell WINSHELL_LAUNCH=$launches "$APP_BIN" >> "$STATE/shell.stdout.log" 2>&1 &
  pid=$!
  log "launched shell pid $pid"

  hung=0
  while kill -0 "$pid" 2>/dev/null; do
    sleep 3
    now=$(date +%s)
    if [ -f "$HB" ]; then
      age=$(( now - $(stat -f %m "$HB") ))
      if [ "$age" -gt "$HB_TIMEOUT" ]; then hung=1; log "heartbeat stale (${age}s); killing $pid"; kill -9 "$pid"; fi
    elif [ $(( now - started )) -gt "$STARTUP_GRACE" ]; then
      hung=1; log "no heartbeat within ${STARTUP_GRACE}s (failed health check); killing $pid"; kill -9 "$pid"
    fi
  done
  wait "$pid"; code=$?
  ran=$(( $(date +%s) - started ))
  [ -f "$STATE/enabled" ] || { log "shell exited ($code) after disable; watchdog exits"; exit 0; }

  if [ "$hung" = 1 ] || [ "$ran" -lt "$FAST_WINDOW" ]; then fails=$((fails + 1)); else fails=1; fi
  log "shell exited code=$code after ${ran}s (failure $fails/$MAX_FAILS)"
  [ "$fails" -ge "$MAX_FAILS" ] && restore "shell failed $fails times in a row"
  sleep 2
done
