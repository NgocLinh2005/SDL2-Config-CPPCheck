#!/bin/bash
# ══════════════════════════════════════════════════════════════════════════════
# SDL2 Cppcheck Configuration Kit — Zero Config Runner
# Dùng: ./run_cppcheck.sh [thư_mục_source]
# Mặc định: phân tích thư mục hiện tại
# ══════════════════════════════════════════════════════════════════════════════

SOURCE_DIR="${1:-.}"
PROJECT_NAME="$(basename "$(realpath "$SOURCE_DIR")")"
OUTPUT_DIR="cppcheck-report"
RESULT_XML="$OUTPUT_DIR/result.xml"
RESULT_TXT="$OUTPUT_DIR/result.txt"

# ── Màu ───────────────────────────────────────────────────────────────────────
R='\033[0;31m' Y='\033[1;33m' G='\033[0;32m' C='\033[0;36m'
B='\033[1m' DIM='\033[2m' RESET='\033[0m'

# ── Hàm tiện ích ──────────────────────────────────────────────────────────────
log_ok()   { echo -e "  ${G}✓${RESET} $1"; }
log_info() { echo -e "  ${C}→${RESET} $1"; }
log_warn() { echo -e "  ${Y}⚠${RESET} $1"; }
log_err()  { echo -e "  ${R}✗${RESET} $1"; }
log_step() { echo -e "\n${B}[$1]${RESET} $2"; }

# ── Header ────────────────────────────────────────────────────────────────────
echo -e ""
echo -e "${B}╔══════════════════════════════════════════╗${RESET}"
echo -e "${B}║     SDL2 Cppcheck Configuration Kit     ║${RESET}"
echo -e "${B}╚══════════════════════════════════════════╝${RESET}"
echo -e "  ${DIM}Zero-config static analysis for SDL2 C++ projects${RESET}"

# ── Bước 1: Kiểm tra cppcheck ─────────────────────────────────────────────────
log_step "1/4" "Kiểm tra môi trường"

if ! command -v cppcheck &>/dev/null; then
    log_err "cppcheck chưa được cài."
    echo -e "       ${DIM}sudo apt install cppcheck${RESET}   (Ubuntu/Debian)"
    echo -e "       ${DIM}sudo pacman -S cppcheck${RESET}     (Arch)"
    echo -e "       ${DIM}brew install cppcheck${RESET}       (macOS)"
    exit 1
fi

CPPCHECK_VER=$(cppcheck --version 2>&1)
log_ok "$CPPCHECK_VER"

if [ ! -d "$SOURCE_DIR" ]; then
    log_err "Thư mục source không tìm thấy: $SOURCE_DIR"
    exit 1
fi
log_ok "Source: $(realpath "$SOURCE_DIR") (project: $PROJECT_NAME)"

# ── Bước 2: Auto-detect SDL2 include path ─────────────────────────────────────
log_step "2/4" "Tìm SDL2 include path..."

SDL2_PATHS=()

# Ưu tiên 1: pkg-config (chính xác nhất)
if command -v pkg-config &>/dev/null && pkg-config --exists sdl2 2>/dev/null; then
    PKG_PATH=$(pkg-config --variable=includedir sdl2)
    SDL2_PATHS+=("$PKG_PATH" "$PKG_PATH/SDL2")
    log_ok "pkg-config: $PKG_PATH"
fi

# Ưu tiên 2: dpkg (Debian/Ubuntu)
if command -v dpkg &>/dev/null; then
    DPKG_PATHS=$(dpkg -L libsdl2-dev 2>/dev/null | grep "include" | xargs -I{} dirname {} 2>/dev/null | sort -u)
    while IFS= read -r p; do
        [[ -n "$p" && -d "$p" ]] && SDL2_PATHS+=("$p")
    done <<< "$DPKG_PATHS"
fi

# Ưu tiên 3: find trực tiếp (fallback universal)
FOUND_SDL=$(find /usr /opt /home -name "SDL.h" 2>/dev/null | head -3)
while IFS= read -r f; do
    [[ -n "$f" ]] && SDL2_PATHS+=("$(dirname "$f")")
done <<< "$FOUND_SDL"

# Ưu tiên 4: đường dẫn phổ biến hardcode
COMMON_PATHS=(
    "/usr/include/SDL2"
    "/usr/local/include/SDL2"
    "/opt/homebrew/include/SDL2"
    "/usr/local/opt/sdl2/include/SDL2"
)
for p in "${COMMON_PATHS[@]}"; do
    [[ -d "$p" ]] && SDL2_PATHS+=("$p")
done

# Ưu tiên 5: vendor trong project
VENDOR_PATTERNS=("SDL2/include" "libs/SDL2/include" "third_party/SDL2/include" "external/SDL2/include" "include")
for pat in "${VENDOR_PATTERNS[@]}"; do
    p="$SOURCE_DIR/$pat"
    [[ -d "$p" ]] && SDL2_PATHS+=("$p")
done

# Deduplicate, chỉ giữ path tồn tại
declare -A SEEN
UNIQUE_PATHS=()
for p in "${SDL2_PATHS[@]}"; do
    rp=$(realpath "$p" 2>/dev/null)
    if [[ -n "$rp" && -d "$rp" && -z "${SEEN[$rp]:-}" ]]; then
        SEEN[$rp]=1
        UNIQUE_PATHS+=("$rp")
    fi
