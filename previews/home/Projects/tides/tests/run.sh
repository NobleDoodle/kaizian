#!/bin/bash
# Two high waters a day, whatever the harbor.
test "$(./tides.sh | grep -c high)" -eq 4
