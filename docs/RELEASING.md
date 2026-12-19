# Releasing Ozark OS

GitHub builds each release and publishes it, and radios update from there.
[.github/workflows/release.yml](../.github/workflows/release.yml) runs on your own build machine
(a self-hosted runner), started by the **Run workflow** button or by pushing a version tag. It:

1. Tags the commit (when started with the button), and checks that the tag matches `DISTRO_VERSION` in `meta-ozark/conf/distro/ozark.conf`.
2. Builds the ESP32 module firmware Ozark OS bundles (the lighting controller, with PlatformIO;
   `scripts/build-module-firmware.sh`), and stops if a bundled module is missing an image.
3. Builds the release image for each board, the Raspberry Pi 4 and then the Orange Pi 3B
   (`./scripts/build.sh --release [--opi3b]`: no serial console or empty root password, SSH off until Settings > Network > SSH),
   signed with the key stored in the repository's secrets. Each board has its own build tree in
   the cache folder (`build`, `build-opi3b`); downloads and shared state are shared.
4. Publishes a GitHub Release with these files, BOARD `rpi4` or `opi3b`:
   - `ozark-os-BOARD-<version>-<build>.swu`: the update, which installs on that board only
   - `ozark-update.json` (Pi 4) and `ozark-update-orangepi-3b.json`: the feeds radios check
   - `ozark-os-BOARD-<version>-<build>.img.bz2` and `.img.bmap`: the SD-card image, for new cards

