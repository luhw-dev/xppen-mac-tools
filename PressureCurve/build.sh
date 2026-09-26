#!/bin/sh
# Builds the pressure curve filter and installs it where OpenTabletDriver looks.
#
#     sh PressureCurve/build.sh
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

echo "==> building against $ASSEMBLIES"
"$DOTNET" build -c Release -p:OtdAssemblies="$ASSEMBLIES" PressureCurve.csproj

PLUGINS="$HOME/Library/Application Support/OpenTabletDriver/Plugins/PressureCurve"
mkdir -p "$PLUGINS"
cp bin/Release/net8.0/PressureCurve.dll "$PLUGINS/PressureCurve.dll"
echo "==> installed $PLUGINS/PressureCurve.dll"
echo
echo "Restart the driver so it picks the plugin up:"
echo "  launchctl kickstart -k gui/\$(id -u)/local.xppen.otd-daemon"
echo "Then enable 'Pen: Pressure Curve' in Controle XP-Pen > Filtros."
