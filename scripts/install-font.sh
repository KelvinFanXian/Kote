#!/bin/sh
set -eu

root_dir=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
font_file="$root_dir/Sources/Kote/Resources/Fonts/Slideyouran-Regular.ttf"
font_url='https://raw.githubusercontent.com/maoken-fonts/slidefont/e6a0d2bcef0501849178b8c55047d80e26c6fedb/fonts/Slideyouran-Regular.ttf'
font_sha256='10a92c32d388f119db8a975fe6f0507ec48d15e3050e7ff2971c3784ad878580'

mkdir -p "$(dirname "$font_file")" "$root_dir/.build"
if [ -f "$font_file" ] && printf '%s  %s\n' "$font_sha256" "$font_file" | shasum -a 256 -c --status; then
    echo "字体已就绪：$font_file"
    exit 0
fi

download=$(mktemp "$root_dir/.build/Slideyouran.XXXXXXXX")
trap 'rm -f "$download"' EXIT
curl --fail --location --silent --show-error "$font_url" -o "$download"
printf '%s  %s\n' "$font_sha256" "$download" | shasum -a 256 -c --status
mv "$download" "$font_file"
echo "字体已保存到 $font_file"
