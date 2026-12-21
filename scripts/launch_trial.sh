#!/bin/bash
# P10: opens build/Penumbra.app N times through LaunchServices (1 s gap), shade held off through the argument domain.
# Per launch, 3 s in: activation policy (0 = regular, Dock app), the panel window (layer 1001) and the overlays (layer 1000).
set -uo pipefail
cd "$(dirname "$0")/.."
swiftc -O scripts/allwin.swift -o build/tools/allwin
printf 'import AppKit\nfor a in NSWorkspace.shared.runningApplications where a.processIdentifier == pid_t(CommandLine.arguments[1])! { print(a.activationPolicy.rawValue) }\n' > build/tools/policy.swift
swiftc -O build/tools/policy.swift -o build/tools/policy
for i in $(seq 1 "${N:-10}"); do
    open -n build/Penumbra.app --args -isOn '<false/>'
    sleep 3
    p=$(pgrep -f "build/Penumbra.app/Contents/MacOS/Penumbra" | head -1)
    if [ -z "$p" ]; then echo "launch $i: NOT RUNNING"; continue; fi
    w=$(build/tools/allwin "$p")
    panel=$(echo "$w" | grep 'layer=1001' | grep -o 'onscreen=[01]')
    over=$(echo "$w" | grep 'layer=1000' | grep -o 'alpha=[0-9.]*' | tr '\n' ' ')
    echo "launch $i: pid $p policy $(build/tools/policy "$p") panel ${panel:-none} overlays ${over}"
    kill "$p"; sleep 1
    kill -0 "$p" 2>/dev/null && echo "  pid $p still running after kill"
done
