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

for theme in graphite light neon sand ocean; do
  for screen in cardio cardiodetail cardiowork work pause wrist trends data plan; do
    xcrun simctl terminate "$SIM" "$BUNDLE" 2>/dev/null || true
    xcrun simctl launch "$SIM" "$BUNDLE" -demoScreen "$screen" -themeID "$theme" >/dev/null
    # Экраны с переходами (полноэкранная тренировка, шторка, вложенная навигация) — ждём дольше.
    case "$screen" in cardiodetail|cardiowork|work|rest|tech|summary|plan|library|muscle|exercise|healthsetup|pause|wrist|data) sleep 6 ;; *) sleep 4 ;; esac
    xcrun simctl io "$SIM" screenshot --type=png "$OUT/${theme}_${screen}.png" >/dev/null
    echo "shot ${theme}_${screen}"
  done
done
ls -la "$OUT"