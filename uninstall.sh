#!/bin/zsh
# Remove AGK Wind. The helper returns the fans to Auto when it stops.
HELPER=com.agentik.wind.helper
pkill -x "AGK Wind"
sudo launchctl bootout system/$HELPER
sudo rm -f /Library/LaunchDaemons/$HELPER.plist /Library/PrivilegedHelperTools/$HELPER
rm -rf "/Applications/AGK Wind.app"
defaults delete com.agentik.wind 2>/dev/null
