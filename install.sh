#!/data/data/com.termux/files/usr/bin/bash
# ============================================================
# MCC NATIVE TERMUX INSTALLER — COLOR TERMINAL EDITION
# Animated step progress, live command logs, and saved log file.
# ============================================================
set -Eeuo pipefail

INSTALLER_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
MCC_REPO="https://github.com/MCCTeam/Minecraft-Console-Client.git"
TEMPLATE_REPO="https://github.com/TAKIO716/Me.git"
TEMPLATE_PATH="template"
MCC_DIR="$HOME/Minecraft-Console-Client"

# ---------- Terminal colors ----------
TTY=0
[[ -t 1 ]] && TTY=1
if [[ "$TTY" -eq 1 && -z "${NO_COLOR:-}" ]]; then
    C_RESET=$'\033[0m'
    C_BOLD=$'\033[1m'
    C_DIM=$'\033[2m'
    C_RED=$'\033[1;31m'
    C_GREEN=$'\033[1;32m'
    C_YELLOW=$'\033[1;33m'
    C_BLUE=$'\033[1;34m'
    C_MAGENTA=$'\033[1;35m'
    C_CYAN=$'\033[1;36m'
    C_WHITE=$'\033[1;37m'
    C_GRAY=$'\033[0;37m'
    C_CLEAR_LINE=$'\033[2K'
else
    C_RESET='' C_BOLD='' C_DIM='' C_RED='' C_GREEN='' C_YELLOW=''
    C_BLUE='' C_MAGENTA='' C_CYAN='' C_WHITE='' C_GRAY='' C_CLEAR_LINE=''
fi

# ---------- Log and temporary workspace ----------
STAMP="$(date '+%Y%m%d-%H%M%S')"
LOG_FILE="$INSTALLER_DIR/mcc-install-$STAMP.log"
WORK_DIR="$(mktemp -d "$HOME/.mcc-install.XXXXXX")"
STEP_TOTAL=8
STEP_DONE=0
SPINNER_FRAMES=('⠋' '⠙' '⠹' '⠸' '⠼' '⠴' '⠦' '⠧' '⠇' '⠏')

log_plain() { printf '[%s] %s\n' "$(date '+%H:%M:%S')" "$*" >> "$LOG_FILE"; }
info() { printf '  %b•%b %s\n' "$C_CYAN" "$C_RESET" "$*"; log_plain "INFO: $*"; }
ok() { printf '  %b✔%b %s\n' "$C_GREEN" "$C_RESET" "$*"; log_plain "OK: $*"; }
warn() { printf '  %b!%b %s\n' "$C_YELLOW" "$C_RESET" "$*"; log_plain "WARN: $*"; }

