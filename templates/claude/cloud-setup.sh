#!/bin/bash
# Setup script for Claude Code's cloud sessions (claude.ai/code): installs PowerShell 7, which the guard needs.
# A person pastes it into the cloud environment's "Setup script" box; it is not copied into the repos.
# It runs as root on Ubuntu 24.04 before Claude Code starts. The network level must allow packages.microsoft.com
# (the "Trusted" level does).
#
# Security: PowerShell comes from Microsoft's own apt repository over HTTPS. The signing key must have the fingerprint
# below, and apt accepts only packages signed with that key, from that repository alone (signed-by).
#
# It always exits 0: sessions that don't need PowerShell still start if the install fails. In a session with one of
# our repos the guard then can't start, and Claude Code blocks every call the guard should have checked.
# The result is cached for about two days, also a failed one. To try again, change this script in the environment's
# settings (a space is enough) and start a new session.
set +e -uo pipefail

install_pwsh() {
  set -e
  local fpr=BC528686B50D79E339D3721CEB3E94ADBE1229CF key=/usr/share/keyrings/microsoft-powershell.asc tmp found
  export DEBIAN_FRONTEND=noninteractive
  # Other package sources may be unreachable from the session; only the install below has to succeed.
  apt-get update -qq || true
  apt-get install -y -qq --no-install-recommends ca-certificates curl gnupg >/dev/null
  tmp=$(mktemp -d)
  curl -fsSL --proto '=https' --retry 3 -o "$tmp/key.asc" https://packages.microsoft.com/keys/microsoft.asc
  found=$(GNUPGHOME="$tmp" gpg --batch --show-keys --with-colons "$tmp/key.asc" 2>/dev/null | awk -F: '$1 == "fpr" { print $10 }')
  if [ "$found" != "$fpr" ]; then
    echo "cloud-setup: the signing key is not the expected one; PowerShell is not installed" >&2
    return 1
  fi
  install -m 0644 "$tmp/key.asc" "$key"
  echo "deb [arch=amd64 signed-by=$key] https://packages.microsoft.com/ubuntu/24.04/prod noble main" \
    > /etc/apt/sources.list.d/microsoft-powershell.list
  apt-get update -qq -o Dir::Etc::sourcelist=sources.list.d/microsoft-powershell.list -o Dir::Etc::sourceparts=- \
    -o APT::Get::List-Cleanup=0
  apt-get install -y -qq --no-install-recommends powershell >/dev/null
  pwsh -NoProfile -Command '$PSVersionTable.PSVersion.ToString()'
}

if command -v pwsh >/dev/null 2>&1; then
  echo "cloud-setup: PowerShell is already installed"
else
  for try in 1 2; do
    # A subshell on its own line: inside an "if" or with "||", bash would ignore the set -e above.
    (install_pwsh)
    result=$?
    [ "$result" -eq 0 ] && break
    sleep 5
  done
  if [ "$result" -eq 0 ]; then
    echo "cloud-setup: PowerShell is installed"
  else
    echo "cloud-setup: PowerShell could NOT be installed, so the guard blocks Claude in repos that use it." \
      "To try again, change this script in the environment's settings and start a new session" >&2
  fi
fi
exit 0
