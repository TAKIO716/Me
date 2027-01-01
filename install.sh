#!/data/data/com.termux/files/usr/bin/bash
set -Eeuo pipefail

# Directory containing install.sh; launcher wrappers will be created here.
INSTALLER_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

# MCC native Termux installer
# Installs build dependencies, clones MCC, copies the user's GitHub template,
# builds MCC, and optionally runs the template setup.sh.

MCC_REPO="https://github.com/MCCTeam/Minecraft-Console-Client.git"
TEMPLATE_REPO="https://github.com/TAKIO716/Me.git"
TEMPLATE_PATH="template"
MCC_DIR="$HOME/Minecraft-Console-Client"

C_RESET='\033[0m'
C_INFO='\033[0;36m'
C_OK='\033[0;32m'
C_WARN='\033[1;33m'
C_ERR='\033[0;31m'

info() { printf "${C_INFO}[INFO]${C_RESET} %s\n" "$*"; }
ok()   { printf "${C_OK}[ OK ]${C_RESET} %s\n" "$*"; }
warn() { printf "${C_WARN}[WARN]${C_RESET} %s\n" "$*"; }
die()  { printf "${C_ERR}[ERROR]${C_RESET} %s\n" "$*" >&2; exit 1; }

command -v pkg >/dev/null 2>&1 || die "Jalankan script ini dari Termux, bukan Ubuntu/PC."
command -v git >/dev/null 2>&1 || warn "Git belum tersedia; akan dipasang pada langkah dependency."

if [[ -e "$MCC_DIR" ]]; then
    die "Folder tujuan sudah ada: $MCC_DIR
Pindahkan/backup folder itu dulu, atau ubah MCC_DIR di install.sh. Installer tidak akan menghapus folder lama."
fi

WORK_DIR="$(mktemp -d "$HOME/.mcc-install.XXXXXX")"
cleanup() { rm -rf "$WORK_DIR"; }
trap cleanup EXIT INT TERM

printf '\n==============================================\n'
printf '       MCC NATIVE TERMUX INSTALLER\n'
printf '==============================================\n\n'

# 1. Update Termux and install packages
info "Memperbarui daftar paket Termux..."
pkg update -y
info "Meng-upgrade paket yang sudah terpasang..."
pkg upgrade -y

info "Meng-install .NET 10 SDK, Git, dan Python..."
pkg install -y dotnet-sdk-10.0 git python

command -v dotnet >/dev/null 2>&1 || die ".NET SDK tidak ditemukan setelah instalasi."
command -v git >/dev/null 2>&1 || die "Git tidak ditemukan setelah instalasi."
command -v python >/dev/null 2>&1 || die "Python tidak ditemukan setelah instalasi."

DOTNET_VERSION="$(dotnet --version)"
[[ "$DOTNET_VERSION" == 10.* ]] || die "Diperlukan .NET SDK 10.x, tetapi yang terdeteksi: $DOTNET_VERSION"
ok ".NET SDK $DOTNET_VERSION, Git, dan Python siap."

# 2. Clone MCC with its submodules
info "Mengunduh source MCC resmi..."
git clone --depth 1 --recurse-submodules "$MCC_REPO" "$MCC_DIR" \
    || die "Gagal mengunduh source MCC. Periksa koneksi internet dan coba lagi."
ok "Source MCC berhasil diunduh."

# 3. Get only the template/ directory from the user's repository
info "Mengunduh folder template dari GitHub..."
TEMPLATE_CLONE="$WORK_DIR/template-repo"
if git clone --depth 1 --filter=blob:none --sparse "$TEMPLATE_REPO" "$TEMPLATE_CLONE"; then
    git -C "$TEMPLATE_CLONE" sparse-checkout set "$TEMPLATE_PATH" \
        || die "Gagal mengambil folder '$TEMPLATE_PATH' dari repository template."
else
    warn "Sparse clone tidak berhasil; mencoba shallow clone biasa..."
    rm -rf "$TEMPLATE_CLONE"
    git clone --depth 1 "$TEMPLATE_REPO" "$TEMPLATE_CLONE" \
        || die "Gagal mengunduh repository template GitHub."
fi

TEMPLATE_DIR="$TEMPLATE_CLONE/$TEMPLATE_PATH"
[[ -d "$TEMPLATE_DIR" ]] || die "Folder '$TEMPLATE_PATH' tidak ditemukan di repository $TEMPLATE_REPO"

# Require the files the user supplied / described.
REQUIRED_FILES=(
    "MinecraftClient.ini"
    "login.txt"
    "fastdig.cs"
    "setup.sh"
    "start.sh"
)
for file in "${REQUIRED_FILES[@]}"; do
    [[ -f "$TEMPLATE_DIR/$file" ]] || die "File template tidak ditemukan: $TEMPLATE_PATH/$file"
done

info "Menyalin file template ke folder MCC..."
cp -a "$TEMPLATE_DIR/." "$MCC_DIR/"
ok "MinecraftClient.ini, login.txt, fastdig.cs, setup.sh, dan start.sh disalin."

# 4. Check that the supplied configuration still has the expected wiring.
INI_FILE="$MCC_DIR/MinecraftClient.ini"
LOGIN_FILE="$MCC_DIR/login.txt"

if ! grep -Eq 'Action[[:space:]]*=[[:space:]]*"script login\.txt"' "$INI_FILE"; then
    warn 'MinecraftClient.ini tidak memuat Action = "script login.txt". Periksa ScriptScheduler secara manual.'
