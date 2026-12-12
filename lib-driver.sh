#!/usr/bin/env bash
# Shared driver helpers. Source this; do not copy it.

# Fail loudly when the screen is not about the thing the driver meant to change.
# Usage: assert_identity "PAY_ABC123" "$(current_screen_id)"
assert_identity() {
  local expected="$1"
  local seen="$2"
  if [ "$expected" != "$seen" ]; then
    echo "IDENTITY_MISMATCH expected=$expected seen=$seen ABORTING"
    return 1
  fi
  echo "IDENTITY_OK $expected"
  return 0
}
