#!/usr/bin/env bash
# The conflict proof on one named row, so a report can say which row was spent.
export TARGET_ID="${TARGET_ID:-PAY_BRBFHVMQXS}"
exec bash ./walk-admin-conflict2.sh
