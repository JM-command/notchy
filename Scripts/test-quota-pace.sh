#!/bin/bash
# Compile et lance les tests unitaires du calcul de rythme et de projection des quotas.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp="$(mktemp -d)"
cp boringNotch/Usage/QuotaPace.swift boringNotch/Usage/QuotaForecast.swift boringNotch/Usage/QuotaChartData.swift "$tmp/"
cp Scripts/quota-pace-tests.swift "$tmp/main.swift"
swiftc -o "$tmp/tests" "$tmp/QuotaPace.swift" "$tmp/QuotaForecast.swift" "$tmp/QuotaChartData.swift" "$tmp/main.swift"
"$tmp/tests"