done

if [ ${#UNIQUE_PATHS[@]} -eq 0 ]; then
    log_warn "Không tìm thấy SDL2 include path — phân tích vẫn chạy nhưng có thể thiếu context"
    log_warn "Cài SDL2 dev: sudo apt install libsdl2-dev"
else
    for p in "${UNIQUE_PATHS[@]}"; do
        log_ok "Found: $p"
    done
fi

# Build -I flags
I_FLAGS=""
for p in "${UNIQUE_PATHS[@]}"; do
    I_FLAGS="$I_FLAGS -I\"$p\""
done
# Luôn thêm thư mục source và include/ nếu có
I_FLAGS="$I_FLAGS -I\"$(realpath "$SOURCE_DIR")\""
[[ -d "$SOURCE_DIR/include" ]] && I_FLAGS="$I_FLAGS -I\"$(realpath "$SOURCE_DIR/include")\""

# ── Bước 3: Chạy cppcheck ─────────────────────────────────────────────────────
log_step "3/4" "Đang phân tích..."

mkdir -p "$OUTPUT_DIR"

# Detect platform
PLATFORM="unix64"
[[ "$(uname)" == "Darwin" ]] && PLATFORM="macos"

# Lệnh cppcheck hoàn chỉnh
CPPCHECK_CMD="cppcheck \
  --enable=all \
  --std=c++17 \
  --platform=$PLATFORM \
  $I_FLAGS \
  --suppress=missingIncludeSystem \
  --suppress=unmatchedSuppression \
  --suppress=unusedStructMember \
  --xml --xml-version=2 \
  \"$SOURCE_DIR\""

# In lệnh để người dùng thấy (transparent)
echo -e "\n  ${DIM}Lệnh thực thi:${RESET}"
echo -e "  ${DIM}$(echo "$CPPCHECK_CMD" | tr -s ' ')${RESET}\n"

# Chạy
eval "$CPPCHECK_CMD" 2>"$RESULT_XML"

# Xuất text song song (không có --xml)
CPPCHECK_TXT_CMD="cppcheck \
  --enable=all \
  --std=c++17 \
  --platform=$PLATFORM \
  $I_FLAGS \
  --suppress=missingIncludeSystem \
  --suppress=unmatchedSuppression \
  --suppress=unusedStructMember \
  \"$SOURCE_DIR\""
eval "$CPPCHECK_TXT_CMD" 2>"$RESULT_TXT"

log_ok "Phân tích hoàn tất → $RESULT_TXT"

# ── Bước 4: Tổng hợp & báo cáo ───────────────────────────────────────────────
log_step "4/4" "Tổng hợp kết quả"

count_sev() { grep -c "severity=\"$1\"" "$RESULT_XML" 2>/dev/null || echo 0; }

N_ERR=$(count_sev "error")
N_WRN=$(count_sev "warning")
N_STY=$(count_sev "style")
N_PRF=$(count_sev "performance")
N_INF=$(count_sev "information")
N_TOT=$((N_ERR + N_WRN + N_STY + N_PRF + N_INF))

echo ""
echo -e "  ┌───────────────────────────────┐"
echo -e "  │  Kết quả — $PROJECT_NAME"
printf  "  ├───────────────────────────────┤\n"
printf  "  │  error       %s${R}%d${RESET}\n" "$([ "$N_ERR" -gt 0 ] && echo '' || echo '')" "$N_ERR"
printf  "  │  warning     ${Y}%d${RESET}\n" "$N_WRN"
printf  "  │  style       ${C}%d${RESET}\n" "$N_STY"
printf  "  │  performance ${G}%d${RESET}\n" "$N_PRF"
printf  "  │  information %d\n" "$N_INF"
echo -e "  ├───────────────────────────────┤"
printf  "  │  TOTAL       ${B}%d${RESET}\n" "$N_TOT"
echo -e "  └───────────────────────────────┘"

# Highlight error nếu có
if [ "$N_ERR" -gt 0 ]; then
    echo ""
    log_err "${R}${B}$N_ERR error cần xem xét ngay:${RESET}"
    grep "severity=\"error\"" "$RESULT_XML" \
        | grep -oP 'file="\K[^"]+' \
        | paste - <(grep "severity=\"error\"" "$RESULT_XML" | grep -oP 'line="\K[^"]+') \
        | awk '{print "       → " $1 ":" $2}' \
        | head -10
fi

# Sinh HTML report nếu có cppcheck-htmlreport
echo ""
if command -v cppcheck-htmlreport &>/dev/null; then
    cppcheck-htmlreport \
        --file="$RESULT_XML" \
        --report-dir="$OUTPUT_DIR/html" \
        --title="$PROJECT_NAME — Cppcheck Report" \
        --source-dir="$SOURCE_DIR" 2>/dev/null
    log_ok "HTML report: $OUTPUT_DIR/html/index.html"
    xdg-open "$OUTPUT_DIR/html/index.html" 2>/dev/null &
else
    log_warn "cppcheck-htmlreport không có — chỉ xuất text/xml"
    log_info "Cài thêm: sudo apt install cppcheck  (bản mới kèm htmlreport)"
fi

echo ""
log_ok "Text : $RESULT_TXT"
log_ok "XML  : $RESULT_XML"
echo ""
