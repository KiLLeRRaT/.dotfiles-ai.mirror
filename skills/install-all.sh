#!/usr/bin/env bash
set -e

npx skills add . --skill '*' --global --agent 'claude-code' --agent 'github-copilot' --yes
