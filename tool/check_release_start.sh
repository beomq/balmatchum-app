#!/usr/bin/env bash
# Run on a disposable AVD. Retry only a lost emulator, not an app failure.
set -euo pipefail
apk=build/app/outputs/flutter-apk/app-dev-release.apk
app=com.beomq.balmatchum.dev
port=${STARTUP_PORT:-5554}
avd=${STARTUP_AVD:-startup}
serial=emulator-$port
emulator_pid=
logs_pid=

adb_cmd() { timeout 25 adb -s "$serial" "$@"; }
stop() {
  if [[ -n $logs_pid ]]; then
    kill "$logs_pid" 2>/dev/null || :
    wait "$logs_pid" || :
    logs_pid=
  fi
  if [[ -n $emulator_pid ]]; then
    kill "$emulator_pid" 2>/dev/null || :
    wait "$emulator_pid" || :
    emulator_pid=
  fi
}
trap stop EXIT
trap 'exit 1' INT TERM

# A live process or Android splash alone is not a Flutter frame.
screen() {
  local deadline=$((SECONDS + 45))
  while (( SECONDS < deadline )); do
    [[ $(adb_cmd shell pidof "$app") == "$pid" ]] || return 1
    adb_cmd shell rm -f /sdcard/startup.xml || return 1
    if adb_cmd shell uiautomator dump /sdcard/startup.xml &&
       adb_cmd exec-out cat /sdcard/startup.xml > "$dir/ui.xml" &&
       grep -Fq "package=\"$app\"" "$dir/ui.xml" &&
       grep -Fq 'content-desc="발맞춤에 로그인"' "$dir/ui.xml"; then
      [[ $(adb_cmd shell pidof "$app") == "$pid" ]] || return 1
      return 0
    fi
  done
  return 1
}

check() {
  adb_cmd shell cmd connectivity airplane-mode enable || return 1
  adb_cmd shell svc wifi disable || return 1
  adb_cmd shell svc data disable || return 1
  adb_cmd shell wm dismiss-keyguard || return 1
  [[ $(adb_cmd shell cmd connectivity airplane-mode) == enabled ]] || return 1
  timeout 120 adb -s "$serial" install "$apk" || return 1
  adb_cmd logcat -c || return 1
  adb -s "$serial" logcat -v brief > "$dir/logcat.txt" &
  logs_pid=$!
  adb_cmd shell am start -W -n "$app/com.beomq.balmatchum.MainActivity" || return 1
  pid=$(adb_cmd shell pidof "$app") || return 1
  [[ -n $pid ]] && screen || return 1
  echo "Flutter login visible ($pid)"
  adb_cmd exec-out screencap -p > "$dir/login.png" || return 1
  adb_cmd shell input keyevent HOME || return 1
  adb_cmd shell am start -W -n "$app/com.beomq.balmatchum.MainActivity" || return 1
  screen
}

[[ -s $apk ]]
adb start-server
for attempt in 1 2; do
  dir=build/startup/$attempt
  mkdir -p "$dir"
  : > "$dir/logcat.txt"
  if [[ -n $(adb_cmd get-state 2>/dev/null) ]]; then
    echo "Refusing to use an existing device on $serial" >&2
    exit 1
  fi
  "$ANDROID_HOME/emulator/emulator" -avd "$avd" -port "$port" -no-window -no-snapshot \
    -no-audio -no-boot-anim -no-metrics -gpu "${STARTUP_GPU:-swiftshader_indirect}" -wipe-data > "$dir/emulator.log" 2>&1 &
  emulator_pid=$!
  deadline=$((SECONDS + 240))
  while [[ $(adb_cmd shell getprop sys.boot_completed 2>/dev/null) != 1 ]]; do
    kill -0 "$emulator_pid" 2>/dev/null || break
    (( SECONDS < deadline )) || { echo 'Boot timed out'; exit 1; }
    sleep 2
  done
  if ! kill -0 "$emulator_pid" 2>/dev/null; then
    echo 'Emulator failed to boot' >&2
    tail -30 "$dir/emulator.log" >&2
    exit 1
  fi
  if check; then
    echo 'PASS: first frame and return to foreground'
    exit 0
  fi
  adb_cmd logcat -d -v brief > "$dir/failure.log" 2>/dev/null || :
  if kill -0 "$emulator_pid" 2>/dev/null ||
     grep -Eh 'Process: com\.beomq\.balmatchum\.dev|>>> com\.beomq\.balmatchum\.dev <<<|ANR in com\.beomq\.balmatchum\.dev|Process com\.beomq\.balmatchum\.dev .* has died' "$dir"/logcat.txt "$dir"/failure.log 2>/dev/null; then
    echo 'FAIL: app or startup check failed; not retrying' >&2
    exit 1
  fi
  stop
  (( attempt == 1 )) || { echo 'FAIL: emulator lost twice'; exit 1; }
  echo '::warning::Emulator exited; retrying once'
done
