#!/usr/bin/env bash
# Proves the failure surface: a confirm that cannot reach the server must stay on the screen and
# say why. The network is cut before the confirm, so nothing reaches the server and no row is
# decided; the target is a disposable staging row, never the parent's claim.
export FAIL_PROOF=1
export TARGET_ID="${TARGET_ID:-PAY_A4BUMN7E2Z}"
exec bash ./walk-admin-reject4.sh
