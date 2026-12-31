#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/cache
compiler=(swiftc -module-cache-path "$PWD/.build/cache")
core=(Sources/{L10n,Preferences,AutomationRules,TriggerEngine,HomeNetwork,MenuPolicy}.swift)
"${compiler[@]}" "${core[@]}" Tests/MenuTests.swift -o .build/menu-tests
.build/menu-tests
"${compiler[@]}" "${core[@]}" Tests/Rules.swift -o .build/rules
.build/rules
# Inject an isolated defaults suite, simulated Wi-Fi gate and focus directory.
# No accessibility calls, no interaction with Home, no UI and no real settings changes.
fixture="$(mktemp -d "$PWD/.build/fixture.XXXXXXXX")"
sed 's|static let shared = Preferences()|static let shared = Preferences(defaults: UserDefaults(suiteName: "HushGlowLocalTest" + String(ProcessInfo.processInfo.processIdentifier))!)|' Sources/Preferences.swift > "$fixture/Preferences.swift"
sed 's|FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/DoNotDisturb/DB")|URL(fileURLWithPath: CommandLine.arguments[1])|;s|HomeNetwork.gate|TestNetwork.gate|g; /network.monitor(/d' Sources/TriggerEngine.swift > "$fixture/TriggerEngine.swift"
grep -q 'suiteName: "HushGlowLocalTest"' "$fixture/Preferences.swift"
grep -q 'URL(fileURLWithPath: CommandLine.arguments' "$fixture/TriggerEngine.swift"
grep -q 'TestNetwork.gate' "$fixture/TriggerEngine.swift"
"${compiler[@]}" "$fixture"/{Preferences,TriggerEngine}.swift Sources/{L10n,AutomationRules,HomeNetwork,MenuPolicy}.swift Tests/EngineTests.swift -o .build/engine-tests
.build/engine-tests "$fixture"
# Reuse the native row builder and action routing, but do not link the live AX driver.
{
  echo "import Foundation"
  sed -n '/^enum ToggleResult {/,/^}/p' Sources/HomePodController.swift
  echo 'extension HomePodController {'
  sed -n '/^    struct Device: Equatable {/,/^    }/p' Sources/HomePodController.swift
  echo '}'
} > "$fixture/Models.swift"
sed 's/SMAppService.mainApp.status/SMAppService.Status.notRegistered/g' Sources/Menus.swift > "$fixture/Menus.swift"
native=()
for source in Sources/*.swift; do
  case "$source" in
      */main.swift|*/Preferences.swift|*/TriggerEngine.swift|*/HomePodController.swift|*/Menus.swift) continue ;;
  esac
  native+=("$source")
done
"${compiler[@]}" "$fixture"/{Preferences,TriggerEngine,Models,Menus}.swift "${native[@]}" Tests/{InteractionTests,Mocks}.swift -o .build/interaction-tests
.build/interaction-tests "$fixture"
"${compiler[@]}" -target "$(uname -m)-apple-macos14.0" -warnings-as-errors -typecheck Sources/*.swift
plutil -lint Info.plist
for strings in Resources/*.lproj/*.strings; do
  plutil -lint "$strings"
done
python3 - <<'PY'
import json, subprocess
def load_strings(path):
    raw = subprocess.check_output(["plutil", "-convert", "json", "-o", "-", path])
    return json.loads(raw)
en = load_strings("Resources/en.lproj/Localizable.strings")
zh = load_strings("Resources/zh-Hans.lproj/Localizable.strings")
missing_zh = sorted(set(en) - set(zh))
missing_en = sorted(set(zh) - set(en))
assert not missing_zh and not missing_en, f"Key mismatch: missing_zh={missing_zh}, missing_en={missing_en}"
print(f"PASS {len(en)} localized keys matched between en and zh-Hans")
PY
