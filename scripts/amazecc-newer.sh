#!/bin/sh
# A second, newer AmazeCC API next to your own (127.0.0.1:3001): only while Lumen
# uses it. amazecc.py starts it and touches the stamp file with every request;
# after 10 quiet minutes it stops, so nothing stays in memory.
#   amazecc-newer.sh <checkout> <port> <stamp file>
cd "$1" || exit 1
NODE_ENV=production HOST=127.0.0.1 PORT="$2" node node_modules/tsx/dist/cli.mjs src/server.ts &
server=$!
trap 'kill $server 2>/dev/null' EXIT INT TERM
while sleep 30 && kill -0 $server 2>/dev/null; do
    [ -n "$(find "$3" -mmin -10 2>/dev/null)" ] || exit 0
done
