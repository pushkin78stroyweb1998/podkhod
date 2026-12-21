#!/usr/bin/env bash
# Логические тесты стора на Linux (Docker swift), без Xcode: проверка до облачной сборки.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
H=$(mktemp -d "${TMPDIR:-/tmp}/podkhod-tests.XXXXXX")
mkdir -p "$H/Sources/Podkhod" "$H/Tests/PodkhodTests"
cp "$ROOT"/App/Models/*.swift "$ROOT"/App/Store/WorkoutStore.swift "$ROOT"/App/Store/DemoSeed.swift "$H/Sources/Podkhod/"
# DemoSeed ссылается только на модели и стор; HealthKitProvider на Linux заменяется заглушкой.
cat > "$H/Sources/Podkhod/Stub.swift" <<'EOF'
import Foundation
@MainActor final class LiveEffects: WorkoutEffects {
  func requestPermissions() {}
  func scheduleRestEnd(at date: Date, title: String, body: String) {}
  func cancelRestEnd() {}
  func feedback(_ kind: FeedbackKind) {}
  func activity(_ snapshot: ActivitySnapshot?) {}
}
@MainActor final class HealthKitProvider: HealthProvider {
  var isAvailable: Bool { false }
  var isEntitled: Bool { false }
  func requestAuthorization() async -> String? { "stub" }
  func stats(start: Date, end: Date) async -> HealthStats? { nil }
}
func loadTestLibrary() -> ExerciseLibrary {
  try! ExerciseLibrary.load(from: Data(contentsOf: URL(fileURLWithPath: "/app/App/Resources/library.json")))
}
func loadTestAtlas() -> MuscleAtlas {
  try! MuscleAtlas.load(from: Data(contentsOf: URL(fileURLWithPath: "/app/App/Resources/atlas.json")))
}
func loadTestPlan() -> Plan {
  try! Plan.load(from: Data(contentsOf: URL(fileURLWithPath: "/app/App/Resources/plan.json")))
}
EOF
python3 - "$ROOT/Tests/WorkoutStoreTests.swift" "$H/Tests/PodkhodTests/WorkoutStoreTests.swift" <<'EOF'
import re, sys
s = open(sys.argv[1]).read()
s = s.replace("ExerciseLibrary.bundled", "loadTestLibrary()").replace("Plan.bundledDefault", "loadTestPlan()").replace("MuscleAtlas.bundled", "loadTestAtlas()")
# Картинки лежат в бандле iOS-приложения — на Linux этот цикл пропускаем.
s = re.sub(r"        for ex in testLibrary.exercises \{\n            XCTAssertNotNil\(Bundle.*?\n        \}\n", "", s, flags=re.S)
# Linux XCTest не поддерживает @MainActor-класс тестов: переносим изоляцию на методы.
s = s.replace("@MainActor\nfinal class WorkoutStoreTests", "final class WorkoutStoreTests")
s = re.sub(r"    func (test\w+)\(\)( async)?( throws)? \{", lambda m: f"    @MainActor func {m.group(1)}() async{m.group(3) or ''} {{", s)
s = s.replace("    private func makeStore", "    @MainActor private func makeStore")
s = s.replace("private lazy var fx = SilentEffects()",
              "private var fxBox: SilentEffects?\n    @MainActor private var fx: SilentEffects { if let f = fxBox { return f }; let f = SilentEffects(); fxBox = f; return f }")
open(sys.argv[2], "w").write(s)
from pathlib import Path
for test in Path(sys.argv[1]).parent.glob('*.swift'):
    if test.name == 'WorkoutStoreTests.swift': continue
    testBody = test.read_text().replace('ExerciseLibrary.bundled', 'loadTestLibrary()').replace('Plan.bundledDefault', 'loadTestPlan()').replace('MuscleAtlas.bundled', 'loadTestAtlas()')
    (Path(sys.argv[2]).parent / test.name).write_text(testBody)
EOF
cat > "$H/Package.swift" <<'EOF'
// swift-tools-version:5.9
import PackageDescription
let package = Package(name: "Podkhod", targets: [
  .target(name: "Podkhod", swiftSettings: [.unsafeFlags(["-swift-version", "5"])]),
  .testTarget(name: "PodkhodTests", dependencies: ["Podkhod"], swiftSettings: [.unsafeFlags(["-swift-version", "5"])]),
])
EOF
docker run --rm -v "$H":/pkg -v "$ROOT":/app:ro -w /pkg swift:6.1-noble bash -ec '
  for f in $(find /app/App /app/Shared /app/Widgets /app/Tests -name "*.swift"); do swiftc -parse "$f"; done && swift test' 2>&1 \
  | grep -vE "^\[[0-9]+/" | grep -E "error:|failed|Executed|passed \("
