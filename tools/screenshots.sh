#!/usr/bin/env bash
# Скриншоты всех ключевых экранов во всех 5 темах (демо-режим приложения).
set -euo pipefail
: "${SIM:?SIM udid is required}"
APP="build/dd/Build/Products/Debug-iphonesimulator/Podkhod.app"
BUNDLE="ru.lst.podkhod"
OUT="build/shots"
mkdir -p "$OUT"

xcrun simctl boot "$SIM" 2>/dev/null || true
xcrun simctl bootstatus "$SIM" -b
xcrun simctl status_bar "$SIM" override --time "9:41" --batteryState charged --batteryLevel 100 \
  --cellularMode active --cellularBars 4 --wifiBars 3 || true
xcrun simctl install "$SIM" "$APP"

# Первый запуск — прогрев (кэш шрифтов/ассетов), без скриншота.
for warm in home work; do
  xcrun simctl terminate "$SIM" "$BUNDLE" 2>/dev/null || true
  xcrun simctl launch "$SIM" "$BUNDLE" -demoScreen "$warm" -themeID graphite >/dev/null
  sleep 6
done

# Проверяем содержимое центральной части, не учитывая системные панели.
cat > build/Frame.swift <<'SWIFT'
import Foundation
import ImageIO
import CoreGraphics
let file = URL(fileURLWithPath: CommandLine.arguments[1])
guard let source = CGImageSourceCreateWithURL(file as CFURL, nil),
      let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
      let center = image.cropping(to: CGRect(x: image.width/8, y: image.height/6,
                                            width: image.width*3/4, height: image.height*2/3)),
      let ctx = CGContext(data: nil, width: 120, height: 200, bitsPerComponent: 8,
                          bytesPerRow: 120, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0),
      let pixels = ctx.data else { exit(1) }
ctx.draw(center, in: CGRect(x: 0, y: 0, width: 120, height: 200))
let samples = UnsafeBufferPointer(start: pixels.assumingMemoryBound(to: UInt8.self), count: 24000)
let mean = samples.reduce(0.0) { $0 + Double($1) } / Double(samples.count)
let variance = samples.reduce(0.0) { $0 + pow(Double($1) - mean, 2.0) } / Double(samples.count)
exit(variance < 36 ? 1 : 0)
SWIFT
xcrun swiftc build/Frame.swift -o build/frame
for theme in graphite light neon sand ocean; do
  for screen in home work rest bodyweight history trends settings pause squat; do
    xcrun simctl terminate "$SIM" "$BUNDLE" 2>/dev/null || true
    xcrun simctl launch "$SIM" "$BUNDLE" -demoScreen "$screen" -themeID "$theme" >/dev/null
    # Экраны с переходами (полноэкранная тренировка, шторка, вложенная навигация) — ждём дольше.
    case "$screen" in squat|abs|pushup|cardiodetail|cardiowork|work|rest|tech|summary|plan|library|muscle|exercise|healthsetup|pause|wrist|data) sleep 6 ;; *) sleep 4 ;; esac
    image="$OUT/${theme}_${screen}.png"
    for attempt in 1 2 3 4; do
      xcrun simctl io "$SIM" screenshot --type=png "$image" >/dev/null
      if build/frame "$image"; then break; fi
      if [ "$attempt" = 4 ]; then echo "Blank frame: $image" >&2; exit 1; fi
      sleep 2
    done
    echo "shot ${theme}_${screen}"
  done
done
ls -la "$OUT"