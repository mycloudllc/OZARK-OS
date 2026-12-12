#!/usr/bin/env bash
# Sets up a Linux machine as the GitHub runner that builds Ozark OS releases
# (.github/workflows/release.yml, docs/RELEASING.md).
#
#   sudo ./setup-runner.sh --check                 # only report whether the machine fits
#   sudo ./setup-runner.sh --token <TOKEN>         # set it up
#
# Options:
#   --token TOKEN    Runner registration token. GitHub: the repository's Settings >
#                    Actions > Runners > New self-hosted runner shows it (after
#                    "--token" in its config command). It works for one hour.
#   --cache DIR      Where builds keep their downloads, shared state and build
#                    tree (default: the runner user's ~/ozark-cache). 200 GB free.
#   --user NAME      The account the runner runs as (default: github-runner).
#   --repo URL       Default: https://github.com/mycloudllc/OZARK-OS
#   --name NAME      The runner's name on GitHub (default: this machine's name).
#   --check          Check the machine and stop.
#
# Installs Docker Engine (from Docker), the GitHub CLI (from GitHub), git,
# curl, openssl and python3; makes the runner's account (in the docker group);
# downloads GitHub's runner; registers it with the label "ozark-build"; and
# starts it as a service. Ubuntu, Debian, or a system built on them (Pop!_OS,
# Linux Mint, ...) on x86-64. Safe to run again.

set -euo pipefail

REPO_URL="https://github.com/mycloudllc/OZARK-OS"
RUNNER_USER="github-runner"
RUNNER_NAME="$(hostname -s)-ozark"
LABEL="ozark-build"
TOKEN=""
CACHE=""
CHECK_ONLY=0

while [ $# -gt 0 ]; do
    case "$1" in
        --token) TOKEN="$2"; shift 2 ;;
        --cache) CACHE="$2"; shift 2 ;;
        --user) RUNNER_USER="$2"; shift 2 ;;
        --repo) REPO_URL="$2"; shift 2 ;;
        --name) RUNNER_NAME="$2"; shift 2 ;;
        --check) CHECK_ONLY=1; shift ;;
        -h|--help) sed -n '2,24p' "$0"; exit 0 ;;
        *) echo "Unknown option: $1 (see --help)" >&2; exit 2 ;;
    esac
done

say()  { printf '\n==> %s\n' "$*"; }
ok()   { printf '    ok    %s\n' "$*"; }
warn() { printf '    WARN  %s\n' "$*"; WARNINGS=$((WARNINGS + 1)); }
bad()  { printf '    NO    %s\n' "$*"; PROBLEMS=$((PROBLEMS + 1)); }
WARNINGS=0
PROBLEMS=0

if [ "$(id -u)" -ne 0 ]; then
    echo "Run it with sudo: sudo $0 $*" >&2
    exit 1
fi

RUNNER_HOME="$(getent passwd "$RUNNER_USER" | cut -d: -f6 || true)"
[ -n "$RUNNER_HOME" ] || RUNNER_HOME="/home/$RUNNER_USER"
[ -n "$CACHE" ] || CACHE="$RUNNER_HOME/ozark-cache"

# --- Does the machine fit? ------------------------------------------------------
say "Checking this machine"
# shellcheck disable=SC1090
. "${OS_RELEASE:-/etc/os-release}" 2>/dev/null || true
# Docker's packages exist for Ubuntu and Debian: a system built on one of them
# (Pop!_OS, Mint, ...) uses that one's, for the release it's based on
BASE=""
CODENAME=""
case " ${ID:-} ${ID_LIKE:-} " in
    *" ubuntu "*) BASE=ubuntu; CODENAME="${UBUNTU_CODENAME:-${VERSION_CODENAME:-}}" ;;
    *" debian "*) BASE=debian; CODENAME="${DEBIAN_CODENAME:-${VERSION_CODENAME:-}}" ;;
esac
if [ -n "$BASE" ] && [ -n "$CODENAME" ]; then
    if [ "${ID:-}" = "$BASE" ]; then ok "${PRETTY_NAME:-$ID}"; else ok "${PRETTY_NAME:-$ID} (built on ${BASE^} $CODENAME)"; fi
