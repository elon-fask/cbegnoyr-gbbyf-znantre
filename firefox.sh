#!/bin/bash

DURATION=100
LOCK_CMD="ft_lock"

export DISPLAY="${DISPLAY:-:0}"

echo "Using DISPLAY=$DISPLAY"

# Sanity check
if ! command -v xinput >/dev/null; then
  echo "xinput not found. Install it."
  exit 1
fi
if ! xinput list >/dev/null 2>&1; then
  echo "xinput cannot talk to $DISPLAY. Wrong DISPLAY or Wayland session?"
  exit 1
fi

# --- Collect ENABLED devices by ID. Parse 'Device Enabled' robustly. ---
ENABLED_IDS=()
while read -r id; do
  [ -z "$id" ] && continue
  # Grab the line containing "Device Enabled" and take the last field (0/1)
  state=$(xinput list-props "$id" 2>/dev/null |
    grep -i "Device Enabled" | awk '{print $NF}' | head -n1)
  name=$(xinput list --name-only "$id" 2>/dev/null)
  echo "  id=$id  state=$state  name=$name"
  if [ "$state" = "1" ]; then
    ENABLED_IDS+=("$id")
  fi
done < <(xinput list --id-only)

echo "Devices to disable: ${ENABLED_IDS[*]}"
if [ "${#ENABLED_IDS[@]}" -eq 0 ]; then
  echo "ERROR: No enabled input devices found. Aborting (nothing would be disabled)."
  exit 1
fi

restore_input() {
  for id in "${ENABLED_IDS[@]}"; do
    xinput enable "$id" 2>/dev/null
  done
}

# Watchdog so input always comes back, even if this script is killed
(
  sleep "$DURATION"
  for id in "${ENABLED_IDS[@]}"; do
    xinput enable "$id" 2>/dev/null
  done
) &
disown

trap 'restore_input' EXIT INT TERM

# --- Disable and VERIFY ---
for id in "${ENABLED_IDS[@]}"; do
  xinput disable "$id" 2>&1
  newstate=$(xinput list-props "$id" 2>/dev/null |
    grep -i "Device Enabled" | awk '{print $NF}' | head -n1)
  if [ "$newstate" != "0" ]; then
    echo "WARNING: device $id did not disable (state=$newstate)"
  fi
done

echo "Input disabled. Sleeping $DURATION s..."
sleep "$DURATION"

restore_input
trap - EXIT INT TERM
echo "Input restored. Running: $LOCK_CMD"
exec "$LOCK_CMD"