A Pi 4 checks `https://github.com/mycloudllc/OZARK-OS/releases/latest/download/ozark-update.json`
and an Orange Pi `.../latest/download/ozark-update-orangepi-3b.json`, which always point at the
newest release. Those are the default update addresses in images built from now on (the Orange
Pi's from 0.2.5); Settings > Update can change them. Radios built before have an empty address:
type it into Settings > Update once.

## Branches

| Branch | What it's for | Run workflow on it builds |
|---|---|---|
| `testing` | Day-to-day work: every change lands here first | `v0.3.0-test.N`, a pre-release no radio is offered (install it from a USB drive) |
| `beta` | What's ready to try in the truck | `v0.3.0-beta.N`, a pre-release radios on the **Beta** channel get |
| `main` | Released | `v0.3.0`, the release radios on the **Stable** channel get (and Beta ones, until the next beta) |

Work moves one way, `testing` → `beta` → `main`, by merging (no feature branches):

```sh
git checkout beta && git merge --ff-only testing && git push   # testing is ready to try
git checkout main && git merge --ff-only beta && git push      # beta is ready to release
```

**Channels.** Settings > Update > **Channel**: **Stable** reads the newest release's feed
(`.../releases/latest/download/ozark-update.json`, or `ozark-update-orangepi-3b.json` on the
Orange Pi); **Beta** reads the feeds on the `beta-channel` release
(`.../releases/download/beta-channel/...`), which each beta (and each release) build points at its
own files; **Testing** reads the feeds on the `testing-channel` release, which every build
(testing, beta and release) points at its own files, so a radio on Testing gets whatever is
newest. The addresses are built into the image (`OZARK_UPDATE_FEED`, `OZARK_UPDATE_BETA_FEED`,
`OZARK_UPDATE_TESTING_FEED` in `ozark-update_1.0.bb`). Going back to Stable or Beta keeps the build
that's installed until a newer one comes out on that channel: radios never install an older version.

## Making a release

`DISTRO_VERSION` in `meta-ozark/conf/distro/ozark.conf` is the version all three branches build:
raise it on `testing` when work for the next version starts (each version is released once; its
betas share it: `v0.3.0-beta.1`, `-beta.2`, then `v0.3.0`).

**With the button** (from the browser, or your phone): the repository's **Actions > Release >
Run workflow**. Pick the branch (`main`, `beta` or `testing`) and type what's new in one line
(radios show it as the update's notes). It tags the commit (`v0.3.0`, `v0.3.0-beta.N` or
`v0.3.0-test.N`, numbered by itself) and builds. On `main` it stops if the version is already
released. Other branches are refused.

**With a tag**, from a clone:

```sh
# The first line of the message is what radios show as the update's notes
git tag -a v0.3.0 -m "Camera page, Accessories and Settings tiles"
git push origin v0.3.0
```

The release page also lists the commits since the last release (for a pre-release, since the
last tag of any kind).

Follow the build under the repository's **Actions** tab. A first build on a new runner takes
several hours. Later builds reuse the runner's cache and are much quicker.

**Other pre-releases.** A tag with another suffix (`v0.3.0-rc1`) is a pre-release no channel
points at. To try one on a radio, point Settings > Update at that release's own feed:
`https://github.com/mycloudllc/OZARK-OS/releases/download/v0.3.0-rc1/ozark-update.json`.

**Versions.** A radio offers an update when the feed's version is higher than its own, or when
the version is the same and the build is newer. Release each version once, and raise the version
for the next one.

## The phone app

Each release also builds the Ozark Remote app and attaches `ozark-remote-<version>.apk`
(`scripts/build-app.sh`, in Flutter's Docker image; `<version>` from `remote/app/pubspec.yaml`).
For just the app, from any of the three branches, in a few minutes: **Actions > App > Run
workflow**; the APK is the run's artifact (its **Summary** page, **Artifacts**). Each build's
version code is the minutes since 1970, so every APK installs as an update over an older one.

Android only updates an app with an APK signed by the same key, so the app has its own
release key, kept in the repository's secrets (below). Without it a release leaves the app
out, and the App workflow stops unless you tick **debug key** (an APK for a fresh install
only). The app installed until now was signed with a PC's debug key: the first APK with the
release key needs the old app uninstalled first (its settings and pairing go with it); after
that, updates install over it.

## Setting up (once)

### 1. The signing key

Radios only install updates signed with the key their image was built with. Give GitHub the key
your radios already have, `keys/swupdate-private.pem` from the machine you've been building on.
Never commit it.

From the repository folder, with the GitHub CLI signed in:

```sh
gh secret set SWUPDATE_PRIVATE_KEY -R mycloudllc/ozark-os < keys/swupdate-private.pem
```

Or add it in the browser: the repository's **Settings > Secrets and variables > Actions > New
repository secret**, named `SWUPDATE_PRIVATE_KEY`, with the whole file pasted in (including the
`BEGIN` and `END` lines).

Keep a backup of the key somewhere safe. Losing it means radios in the field can't be updated
without being reflashed.

Each build prints the key's fingerprint in its log ("Signing key: ..."). To compare it with your
copy:

```sh
openssl rsa -in keys/swupdate-private.pem -pubout -outform DER 2>/dev/null | sha256sum | cut -c1-16
```

### 2. The build machine (self-hosted runner)

A full build needs more disk space and time than GitHub's own machines have, so it runs on yours.
The runner only does work when a tag is pushed, and is otherwise idle.

What it needs:

- **System:** Linux on x86-64 (Ubuntu 22.04 or 24.04 works well).
- **Disk:** 200 GB free on an SSD (downloads, shared state and the build tree).
- **CPU and memory:** at least 8 cores and 16 GB of RAM. More cores make for shorter builds.
- **Software:** Docker Engine (not Docker Desktop), plus `git`, `curl`, `openssl`, `python3`,
  `python3-venv` (for PlatformIO, which builds the module firmware) and the GitHub CLI (`gh`).

**The quick way:** copy [scripts/setup-runner.sh](../scripts/setup-runner.sh) to the machine and
run it (Ubuntu, Debian or a system built on them, like Pop!_OS):

```sh
sudo bash setup-runner.sh --check                     # does the machine fit? changes nothing
sudo bash setup-runner.sh --token <TOKEN> --cache /mnt/build/ozark-cache
```

The token is on the repository's **Settings > Actions > Runners > New self-hosted runner** page
(the value after `--token`; it works for an hour). Put the cache on a disk mounted for the whole
system at boot (`/etc/fstab`), not under `/media/<you>/`: that's only mounted while you're logged
in, and only you can read it.

By hand:

1. Install Docker Engine and let the runner's user use it:
   `sudo usermod -aG docker $USER` (log out and back in afterwards).
2. On GitHub, open the repository's **Settings > Actions > Runners > New self-hosted runner**,
   and choose **Linux** and **x64**. Run the download and `./config.sh` commands it shows, on the
   build machine.
3. When `config.sh` asks for extra labels, enter `ozark-build`. The workflow only runs on a
   runner with that label.
4. Install the runner as a service, so it starts with the machine:
   `sudo ./svc.sh install && sudo ./svc.sh start`

**Where the cache goes.** By default the runner keeps its cache in `~/ozark-cache` (the
runner user's home folder). To put it on a different disk, add a repository variable
`OZARK_CACHE_DIR` under **Settings > Secrets and variables > Actions > Variables**, set to the
folder's path. Don't put the cache inside the runner's work folder: that folder is cleaned before
every build.

**On a Windows PC (WSL 2).** The runner can live in an Ubuntu WSL 2 distribution, with
these differences:

- Install Docker Engine inside WSL itself, not Docker Desktop.
- Turn on systemd in WSL (`/etc/wsl.conf`, `[boot] systemd=true`) so the runner service starts.
- Keep the cache on WSL's own disk (under `/home`), not on `/mnt/c`, which is too slow for Yocto.
- The PC has to be on and awake for a build to run.

### 3. Keep the runner to this repository's tags

The repository is public, and a self-hosted runner runs whatever a workflow tells it to. The
release workflow only runs for tags, and only people with write access can push those. Keep it
that way:

- Don't add `pull_request` triggers to workflows that run on the self-hosted runner.
- Only people with write access see the Run workflow button.
- If you add a tag ruleset that limits who can create `v*` tags, the button's run creates the
  tag as **GitHub Actions**: add it to the ruleset's bypass list (or keep to tagging by hand).
- Under **Settings > Actions > General > Approval for running fork pull request workflows from
  contributors**, choose **Require approval for all external contributors**. GitHub's default
  only asks for first-time contributors.

### 4. The app's release key

On the build machine (it has Docker), once. Use a strong password, the same for both prompts:

```sh
mkdir -p ~/ozark-keys && cd ~/ozark-keys
docker run --rm -it -v "$PWD:/k" -w /k eclipse-temurin:17-jdk \
    keytool -genkeypair -keystore ozark-remote.jks -alias ozark-remote \
    -keyalg RSA -keysize 4096 -validity 10000 -dname "CN=Ozark Mountain Technologies"
base64 -w0 ozark-remote.jks > ozark-remote.jks.b64
```

Then the repository's **Settings > Secrets and variables > Actions > New repository secret**,
four times (or `gh secret set NAME` from a clone):

| Secret | Value |
|---|---|
| `ANDROID_KEYSTORE` | the contents of `ozark-remote.jks.b64` |
| `ANDROID_KEYSTORE_PASSWORD` | the password |
| `ANDROID_KEY_ALIAS` | `ozark-remote` |
| `ANDROID_KEY_PASSWORD` | the password |

Keep `ozark-remote.jks` and its password somewhere safe, off the build machine as well (like
the update signing key): without them, no later APK can update the installed app.

## Other repositories

Only Ozark OS is released from here. The phone app, the lighting controller and the OBD reader
firmware will move to repositories of their own, with their own releases. Ozark OS will keep
bundling the module firmware it ships (see [modules/](../modules/README.md)).
