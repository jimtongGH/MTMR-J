#!/bin/sh
# MTMR-J helper programs, built with the Swift compiler alone (no Xcode project).
# Sources:
#   ../MTMR/J/Core  shared with the MTMR-J widgets inside MTMR: paths, storage, signals, timers,
#                   battery / clock text, media cache, Dock pins / usage / ordering
#   ./              helper-only code: Media (mediad, Safari), System, Dock (daemon, icons, config),
#                   UI (TimerBar pages), Diag, Main (entry points + tests), Tools
# Installs into OUT (default ~/Library/Application Support/MTMR/Extras):
#   tbcore        = Core + Diag                       (CLI, a few ms per call)
#   tbdock        = Core + Dock                       (Dock daemon)
#   tbctl         = System                            (system toggles CLI)
#   TimerBar.app  = Core + Media + System + UI        (pages + mediad; a real app for notifications)
# Regression tests run first; nothing is installed if they fail.
# Templates (media-*.applescript, local.mtmr.tbdock.plist) carry @EXTRAS@, filled with OUT on install.
cd "$(dirname "$0")" || exit 1
OUT="${OUT:-$HOME/Library/Application Support/MTMR/Extras}"
C=../MTMR/J/Core
CORE="$C/Shared/*.swift $C/Timers/*.swift $C/Status/*.swift $C/Media/*.swift $C/Dock/*.swift"
T=$(mktemp -d)
: > "$T/empty.modulemap"
# 命令行工具里有个重复的 SwiftBridging 模块定义会让编译报错，用 overlay 把它屏蔽掉
cat > "$T/overlay.yaml" <<YAML
{ "version": 0, "case-sensitive": "false", "roots": [ { "type": "file",
  "name": "/Library/Developer/CommandLineTools/usr/include/swift/module.modulemap",
  "external-contents": "$T/empty.modulemap" } ] }
YAML
F="-O -whole-module-optimization -vfsoverlay $T/overlay.yaml -Xcc -ivfsoverlay -Xcc $T/overlay.yaml"

# 有顶层代码的入口文件在多文件编译时必须叫 main.swift，拷一份过去
build() {   # build 输出 入口 源文件...
    out=$1; entry=$2; shift 2
    mkdir -p "$T/$out"; cp "Main/$entry" "$T/$out/main.swift"
    # shellcheck disable=SC2086  (CORE is a list of globs on purpose)
    swiftc $F "$@" "$T/$out/main.swift" -o "$T/$out/bin" && mkdir -p "$(dirname "$OUT/$out")" && mv -f "$T/$out/bin" "$OUT/$out"
}
# 回归测试先跑：不过就停在这里，不安装任何新版本（旧版本继续工作）
build .tbtest tests.swift $CORE Media/Script.swift Media/SafariVideo.swift || exit 1
"$OUT/.tbtest" || { rm -f "$OUT/.tbtest"; echo "tests failed, nothing installed"; exit 1; }
rm -f "$OUT/.tbtest"

APP=TimerBar.app
mkdir -p "$OUT/$APP/Contents/MacOS" "$OUT/$APP/Contents/Resources"
build "$APP/Contents/MacOS/TimerBar" timerbar.swift $CORE Media/*.swift System/*.swift UI/*.swift && \
build tbcore tbcore.swift $CORE Diag/*.swift && \
build tbdock tbdock.swift $CORE Dock/*.swift && \
build tbctl tbctl.swift System/*.swift && \
cp AppIcon.icns "$OUT/$APP/Contents/Resources/AppIcon.icns" && \
for f in media-*.applescript; do sed "s|@EXTRAS@|$OUT|g" "$f" > "$OUT/$f"; done && \
sed "s|@EXTRAS@|$OUT|g" local.mtmr.tbdock.plist > "$OUT/local.mtmr.tbdock.plist" && \
cat > "$OUT/$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>local.mtmr.timerbar</string>
  <key>CFBundleName</key><string>计时器</string>
  <key>CFBundleDisplayName</key><string>计时器</string>
  <key>CFBundleExecutable</key><string>TimerBar</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>12.0</string>
  <key>LSUIElement</key><true/>
</dict></plist>
PLIST
rc=$?
[ $rc -eq 0 ] || { rm -rf "$T"; exit $rc; }
# Sign with the stable local identity when there is one (permissions survive rebuilds), else ad hoc
ID=$(security find-identity -v -p codesigning 2>/dev/null | awk -F'"' '/Apple Development/{print $2; exit}')
codesign --force --sign "${ID:--}" "$OUT/$APP" 2>/dev/null
# 主界面控制中心按钮的图标（SF Symbols → icons/cc.png；页面里的图标是程序直接画的）
mkdir -p "$T/icons"; cp Tools/MakeIcons.swift "$T/icons/main.swift"
swiftc -vfsoverlay "$T/overlay.yaml" -Xcc -ivfsoverlay -Xcc "$T/overlay.yaml" "$T/icons/main.swift" -o "$T/icons/makeicons" && \
(cd "$OUT" && "$T/icons/makeicons" icons cc=switch.2)
pkill -f 'MacOS/TimerBar mediad'      # 换上新版 mediad（主界面下一次刷新会拉起）
rm -rf "$T"
exit 0
