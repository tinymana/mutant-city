#!/bin/sh
# Runs a host and a friend side by side on this computer. Usage: tests/net_test.sh [godot]
G=${1:-godot}
cd "$(dirname "$0")/.."
"$G" --headless --path . res://tests/net_test.tscn -- host > /tmp/net_host.log 2>&1 &
H=$!
"$G" --headless --path . res://tests/net_test.tscn -- join > /tmp/net_join.log 2>&1
A=$?
wait $H
B=$?
grep -hE "^\[(host|join)\]|SCRIPT ERROR|Parse Error" -A3 /tmp/net_host.log /tmp/net_join.log | grep -vE "^--|GDScript" | uniq | head -90
exit $((A + B))
