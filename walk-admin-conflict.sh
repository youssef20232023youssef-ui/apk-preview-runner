#!/usr/bin/env bash
# The failure a real admin hits: the row is decided by someone else while this screen is open,
# and the confirm comes back refused while the network is perfectly fine. The driver holds the
# reject screen open for 150 seconds; a second admin decides the same row inside that window.
# The row is a staging row this harness made, never the parent's claim.
export TARGET_ID="${TARGET_ID:-PAY_TRJC2EG2MJ}"
exec bash ./walk-admin-reject4.sh
