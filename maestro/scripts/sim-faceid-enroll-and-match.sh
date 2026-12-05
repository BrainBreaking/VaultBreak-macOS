#!/usr/bin/env bash
# Best-effort Simulator Face ID enroll + match for Maestro unlock flow (local only).
set -euo pipefail
osascript <<'APPLESCRIPT'
tell application "Simulator" to activate
delay 0.3
tell application "System Events"
  tell process "Simulator"
    try
      click menu item "Enrolled" of menu "Face ID" of menu item "Face ID" of menu "Features" of menu bar 1
    end try
    delay 0.5
    try
      click menu item "Matching Face" of menu "Face ID" of menu item "Face ID" of menu "Features" of menu bar 1
    end try
  end tell
end tell
APPLESCRIPT