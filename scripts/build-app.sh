#!/bin/sh
set -eu

root_dir=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
font_file="$root_dir/Sources/Kote/Resources/Fonts/HanyiSentyFlorCalligraphy.ttf"

if [ ! -s "$font_file" ]; then
    echo '缺少汉仪新蒂簪花小楷字体。请先运行 sh scripts/install-font.sh' >&2
    exit 1
fi

mkdir -p "$root_dir/.build/cache" "$root_dir/.build/swift/module-cache"
export XDG_CACHE_HOME="$root_dir/.build/cache"
export CLANG_MODULE_CACHE_PATH="$root_dir/.build/swift/module-cache"

cd "$root_dir"
swift build -c release --scratch-path "$root_dir/.build/swift" --disable-sandbox
bin_dir=$(swift build -c release --scratch-path "$root_dir/.build/swift" --disable-sandbox --show-bin-path)

app_dir="$root_dir/.build/Kote.app"
mkdir -p "$app_dir/Contents/MacOS" "$app_dir/Contents/Resources"
cp "$bin_dir/Kote" "$app_dir/Contents/MacOS/Kote"
rm -rf "$app_dir/Contents/Resources/Kote_Kote.bundle"
cp -R "$bin_dir/Kote_Kote.bundle" "$app_dir/Contents/Resources/"

cat > "$app_dir/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key><string>zh_CN</string>
    <key>CFBundleExecutable</key><string>Kote</string>
    <key>CFBundleIdentifier</key><string>com.fanxian.huajian</string>
    <key>CFBundleName</key><string>Kote</string>
    <key>CFBundleDisplayName</key><string>Kote</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>0.1.0</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>LSMinimumSystemVersion</key><string>15.0</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>NSLocationUsageDescription</key><string>新建笔记时，用大致位置查询当天的天气和温度。</string>
    <key>NSLocationWhenInUseUsageDescription</key><string>新建笔记时，用大致位置查询当天的天气和温度。</string>
</dict>
</plist>
PLIST

swift scripts/make-icon.swift "$root_dir/.build/icon-source.png"
iconset="$root_dir/.build/AppIcon.iconset"
mkdir -p "$iconset"
for size in 16 32 128 256 512; do
    sips -z "$size" "$size" "$root_dir/.build/icon-source.png" --out "$iconset/icon_${size}x${size}.png" >/dev/null
    double_size=$((size * 2))
    sips -z "$double_size" "$double_size" "$root_dir/.build/icon-source.png" --out "$iconset/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$iconset" -o "$app_dir/Contents/Resources/AppIcon.icns"
codesign --force --deep --sign - "$app_dir"

echo "应用已生成：$app_dir"
