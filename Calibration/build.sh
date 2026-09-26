#!/bin/sh
# Builds the calibration filters, runs their tests and installs them where
# OpenTabletDriver looks, then restarts the driver so it loads them.
#
#     sh Calibration/build.sh
#
# Needs the .NET 8 SDK (dotnet) and an installed OpenTabletDriver to compile
# against. Point OTD_APP at OpenTabletDriver.app if it lives somewhere unusual.
set -eu
cd "$(dirname "$0")"

SUFFIX="OpenTabletDriver.app/Contents/MacOS"
find_assemblies() {
    [ -n "${OTD_APP:-}" ] && { echo "$OTD_APP/Contents/MacOS"; return; }
    for candidate in "/Applications/$SUFFIX" "$HOME/Applications/$SUFFIX" "$HOME/Applications"/*/"$SUFFIX"; do
        [ -f "$candidate/OpenTabletDriver.Plugin.dll" ] && { echo "$candidate"; return; }
    done
}
ASSEMBLIES="$(find_assemblies || true)"
if [ -z "$ASSEMBLIES" ]; then
    echo "OpenTabletDriver not found. Install it, or set OTD_APP to its .app." >&2
    exit 1
fi

DOTNET="$(command -v dotnet || true)"
[ -z "$DOTNET" ] && [ -x "$HOME/.dotnet/dotnet" ] && DOTNET="$HOME/.dotnet/dotnet"
if [ -z "$DOTNET" ]; then
    echo "The .NET 8 SDK is not installed. Get it with:" >&2
    echo "  curl -fsSL https://dot.net/v1/dotnet-install.sh | sh -s -- --channel 8.0 --install-dir \"\$HOME/.dotnet\"" >&2
    exit 1
fi

echo "==> testing against $ASSEMBLIES"
"$DOTNET" run -c Release -p:OtdAssemblies="$ASSEMBLIES" --project tests/Tests.csproj

PLUGINS="$HOME/Library/Application Support/OpenTabletDriver/Plugins"
for plugin in FullCalibration TiltCompensation EraserNoTilt; do
    "$DOTNET" build -c Release -p:OtdAssemblies="$ASSEMBLIES" "$plugin/$plugin.csproj" >/dev/null
    mkdir -p "$PLUGINS/$plugin"
    cp "$plugin/bin/Release/net8.0/$plugin.dll" "$PLUGINS/$plugin/$plugin.dll"
    echo "==> installed $PLUGINS/$plugin/$plugin.dll"
done

# The driver only loads plugins when it starts.
if launchctl print "gui/$(id -u)/local.xppen.otd-daemon" >/dev/null 2>&1; then
    launchctl kickstart -k "gui/$(id -u)/local.xppen.otd-daemon"
    echo "==> driver restarted"
else
    echo "Restart OpenTabletDriver so it picks the filters up."
fi
