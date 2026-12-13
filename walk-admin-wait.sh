#!/usr/bin/env bash
# A plain decision from the app, with nothing decided behind it: the four second wait sentence
# should be on screen at six seconds while the request is still in flight.
export TARGET_ID="${TARGET_ID:-PAY_IBIEBBVJNG}"
exec bash ./walk-admin-reject4.sh