else
    bad "${PRETTY_NAME:-unknown system}: this script knows Ubuntu, Debian and systems built on them"
fi
[ "$(uname -m)" = "x86_64" ] && ok "x86-64" || bad "$(uname -m): GitHub's runner and the build need x86-64"

cores=$(nproc)
if [ "$cores" -ge 8 ]; then ok "$cores CPU cores"; elif [ "$cores" -ge 4 ]; then warn "$cores CPU cores: works, but a first build takes a long time (8+ is better)"; else bad "$cores CPU cores: too few"; fi

mem_gb=$(awk '/MemTotal/ {printf "%d", $2/1024/1024}' /proc/meminfo)
if [ "$mem_gb" -ge 15 ]; then ok "${mem_gb} GB of memory"; elif [ "$mem_gb" -ge 8 ]; then warn "${mem_gb} GB of memory: works with fewer parallel jobs (16 GB+ is better)"; else bad "${mem_gb} GB of memory: too little (16 GB+)"; fi

# The cache's disk (or the nearest folder that exists)
probe="$CACHE"
while [ ! -d "$probe" ]; do probe="$(dirname "$probe")"; done
free_gb=$(df -Pk "$probe" | awk 'NR==2 {printf "%d", $4/1024/1024}')
fs=$(df -PT "$probe" | awk 'NR==2 {print $2}')
if [ "$free_gb" -ge 200 ]; then ok "${free_gb} GB free for the cache ($CACHE, $fs)"; elif [ "$free_gb" -ge 120 ]; then warn "${free_gb} GB free for the cache ($CACHE): enough to start; 200 GB leaves room to grow"; else bad "${free_gb} GB free for the cache ($CACHE): needs 200 GB (or pass --cache on a bigger disk)"; fi
case "$fs" in
    ext4|xfs|btrfs) ;;
    *) warn "the cache's file system is $fs: Yocto wants ext4, xfs or btrfs" ;;
esac
if grep -qi microsoft /proc/version 2>/dev/null; then
    warn "this is WSL: keep the cache under /home (not /mnt/c), and turn on systemd in /etc/wsl.conf"
fi

if command -v docker >/dev/null 2>&1; then
    if docker context inspect --format '{{.Endpoints.docker.Host}}' 2>/dev/null | grep -q '/desktop/'; then
        warn "Docker Desktop is the current docker context: the build wants Docker Engine"
    else
        ok "Docker: $(docker --version 2>/dev/null | cut -d, -f1)"
    fi
else
    ok "Docker: not installed yet (this script installs it)"
fi

if [ "$PROBLEMS" -gt 0 ]; then
    echo
    echo "This machine doesn't fit ($PROBLEMS problem(s) above). Nothing was changed."
    exit 1
fi
if [ "$CHECK_ONLY" -eq 1 ]; then
    echo
    if [ "$WARNINGS" -gt 0 ]; then
        echo "This machine fits, with $WARNINGS warning(s) above. Nothing was changed."
    else
        echo "This machine fits. Nothing was changed."
    fi
    exit 0
fi
if [ -z "$TOKEN" ]; then
    echo
    echo "Pass the registration token: --token <TOKEN>. GitHub shows it at"
    echo "$REPO_URL/settings/actions/runners/new (it works for an hour)."
    exit 2
fi

export DEBIAN_FRONTEND=noninteractive

# --- Packages --------------------------------------------------------------------
say "Installing git, curl, openssl, python3 (and venv, for PlatformIO)"
apt-get update -qq
apt-get install -y -qq git curl openssl python3 python3-venv ca-certificates gnupg jq tar >/dev/null

if ! command -v docker >/dev/null 2>&1 || ! systemctl list-unit-files docker.service >/dev/null 2>&1; then
    say "Installing Docker Engine (Docker's own packages)"
    install -m 0755 -d /etc/apt/keyrings
    curl -fsSL "https://download.docker.com/linux/$BASE/gpg" -o /etc/apt/keyrings/docker.asc
    chmod a+r /etc/apt/keyrings/docker.asc
    echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/$BASE $CODENAME stable" \
        > /etc/apt/sources.list.d/docker.list
    apt-get update -qq
    apt-get install -y -qq docker-ce docker-ce-cli containerd.io docker-buildx-plugin >/dev/null
