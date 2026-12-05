# Ozark Remote: sets up Flutter and the Android SDK on Windows for building and
# running the app from VS Code. Run it with setup-windows.bat (double-click).
#
# Installs (skips whatever is already there):
#   - Flutter 3.27.1 (git clone)          -> C:\src\flutter
#   - Microsoft OpenJDK 17 (winget)       -> C:\Program Files\Microsoft\jdk-17...
#   - Android command-line tools + SDK    -> %LOCALAPPDATA%\Android\Sdk
#       platform-tools, android-31/33/34/35, build-tools 34+35, Google USB driver
# Adds Flutter and the SDK tools to your user PATH, sets ANDROID_HOME,
# accepts the Android licenses, and runs flutter doctor.

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'   # Invoke-WebRequest is far faster without the progress bar

$FlutterVersion = '3.27.1'
$FlutterDir     = 'C:\src\flutter'
$SdkDir         = Join-Path $env:LOCALAPPDATA 'Android\Sdk'
$CmdlineZipUrl  = 'https://dl.google.com/android/repository/commandlinetools-win-11076708_latest.zip'
$SdkPackages    = @('platform-tools', 'platforms;android-31', 'platforms;android-33', 'platforms;android-34', 'platforms;android-35', 'build-tools;34.0.0', 'build-tools;35.0.0', 'cmdline-tools;latest', 'extras;google;usb_driver')

function Step($text) { Write-Host ''; Write-Host "==> $text" -ForegroundColor Cyan }

function Add-UserPath($dir) {
    $path = [Environment]::GetEnvironmentVariable('Path', 'User')
    $parts = @($path -split ';' | Where-Object { $_ })
    if ($parts -notcontains $dir) {
        [Environment]::SetEnvironmentVariable('Path', (($parts + $dir) -join ';'), 'User')
        Write-Host "    Added to your PATH: $dir"
    }
    if (($env:Path -split ';') -notcontains $dir) { $env:Path = "$env:Path;$dir" }
}

# --- Git -----------------------------------------------------------------
Step 'Checking Git'
if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
    throw 'Git is not on your PATH. Install it (winget install Git.Git), open a new window, and run this again.'
}
git --version

# --- Flutter -------------------------------------------------------------
Step "Flutter $FlutterVersion"
if (Test-Path (Join-Path $FlutterDir 'bin\flutter.bat')) {
    Write-Host "    Already at $FlutterDir"
} else {
    New-Item -ItemType Directory -Force -Path (Split-Path $FlutterDir) | Out-Null
    git clone --depth 1 -b $FlutterVersion https://github.com/flutter/flutter.git $FlutterDir
    if ($LASTEXITCODE -ne 0) { throw 'git clone of Flutter failed' }
}
Add-UserPath (Join-Path $FlutterDir 'bin')

# --- Java 17 (Gradle needs it) -------------------------------------------
Step 'Java 17'
function Find-Jdk {
    Get-ChildItem 'C:\Program Files\Microsoft' -Directory -Filter 'jdk-17*' -ErrorAction SilentlyContinue |
        Sort-Object Name -Descending | Select-Object -First 1
}
$jdk = Find-Jdk
if (-not $jdk) {
    Write-Host '    Installing Microsoft OpenJDK 17 (Windows may ask for permission)...'
    winget install --id Microsoft.OpenJDK.17 -e --accept-package-agreements --accept-source-agreements --silent
    $jdk = Find-Jdk
    if (-not $jdk) { throw 'JDK 17 did not install. Run: winget install Microsoft.OpenJDK.17' }
}
$JavaHome = $jdk.FullName
Write-Host "    $JavaHome"
$env:JAVA_HOME = $JavaHome
if (($env:Path -split ';') -notcontains "$JavaHome\bin") { $env:Path = "$JavaHome\bin;$env:Path" }

# --- Android SDK ---------------------------------------------------------
Step 'Android command-line tools'
$sdkmanager = Join-Path $SdkDir 'cmdline-tools\latest\bin\sdkmanager.bat'
if (Test-Path $sdkmanager) {
    Write-Host "    Already at $SdkDir"
} else {
    $tmp = Join-Path $env:TEMP 'ozark-cmdline-tools'
    Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
    New-Item -ItemType Directory -Force -Path $tmp | Out-Null
    $zip = Join-Path $tmp 'cmdline-tools.zip'
    Write-Host '    Downloading from dl.google.com...'
    Invoke-WebRequest -Uri $CmdlineZipUrl -OutFile $zip -UseBasicParsing
    Expand-Archive $zip -DestinationPath $tmp -Force
    $dest = Join-Path $SdkDir 'cmdline-tools\latest'
    New-Item -ItemType Directory -Force -Path (Split-Path $dest) | Out-Null
    Move-Item (Join-Path $tmp 'cmdline-tools') $dest
    Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
}

[Environment]::SetEnvironmentVariable('ANDROID_HOME', $SdkDir, 'User')
$env:ANDROID_HOME = $SdkDir
Add-UserPath (Join-Path $SdkDir 'platform-tools')

Step 'Accepting the Android SDK licenses'
$yes = (1..30 | ForEach-Object { 'y' }) -join "`n"
$yes | & $sdkmanager --sdk_root=$SdkDir --licenses | Out-Null

Step 'Installing SDK packages (a few hundred MB)'
& $sdkmanager --sdk_root=$SdkDir @SdkPackages
if ($LASTEXITCODE -ne 0) { throw 'sdkmanager failed to install the packages' }

# --- Point Flutter at them -----------------------------------------------
Step 'Configuring Flutter'
$flutter = Join-Path $FlutterDir 'bin\flutter.bat'
& $flutter config --no-analytics | Out-Null
& $flutter config --android-sdk $SdkDir
& $flutter config --jdk-dir $JavaHome
$yes | & $flutter doctor --android-licenses | Out-Null

Step 'flutter doctor (Visual Studio / Windows desktop can stay red: not needed)'
& $flutter doctor

# --- The app's packages --------------------------------------------------
$app = $PSScriptRoot
if (Test-Path (Join-Path $app 'pubspec.yaml')) {
    Step 'flutter pub get for Ozark Remote'
    Push-Location $app
    & $flutter pub get
    Pop-Location
}

Write-Host ''
Write-Host 'Done. Close and reopen VS Code (and any terminals) so they see the new PATH.' -ForegroundColor Green
Write-Host 'Then plug in your phone with USB debugging on and run: flutter devices'
