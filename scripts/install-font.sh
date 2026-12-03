#!/bin/sh
set -eu

root_dir=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
font_file="$root_dir/Sources/Kote/Resources/Fonts/HanyiSentyFlorCalligraphy.ttf"
font_url='https://www.sentyfont.com/index_htm_files/HanyiSentyFlorCalligraphy.ttf'
font_sha256='54b11e8f91184994d44fc8426791acd10eb0e2e572d1f16631378f9d4b237e3d'

mkdir -p "$(dirname "$font_file")" "$root_dir/.build"
if [ -f "$font_file" ] && printf '%s  %s\n' "$font_sha256" "$font_file" | shasum -a 256 -c --status; then
    echo "字体已就绪：$font_file"
    exit 0
fi

download=$(mktemp "$root_dir/.build/KoteFont.XXXXXXXX")
trap 'rm -f "$download"' EXIT
curl --fail --location --silent --show-error "$font_url" -o "$download"
printf '%s  %s\n' "$font_sha256" "$download" | shasum -a 256 -c --status
mv "$download" "$font_file"
echo "字体已保存到 $font_file"