restore_terminal() {
    if [[ "$TTY" -eq 1 ]]; then
        printf '\033[?25h'
    fi
}
cleanup() {
    restore_terminal
    [[ -n "${WORK_DIR:-}" && -d "$WORK_DIR" ]] && rm -rf "$WORK_DIR"
}
fail() {
    local message="$1"
    printf '\n  %b✖ ERROR:%b %s\n' "$C_RED" "$C_RESET" "$message" >&2
    log_plain "ERROR: $message"
    printf '  %bLog tersimpan:%b %s\n\n' "$C_YELLOW" "$C_RESET" "$LOG_FILE" >&2
    exit 1
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# ---------- UI ----------
print_header() {
    printf '\n'
    printf '  %b%s╔══════════════════════════════════════════════════════╗%s\n' "$C_MAGENTA" "$C_BOLD" "$C_RESET"
    printf '  %b%s║%s  %bMINECRAFT CONSOLE CLIENT%b  %bNATIVE TERMUX SETUP%b  %b%s║%s\n' \
        "$C_MAGENTA" "$C_BOLD" "$C_RESET" "$C_WHITE" "$C_RESET" "$C_CYAN" "$C_RESET" "$C_MAGENTA" "$C_BOLD" "$C_RESET"
    printf '  %b%s║%s             %bFULL COLOR INSTALLER%b                 %b%s║%s\n' \
        "$C_MAGENTA" "$C_BOLD" "$C_RESET" "$C_YELLOW" "$C_RESET" "$C_MAGENTA" "$C_BOLD" "$C_RESET"
    printf '  %b%s╚══════════════════════════════════════════════════════╝%s\n' "$C_MAGENTA" "$C_BOLD" "$C_RESET"
    printf '\n'
    printf '  %bTarget%b   %s\n' "$C_DIM" "$C_RESET" "$MCC_DIR"
    printf '  %bLog file%b %s\n\n' "$C_DIM" "$C_RESET" "$LOG_FILE"
    log_plain '===== MCC INSTALLER STARTED ====='
    log_plain "Installer directory: $INSTALLER_DIR"
    log_plain "MCC destination: $MCC_DIR"
}

draw_progress() {
    local percent=$(( STEP_DONE * 100 / STEP_TOTAL ))
    local width=30
    local filled=$(( percent * width / 100 ))
    local empty=$(( width - filled ))
    if [[ "$TTY" -eq 1 ]]; then
        printf '\r%b  PROGRESS %b[' "$C_BLUE" "$C_RESET"
        for ((i=0; i<filled; i++)); do printf '%b█%b' "$C_GREEN" "$C_RESET"; done
        for ((i=0; i<empty; i++)); do printf '%b░%b' "$C_GRAY" "$C_RESET"; done
        printf '] %b%3d%%%b  %d/%d' "$C_BOLD" "$percent" "$C_RESET" "$STEP_DONE" "$STEP_TOTAL"
        printf '\033[K'
    else
        printf '  Progress: %d%% (%d/%d)\n' "$percent" "$STEP_DONE" "$STEP_TOTAL"
    fi
}

step_heading() {
    local number=$((STEP_DONE + 1))
    printf '\n  %b┌─ STEP %02d/%02d ─────────────────────────────────────────%b\n' "$C_MAGENTA" "$number" "$STEP_TOTAL" "$C_RESET"
    printf '  %b│%b %b%s%b\n' "$C_MAGENTA" "$C_RESET" "$C_WHITE" "$1" "$C_RESET"
    printf '  %b└%b\n' "$C_MAGENTA" "$C_RESET"
    log_plain "STEP $number/$STEP_TOTAL: $1"
    draw_progress
    printf '\n'
}

# Run a command with a spinner while streaming every output line to screen and log.
run_step() {
    local title="$1"
    shift
    local fifo="$WORK_DIR/step-$((STEP_DONE + 1)).fifo"
    local pid rc=0 frame=0 line read_status

    step_heading "$title"
    rm -f "$fifo"
    mkfifo "$fifo"

    ( "$@" >"$fifo" 2>&1 ) &
    pid=$!
    exec 3<"$fifo"

    while :; do
        if IFS= read -r -t 0.12 line <&3; then
            if [[ "$TTY" -eq 1 ]]; then
                printf '\r\033[2K'
                printf '  %b│%b %b[LOG]%b %s\n' "$C_MAGENTA" "$C_RESET" "$C_GRAY" "$C_RESET" "$line"
            else
                printf '  [LOG] %s\n' "$line"
            fi
            printf '[%s] %s\n' "$(date '+%H:%M:%S')" "$line" >> "$LOG_FILE"
        else
            read_status=$?
            if [[ "$read_status" -eq 1 ]]; then
                break # FIFO reached EOF
            fi
            if kill -0 "$pid" 2>/dev/null; then
                if [[ "$TTY" -eq 1 ]]; then
                    printf '\r\033[2K  %b%s%b %s' "$C_CYAN" "${SPINNER_FRAMES[$frame]}" "$C_RESET" "$title"
                fi
                frame=$(( (frame + 1) % ${#SPINNER_FRAMES[@]} ))
            fi
        fi
    done

    exec 3<&-
    if wait "$pid"; then
        rc=0
    else
        rc=$?
    fi
    rm -f "$fifo"

    if [[ "$TTY" -eq 1 ]]; then printf '\r\033[2K'; fi
    if [[ "$rc" -ne 0 ]]; then
        printf '  %b✖ FAILED%b %s (exit %s)\n' "$C_RED" "$C_RESET" "$title" "$rc"
        log_plain "FAILED: $title (exit $rc)"
        return "$rc"
    fi

    STEP_DONE=$((STEP_DONE + 1))
    printf '  %b✔ DONE%b %s\n' "$C_GREEN" "$C_RESET" "$title"
    log_plain "DONE: $title"
    draw_progress
    printf '\n'
}

# ---------- Preflight ----------
print_header
[[ -n "${PREFIX:-}" ]] || fail 'Jalankan installer ini dari Termux, bukan Ubuntu/PC.'
command -v pkg >/dev/null 2>&1 || fail 'Perintah pkg tidak ditemukan.'
[[ ! -e "$MCC_DIR" ]] || fail "Folder tujuan sudah ada: $MCC_DIR. Backup/pindahkan dulu; installer tidak menghapus folder lama."

# ---------- 1/8: Refresh and upgrade ----------
run_step 'Memperbarui daftar paket dan meng-upgrade Termux' \
    bash -c 'pkg update -y && pkg upgrade -y' \
    || fail 'Update/upgrade Termux gagal. Periksa koneksi dan log.'

# ---------- 2/8: Dependencies ----------
run_step 'Meng-install .NET 10 SDK, Git, dan Python' \
    pkg install -y dotnet-sdk-10.0 git python \
    || fail 'Instalasi dependency gagal.'

command -v dotnet >/dev/null 2>&1 || fail '.NET SDK tidak ditemukan setelah instalasi.'
command -v git >/dev/null 2>&1 || fail 'Git tidak ditemukan setelah instalasi.'
command -v python >/dev/null 2>&1 || fail 'Python tidak ditemukan setelah instalasi.'
DOTNET_VERSION="$(dotnet --version)"
[[ "$DOTNET_VERSION" == 10.* ]] || fail "Diperlukan .NET SDK 10.x, tetapi terdeteksi: $DOTNET_VERSION"
ok "Dependency siap — .NET SDK $DOTNET_VERSION"

# ---------- 3/8: MCC source ----------
run_step 'Mengunduh source MCC resmi beserta submodules' \
    git clone --depth 1 --recurse-submodules "$MCC_REPO" "$MCC_DIR" \
    || fail 'Clone source MCC gagal. Periksa koneksi internet.'

# ---------- 4/8: User template ----------
TEMPLATE_CLONE="$WORK_DIR/template-repo"
run_step 'Mengunduh repository template dari GitHub' \
    git clone --depth 1 "$TEMPLATE_REPO" "$TEMPLATE_CLONE" \
    || fail 'Clone repository template gagal.'
TEMPLATE_DIR="$TEMPLATE_CLONE/$TEMPLATE_PATH"
[[ -d "$TEMPLATE_DIR" ]] || fail "Folder '$TEMPLATE_PATH' tidak ditemukan di repository template."

# ---------- 5/8: Validate and copy template ----------
step_heading 'Memeriksa dan memasang file template'
REQUIRED_FILES=(
    'MinecraftClient.ini'
    'login.txt'
    'fastdig.cs'
    'setup.sh'
    'start.sh'
)
for file in "${REQUIRED_FILES[@]}"; do
    [[ -f "$TEMPLATE_DIR/$file" ]] || fail "File template tidak ditemukan: $TEMPLATE_PATH/$file"
    printf '  %b✔%b ditemukan: %s\n' "$C_GREEN" "$C_RESET" "$file"
    log_plain "Template verified: $file"
done
cp -a "$TEMPLATE_DIR/." "$MCC_DIR/" || fail 'Gagal menyalin file template ke folder MCC.'
STEP_DONE=$((STEP_DONE + 1))
ok 'Semua file template berhasil dipasang.'
draw_progress
printf '\n'

# Check the user's config wiring; warnings do not silently rewrite their files.
INI_FILE="$MCC_DIR/MinecraftClient.ini"
LOGIN_FILE="$MCC_DIR/login.txt"
if ! grep -Eq 'Action[[:space:]]*=[[:space:]]*"script login\.txt"' "$INI_FILE"; then
    warn 'MinecraftClient.ini tidak memuat Action = "script login.txt". Cek ScriptScheduler.'
fi
if ! grep -Eiq 'send[[:space:]]+/login([[:space:]]|$)' "$LOGIN_FILE"; then
    warn "login.txt tidak menemukan perintah 'send /login ...'."
fi
if ! grep -Eiq 'send[[:space:]]+/move[[:space:]]+oneblock' "$LOGIN_FILE"; then
    warn "login.txt tidak menemukan perintah '/move oneblock'."
fi
if ! grep -Eiq 'script[[:space:]]+fastdig\.cs' "$LOGIN_FILE"; then
    warn 'login.txt tidak memanggil fastdig.cs.'
fi
if ! grep -Fq 'MCC.LoadBot(new FastDig())' "$MCC_DIR/fastdig.cs"; then
    warn 'fastdig.cs tidak berisi MCC.LoadBot(new FastDig()).'
fi

# ---------- 6/8: Build ----------
SOLUTION="$MCC_DIR/MinecraftClient.sln"
if [[ ! -f "$SOLUTION" ]]; then
    SOLUTION="$(find "$MCC_DIR" -maxdepth 4 -type f \( -name '*.sln' -o -name '*.slnx' \) -print -quit)"
fi
[[ -n "${SOLUTION:-}" && -f "$SOLUTION" ]] || fail 'File solution .sln/.slnx tidak ditemukan di source MCC.'
run_step 'Build Minecraft Console Client — Release / .NET 10' \
    dotnet build "$SOLUTION" --configuration Release \
    || fail 'Build MCC gagal. Detail error ada di log instalasi.'

# ---------- 7/8: Find build output and permissions ----------
step_heading 'Memverifikasi hasil build dan permission'
DLL_PATH="$(find "$MCC_DIR/MinecraftClient/bin/Release" -type f -name 'MinecraftClient.dll' -print -quit 2>/dev/null || true)"
[[ -n "$DLL_PATH" && -f "$DLL_PATH" ]] || fail 'MinecraftClient.dll tidak ditemukan di output build Release.'
printf '  %b✔%b DLL: %s\n' "$C_GREEN" "$C_RESET" "$DLL_PATH"
chmod +x "$MCC_DIR/setup.sh" "$MCC_DIR/start.sh" || fail 'Gagal mengatur permission setup.sh/start.sh.'
chmod 600 "$MCC_DIR/login.txt" "$MCC_DIR/MinecraftClient.ini" "$MCC_DIR/fastdig.cs" || fail 'Gagal mengatur permission file konfigurasi.'
STEP_DONE=$((STEP_DONE + 1))
ok 'Build output terdeteksi dan permission diatur.'
draw_progress
printf '\n'

# ---------- 8/8: Create launchers beside installer ----------
step_heading 'Membuat launcher di folder installer'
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
chmod 700 "$INSTALLER_DIR/setup.sh" "$INSTALLER_DIR/start.sh" || fail 'Gagal membuat launcher.'
STEP_DONE=$((STEP_DONE + 1))
ok "Launcher setup.sh dan start.sh tersedia di $INSTALLER_DIR"
draw_progress
printf '\n'

# ---------- Finish ----------
printf '\n  %b%s╔══════════════════════════════════════════════════════╗%s\n' "$C_GREEN" "$C_BOLD" "$C_RESET"
printf '  %b%s║%s             %bINSTALLATION COMPLETE%b                  %b%s║%s\n' \
    "$C_GREEN" "$C_BOLD" "$C_RESET" "$C_WHITE" "$C_RESET" "$C_GREEN" "$C_BOLD" "$C_RESET"
printf '  %b%s╚══════════════════════════════════════════════════════╝%s\n\n' "$C_GREEN" "$C_BOLD" "$C_RESET"

printf '  %bMCC folder%b  %s\n' "$C_DIM" "$C_RESET" "$MCC_DIR"
printf '  %bMCC DLL%b     %s\n' "$C_DIM" "$C_RESET" "$DLL_PATH"
printf '  %bLog file%b    %s\n' "$C_DIM" "$C_RESET" "$LOG_FILE"
printf '\n  %bQuick commands:%b\n' "$C_CYAN" "$C_RESET"
printf '    %b./start.sh%b  — jalankan MCC\n' "$C_GREEN" "$C_RESET"
printf '    %b./setup.sh%b  — atur username/password\n' "$C_GREEN" "$C_RESET"
printf '\n  %bCatatan:%b login.txt menyimpan password server sebagai teks biasa. Jangan bagikan file itu.\n' "$C_YELLOW" "$C_RESET"
log_plain '===== INSTALLATION COMPLETED SUCCESSFULLY ====='

if [[ -t 0 ]]; then
    printf '\n'
    read -r -p "  Jalankan setup akun sekarang? [Y/n] " ANSWER
    case "$ANSWER" in
        n|N|no|NO)
            info "Setup akun dilewati. Nanti jalankan: $INSTALLER_DIR/setup.sh"
            ;;
        *)
            info 'Menjalankan setup akun...'
            bash "$INSTALLER_DIR/setup.sh"
            chmod 600 "$MCC_DIR/login.txt" "$MCC_DIR/MinecraftClient.ini"
            ok 'Setup akun selesai.'
            ;;
    esac
fi

printf '\n  %bSelesai. Jalankan MCC dengan:%b\n  cd "%s" && ./start.sh\n\n' "$C_CYAN" "$C_RESET" "$INSTALLER_DIR"
