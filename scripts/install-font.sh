#!/bin/sh
set -eu

root_dir=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
font_file="$root_dir/Sources/Kote/Resources/Fonts/HanyiSentyFlorCalligraphy.ttf"
font_url='https://www.sentyfont.com/index_htm_files/HanyiSentyFlorCalligraphy.ttf'

mkdir -p "$(dirname "$font_file")"
curl --fail --location --silent --show-error "$font_url" -o "$font_file"
echo "字体已保存到 $font_file"