fi
if ! grep -Eiq 'send[[:space:]]+/login([[:space:]]|$)' "$LOGIN_FILE"; then
    warn "login.txt tidak menemukan perintah 'send /login ...'. Periksa file login.txt."
fi
if ! grep -Eiq 'send[[:space:]]+/move[[:space:]]+oneblock' "$LOGIN_FILE"; then
    warn "login.txt tidak menemukan perintah '/move oneblock'."
fi
if ! grep -Eiq 'script[[:space:]]+fastdig\.cs' "$LOGIN_FILE"; then
    warn "login.txt tidak memanggil fastdig.cs."
fi
if ! grep -Fq 'MCC.LoadBot(new FastDig())' "$MCC_DIR/fastdig.cs"; then
    warn "fastdig.cs tidak berisi pemanggilan MCC.LoadBot(new FastDig()). Periksa script tersebut."
fi

# 5. Build MCC using the solution file documented by MCC.
SOLUTION="$MCC_DIR/MinecraftClient.sln"
if [[ ! -f "$SOLUTION" ]]; then
    SOLUTION="$(find "$MCC_DIR" -maxdepth 4 -type f \( -name '*.sln' -o -name '*.slnx' \) -print -quit)"
fi
if [[ -z "${SOLUTION:-}" || ! -f "$SOLUTION" ]]; then
    die "File solution .sln/.slnx tidak ditemukan di source MCC."
fi

info "Build MCC Release (proses ini bisa memakan waktu)..."
dotnet build "$SOLUTION" --configuration Release
ok "Build MCC selesai."

# 6. Locate the actual output DLL and validate it.
DLL_PATH="$(find "$MCC_DIR/MinecraftClient/bin/Release" -type f -name 'MinecraftClient.dll' -print -quit 2>/dev/null || true)"
[[ -n "$DLL_PATH" && -f "$DLL_PATH" ]] || die "MinecraftClient.dll tidak ditemukan di output build Release."

# 7. Set permissions and create launchers beside install.sh.
# The real setup.sh/start.sh remain in MCC_DIR beside their config and DLL files.
chmod +x "$MCC_DIR/setup.sh" "$MCC_DIR/start.sh"
chmod 600 "$MCC_DIR/login.txt" "$MCC_DIR/MinecraftClient.ini"
chmod 600 "$MCC_DIR/fastdig.cs"

info "Membuat setup.sh dan start.sh di folder install.sh..."

cat > "$INSTALLER_DIR/setup.sh" <<'SETUP_WRAPPER'
#!/data/data/com.termux/files/usr/bin/bash
set -Eeuo pipefail
MCC_DIR="$HOME/Minecraft-Console-Client"
if [[ ! -f "$MCC_DIR/setup.sh" ]]; then
    echo "[ERROR] Setup MCC tidak ditemukan di: $MCC_DIR" >&2
    exit 1
fi
cd "$MCC_DIR"
exec bash "$MCC_DIR/setup.sh" "$@"
SETUP_WRAPPER

cat > "$INSTALLER_DIR/start.sh" <<'START_WRAPPER'
#!/data/data/com.termux/files/usr/bin/bash
set -Eeuo pipefail
MCC_DIR="$HOME/Minecraft-Console-Client"
if [[ ! -f "$MCC_DIR/start.sh" ]]; then
    echo "[ERROR] Start MCC tidak ditemukan di: $MCC_DIR" >&2
    exit 1
fi
cd "$MCC_DIR"
exec bash "$MCC_DIR/start.sh" "$@"
START_WRAPPER

chmod 700 "$INSTALLER_DIR/setup.sh" "$INSTALLER_DIR/start.sh" 2>/dev/null || true
ok "Launcher setup.sh dan start.sh dibuat di: $INSTALLER_DIR"

printf '\n==============================================\n'
printf '              INSTALL SELESAI\n'
printf '==============================================\n'
printf 'Folder MCC : %s\n' "$MCC_DIR"
printf 'DLL        : %s\n' "$DLL_PATH"
printf '\nFile template sudah dipasang dan MCC berhasil dibuild.\n'
printf 'Password di login.txt disimpan sebagai teks biasa; jangan bagikan file tersebut.\n'

# 8. Configure account interactively if a terminal is available.
if [[ -t 0 ]]; then
    printf '\n'
    read -r -p "Jalankan setup.sh untuk mengatur username/password sekarang? [Y/n] " ANSWER
    case "$ANSWER" in
        n|N|no|NO)
            info "Setup akun dilewati. Jalankan nanti: bash '$INSTALLER_DIR/setup.sh'"
            ;;
        *)
            info "Menjalankan setup.sh..."
            bash "$INSTALLER_DIR/setup.sh"
            chmod 600 "$MCC_DIR/login.txt" "$MCC_DIR/MinecraftClient.ini"
            ok "Setup akun selesai."
            ;;
    esac
else
    warn "Tidak ada terminal interaktif; setup akun dilewati."
fi

printf '\nLauncher dibuat di folder install.sh:\n  %s\n' "$INSTALLER_DIR"
printf '\nUntuk menjalankan MCC (tanpa cd ke folder MCC):\n  cd "%s" && bash ./start.sh\n' "$INSTALLER_DIR"
printf 'Untuk mengatur ulang akun:\n  cd "%s" && bash ./setup.sh\n' "$INSTALLER_DIR"
