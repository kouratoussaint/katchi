#!/bin/bash
# Sur les machines de GitHub seulement : répond « Autoriser » à la question de
# macOS sur le réseau local, que personne d'autre ne peut accepter.
[ "${GITHUB_ACTIONS:-}" = "true" ] || { echo "Réservé à GitHub Actions"; exit 1; }
for _ in $(seq 1 600); do
  osascript 2>&1 <<'APPLESCRIPT' | grep -v '^$'
tell application "System Events"
  repeat with nom in {"UserNotificationCenter", "CoreServicesUIAgent"}
    if exists process nom then
      tell process nom
        repeat with w in windows
          set textes to value of static texts of w as text
          if textes contains "KATCHI" and exists button "Allow" of w then
            click button "Allow" of w
            return "Accepté : " & textes
          end if
        end repeat
      end tell
    end if
  end repeat
end tell
APPLESCRIPT
  sleep 2
done
