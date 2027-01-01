
#!/usr/bin/env bash
set -euo pipefail
umask 077

DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
INI="$DIR/MinecraftClient.ini"
LOGIN="$DIR/login.txt"

echo "=================================="
echo "      MCC ACCOUNT CONFIG"
echo "=================================="

if [[ ! -f "$INI" ]]; then
    echo "[ERROR] MinecraftClient.ini tidak ditemukan!"
    exit 1
fi

if ! command -v python3 >/dev/null 2>&1; then
    echo "[ERROR] Python belum terinstall."
    echo "Install dengan: pkg install python"
    exit 1
fi

read -rp "Minecraft Username: " USERNAME
read -rsp "Password login server (/login): " PASSWORD
echo

if [[ -z "$USERNAME" || -z "$PASSWORD" ]]; then
    echo "[ERROR] Username/password tidak boleh kosong."
    exit 1
fi

export MC_USERNAME="$USERNAME"
export MC_PASSWORD="$PASSWORD"

python3 - "$INI" "$LOGIN" <<'PY'
import os
import sys
import re
import json
import shutil
from pathlib import Path

ini = Path(sys.argv[1])
login = Path(sys.argv[2])

username = os.environ["MC_USERNAME"]
password = os.environ["MC_PASSWORD"]

# Update username dalam Account block
content = ini.read_text()

pattern = re.compile(
    r'(\bAccount\s*=\s*\{)(.*?)(\})',
    re.DOTALL
)

match = pattern.search(content)

if not match:
    raise SystemExit("[ERROR] Account block tidak ditemukan di INI.")

body = match.group(2)

body, count = re.subn(
    r'(\bLogin\s*=\s*)"(?:\\.|[^"\\])*"',
    lambda m: m.group(1) + json.dumps(username),
    body,
    count=1
)

if count == 0:
    raise SystemExit("[ERROR] Field Login tidak ditemukan di Account.")

content = (
    content[:match.start(2)]
    + body
    + content[match.end(2):]
)

# Backup konfigurasi
shutil.copy2(ini, str(ini) + ".bak")
os.chmod(str(ini) + ".bak", 0o600)

ini.write_text(content)

# Update login.txt
if login.exists():
    script = login.read_text()
else:
    script = (
        "# Login server\n"
        "wait 60\n"
        "send /login\n"
        "wait 100\n"
        "send /move oneblock\n"
    )

login_command = "send /login " + password

pattern = re.compile(
    r'(?im)^\s*send\s+/login(?:\s+.*)?$'
)

if pattern.search(script):
    script = pattern.sub(lambda _: login_command, script, count=1)
else:
    lines = script.splitlines()

    insert_at = next(
        (i + 1 for i, line in enumerate(lines)
         if re.match(r'^\s*wait\s+60\s*$', line, re.I)),
        len(lines)
    )

    lines.insert(insert_at, login_command)
    script = "\n".join(lines) + "\n"

if login.exists():
    shutil.copy2(login, str(login) + ".bak")
    os.chmod(str(login) + ".bak", 0o600)

login.write_text(script)
os.chmod(login, 0o600)

print("\n[SUCCESS] Konfigurasi berhasil diperbarui!")
print("Username:", username)
print("Password login server: tersimpan")
print("MinecraftClient.ini: updated")
print("login.txt: updated")
print("\nAccount Password di INI tetap tidak diubah.")
PY

unset MC_USERNAME MC_PASSWORD

echo
echo "=================================="
echo "       SETUP SELESAI!"
echo "=================================="
echo "Jalankan MCC dengan: ./start.sh"
