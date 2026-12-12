#!/bin/sh
# Before a reload: the panel's script parses, and every request it sends has a handler in the worker.
set -e
cd "$(dirname "$0")"
python3 -c "import re;print(re.findall(r'<script[^>]*>([\s\S]*?)</script>',open('src/sessions.html').read())[-1])" > _work_check.mjs
node --check _work_check.mjs; rm -f _work_check.mjs
missing=$(grep -o "request('[a-z.]*'" src/sessions.html src/*.tsx editor/*.ts 2>/dev/null | sed "s/.*request('//;s/'//" | sort -u | while read -r r; do grep -q "handle('$r'" src/worker.ts || echo "$r"; done)
[ -z "$missing" ] || { echo "no handler in worker.ts for: $missing"; exit 1; }
echo ok
