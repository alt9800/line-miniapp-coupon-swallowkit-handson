#!/usr/bin/env bash
set -euo pipefail

readonly functions_core_tools_version="4.12.1"
readonly swa_cli_version="2.0.9"

echo "[devcontainer] Disabling pnpm so SwallowKit selects npm..."
if command -v corepack >/dev/null 2>&1; then
  corepack_path="$(command -v corepack)"
  if ! sudo "${corepack_path}" disable pnpm; then
    echo "[devcontainer] Corepack could not disable pnpm; checking for a global installation..." >&2
  fi
fi

hash -r
if command -v pnpm >/dev/null 2>&1; then
  sudo npm uninstall --global pnpm
  hash -r
fi

if command -v pnpm >/dev/null 2>&1; then
  echo "[devcontainer] pnpm is still available at $(command -v pnpm)." >&2
  echo "[devcontainer] Cannot guarantee that SwallowKit will select npm." >&2
  exit 1
fi

echo "[devcontainer] Installing command-line tools..."
sudo apt-get update
sudo apt-get install --yes --no-install-recommends libicu-dev
sudo npm install --global \
  "azure-functions-core-tools@${functions_core_tools_version}" \
  "@azure/static-web-apps-cli@${swa_cli_version}"

echo "[devcontainer] Tool versions"
node --version
npm --version
npx --version
if command -v pnpm >/dev/null 2>&1; then
  echo "[devcontainer] Unexpected pnpm installation detected." >&2
  exit 1
else
  echo "pnpm: disabled (SwallowKit will use npm)"
fi
func --version
swa --version
az version --output table
