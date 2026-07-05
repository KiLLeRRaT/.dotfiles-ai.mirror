#!/usr/bin/env bash
set -e

npx skills add . --skill '*' --global --yes \
	--agent 'claude-code' \
	--agent 'github-copilot' \
	--agent 'opencode'