fi
systemctl enable --now docker >/dev/null 2>&1 || true
ok "$(docker --version | cut -d, -f1)"

if ! command -v gh >/dev/null 2>&1; then
    say "Installing the GitHub CLI (GitHub's own packages)"
    curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg -o /etc/apt/keyrings/githubcli-archive-keyring.gpg
    chmod a+r /etc/apt/keyrings/githubcli-archive-keyring.gpg
    echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" \
        > /etc/apt/sources.list.d/github-cli.list
    apt-get update -qq
    apt-get install -y -qq gh >/dev/null
fi
ok "$(gh --version | head -1)"

# --- The runner's account ----------------------------------------------------------
say "The runner's account: $RUNNER_USER"
if ! id "$RUNNER_USER" >/dev/null 2>&1; then
    useradd --create-home --shell /bin/bash "$RUNNER_USER"
    ok "made $RUNNER_USER"
fi
RUNNER_HOME="$(getent passwd "$RUNNER_USER" | cut -d: -f6)"
usermod -aG docker "$RUNNER_USER"
ok "$RUNNER_USER can use Docker"
install -d -o "$RUNNER_USER" -g "$RUNNER_USER" "$CACHE"
ok "cache: $CACHE"

# --- GitHub's runner ----------------------------------------------------------------
RUNNER_DIR="$RUNNER_HOME/actions-runner"
say "GitHub's runner, in $RUNNER_DIR"
if [ ! -x "$RUNNER_DIR/config.sh" ]; then
    version=$(curl -fsSL https://api.github.com/repos/actions/runner/releases/latest | jq -r .tag_name | sed 's/^v//')
    [ -n "$version" ] && [ "$version" != "null" ] || { echo "Couldn't find the runner's latest version on GitHub." >&2; exit 1; }
    install -d -o "$RUNNER_USER" -g "$RUNNER_USER" "$RUNNER_DIR"
    curl -fsSL "https://github.com/actions/runner/releases/download/v${version}/actions-runner-linux-x64-${version}.tar.gz" \
        | sudo -u "$RUNNER_USER" tar xz -C "$RUNNER_DIR"
    "$RUNNER_DIR/bin/installdependencies.sh" >/dev/null
    ok "runner $version"
else
    ok "already downloaded"
fi

# A runner registered before is stopped and replaced (same name)
if [ -f "$RUNNER_DIR/.runner" ]; then
    (cd "$RUNNER_DIR" && ./svc.sh stop >/dev/null 2>&1 || true)
fi
sudo -u "$RUNNER_USER" bash -c "cd '$RUNNER_DIR' && ./config.sh --unattended --replace \
    --url '$REPO_URL' --token '$TOKEN' --name '$RUNNER_NAME' --labels '$LABEL' --work _work"
ok "registered as $RUNNER_NAME, label $LABEL"

say "Starting it as a service"
cd "$RUNNER_DIR"
./svc.sh install "$RUNNER_USER" >/dev/null 2>&1 || true
./svc.sh start >/dev/null
./svc.sh status | grep -E "Active:" || true

# Where builds keep their cache: the workflow reads the OZARK_CACHE_DIR
# repository variable, or else the runner user's ~/ozark-cache
default_cache="$RUNNER_HOME/ozark-cache"
cat <<EOF

Done. The runner shows up as "$RUNNER_NAME" (Idle) at
$REPO_URL/settings/actions/runners
EOF
if [ "$CACHE" != "$default_cache" ]; then
    cat <<EOF

The cache isn't in the default place, so tell the workflow where it is: add a
repository variable OZARK_CACHE_DIR = $CACHE
($REPO_URL/settings/variables/actions/new), or run on a signed-in machine:
  gh variable set OZARK_CACHE_DIR -R ${REPO_URL#https://github.com/} -b '$CACHE'
EOF
fi
cat <<EOF

Next: the signing key (docs/RELEASING.md, step 1), then tag a release.
EOF
