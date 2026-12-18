# Short names for a few of the commands in tool/.

.PHONY: allow

# Lets macOS open a downloaded File Syncer (takes its quarantine mark
# away). In Applications by default:
#   make allow
#   make allow APP="/path/to/File Syncer.app"
APP ?= /Applications/File Syncer.app
allow:
	@tool/allow_mac.sh "$(APP)"
