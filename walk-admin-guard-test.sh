#!/usr/bin/env bash
# Proves the identity guard fires: the same reject driver, told to expect a different payment id,
# must stop before it chooses a reason or taps anything.
export MISMATCH_TEST=1
exec bash ./walk-admin-reject3.sh
