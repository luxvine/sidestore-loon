#!/usr/bin/env bash
# 用法: GH_TOKEN=ghp_xxx ./push.sh
set -euo pipefail
: "${GH_TOKEN:?需要 GH_TOKEN（GitHub Personal Access Token，需 repo 权限）}"
cd "$(dirname "$0")"
git push "https://${GH_TOKEN}@github.com/luxvine/sidestore-loon.git" HEAD:main
