#!/usr/bin/env bash
# tools/release.sh <tag> <name> <body-file> <apk>: creates a GitHub prerelease and uploads the APK.
set -euo pipefail
TOK=$(grep -o 'https://[^:]*:[^@]*@github.com' ~/.git-credentials | head -1 | sed -E 's#https://[^:]*:([^@]*)@github.com#\1#')
BODY=$(python3 -c "import json,sys;print(json.dumps({'tag_name':sys.argv[1],'target_commitish':'main','name':sys.argv[2],'prerelease':True,'body':open(sys.argv[3]).read()}))" "$1" "$2" "$3")
ID=$(curl -s -H "Authorization: Bearer $TOK" -X POST https://api.github.com/repos/AtmanKikani/pakshi-orchestra/releases -d "$BODY" | python3 -c "import json,sys;print(json.load(sys.stdin)['id'])")
for i in 1 2 3 4 5; do
  curl -s --max-time 3600 -H "Authorization: Bearer $TOK" -H "Content-Type: application/vnd.android.package-archive" --data-binary @"$4" "https://uploads.github.com/repos/AtmanKikani/pakshi-orchestra/releases/$ID/assets?name=$(basename "$4")" | python3 -c "import json,sys;d=json.load(sys.stdin);print(d.get('browser_download_url'),d.get('size'))" && break
  sleep 20
done
