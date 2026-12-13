#!/usr/bin/env bash
# Proves the failure surface: a confirm that cannot reach the server must stay on the screen and
# say why. Nothing is decided because nothing reaches the server.
export FAIL_PROOF=1
exec bash ./walk-admin-reject4.sh
