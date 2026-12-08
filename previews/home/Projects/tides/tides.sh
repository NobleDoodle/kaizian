#!/bin/bash
# High and low water for a harbor, from its harmonic constituents.

set -euo pipefail

hours=24
step=6          # minutes between two levels
harbors=${1:-data/harbors.conf}

# The speed of each constituent, in degrees an hour.
declare -A speed=(
  [M2]=28.984   # the moon, twice a day
  [S2]=30.000   # the sun, twice a day
  [K1]=15.041   # both, once a day
)

turns() {
  local mean=$1 parts=$2

  awk -v mean="$mean" -v parts="$parts" -v hours="$hours" -v step="$step" '
    function level(t,  i, p, sum) {
      for (i = 1; i <= n; i++) {
        split(part[i], p, ":")
        sum += p[2] * cos((p[1] * t - p[3]) * 0.0174533)
      }
      return mean + sum
    }
    BEGIN {
      n = split(parts, part, " ")
      for (m = step; m < hours * 60; m += step) {
        a = level((m - step) / 60); b = level(m / 60); c = level((m + step) / 60)
        if (b > a && b >= c) kind = "high"; else if (b < a && b <= c) kind = "low"; else continue
        printf "  %-5s %02d:%02d %5.1f m\n", kind, m / 60, m % 60, b
      }
    }'
}

while read -r name mean m2 s2 k1; do
  [[ -z $name || $name == \#* ]] && continue
  echo "$name"
  turns "$mean" "${speed[M2]}:$m2 ${speed[S2]}:$s2 ${speed[K1]}:$k1"
done <"$harbors"
