
#!/usr/bin/env bash
set -euo pipefail

DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
cd "$DIR"

DLL="$DIR/MinecraftClient/bin/Release/net10.0/MinecraftClient.dll"

echo "=================================="
echo "       MINECRAFT CLIENT"
echo "=================================="

if ! command -v dotnet >/dev/null 2>&1; then
    echo "[ERROR] .NET tidak ditemukan!"
    exit 1
fi

if [[ ! -f "$DLL" ]]; then
    echo "[ERROR] MinecraftClient.dll tidak ditemukan!"
    echo "Lokasi yang dicari:"
    echo "$DLL"
    exit 1
fi

echo "[INFO] .NET:"
dotnet --version

echo "[INFO] Starting Minecraft Console Client..."
echo "=================================="

exec dotnet "$DLL" "$@"
