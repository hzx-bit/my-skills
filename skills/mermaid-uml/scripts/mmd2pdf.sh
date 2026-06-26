#!/bin/bash
# mmd2pdf.sh - 智能将 .mmd 文件转换为单页 PDF
# 用法:
#   ./mmd2pdf.sh [file.mmd ...]             转换指定文件
#   ./mmd2pdf.sh -o <输出目录> [file.mmd ...] 指定 PDF 输出目录
#   ./mmd2pdf.sh                             转换当前目录所有 .mmd
#
# PDF 输出规则:
#   - 若指定了 -o，PDF 直接输出到指定目录
#   - 若输入文件在 mmd/ 子目录下，PDF 输出到同级 pdf/ 目录
#   - 否则 PDF 输出到输入文件同目录

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PUPPETEER_CONFIG="$SCRIPT_DIR/puppeteer-config.json"

# 自动检测可用的中文字体
detect_cn_font() {
    local py=""
    for c in python3 python; do
        if command -v "$c" &>/dev/null && "$c" -c "print('ok')" 2>/dev/null | grep -q ok; then
            py="$c"; break
        fi
    done
    if [ -n "$py" ]; then
        local found
        found=$("$py" -c "
import sys, os

priority_fonts = [
    'Microsoft YaHei', 'SimSun', 'Noto Sans CJK SC', 'Noto Sans SC',
    'WenQuanYi Micro Hei', 'WenQuanYi Zen Hei',
    'PingFang SC', 'Heiti SC', 'STHeiti', 'DengXian', 'FangSong'
]

win_font_map = {
    'msyh.ttc': 'Microsoft YaHei', 'msyhbd.ttc': 'Microsoft YaHei',
    'msyhl.ttc': 'Microsoft YaHei',
    'simsun.ttc': 'SimSun', 'simsunbd.ttc': 'SimSun',
    'deng.ttf': 'DengXian', 'dengb.ttf': 'DengXian',
    'simfang.ttf': 'FangSong',
    'notosanssc-vf.ttf': 'Noto Sans SC',
    'NotoSansSC-VF.ttf': 'Noto Sans SC',
    'Noto Sans SC (TrueType).otf': 'Noto Sans SC',
}

font_dirs = []
if sys.platform == 'win32':
    font_dirs = [os.environ.get('WINDIR', r'C:\Windows') + r'\Fonts']
elif sys.platform == 'darwin':
    font_dirs = ['/System/Library/Fonts', os.path.expanduser('~/Library/Fonts')]
else:
    font_dirs = ['/usr/share/fonts', '/usr/local/share/fonts', os.path.expanduser('~/.fonts')]

available_files = set()
for d in font_dirs:
    if os.path.isdir(d):
        for root, dirs, files in os.walk(d):
            for f in files:
                available_files.add(f)

available_families = set()
for f in available_files:
    f_lower = f.lower()
    if sys.platform == 'win32' and f in win_font_map:
        available_families.add(win_font_map[f])
    for font in priority_fonts:
        font_key = font.lower().replace(' ', '')
        f_key = f_lower.rsplit('.', 1)[0].replace(' ', '').replace('-', '').replace('_', '')
        if font_key in f_key:
            available_families.add(font)

for font in priority_fonts:
    if font in available_families:
        print(font)
        sys.exit(0)
sys.exit(1)
" 2>/dev/null)
        if [ -n "$found" ]; then
            echo "$found"
            return 0
        fi
    fi
    case "$(uname -s)" in
        Darwin) echo "PingFang SC" ;;
        Linux)  echo "Noto Sans CJK SC" ;;
        *)      echo "Microsoft YaHei" ;;
    esac
}
CN_FONT="${MERMAID_CN_FONT:-$(detect_cn_font)}"

# Auto-detect Python command (python3 or python)
PYTHON=""
for cmd in python3 python; do
    if command -v "$cmd" &>/dev/null && "$cmd" -c "print('ok')" 2>/dev/null | grep -q ok; then
        PYTHON="$cmd"
        break
    fi
done
if [ -z "$PYTHON" ]; then
    echo "Error: No working Python found (tried python3, python)"
    exit 1
fi
SCALE=2
BASE_WIDTH=1600
BASE_HEIGHT=900
STEP=800
MAX_WIDTH=8192

# 用 Python 检测 PDF 页数（无需额外依赖）
get_pdf_pages() {
    "$PYTHON" -c "
import sys, re
with open(sys.argv[1], 'rb') as f:
    data = f.read()
pages = len(re.findall(rb'/Type\s*/Page[^s]', data))
print(max(pages, 1))
" "$1" 2>/dev/null || echo "1"
}

# 根据输入路径计算 PDF 输出路径
#   - 若指定了 OUTPUT_DIR (-o)，直接输出到该目录
#   - 若输入文件在 mmd/ 子目录下，PDF 输出到同级 pdf/ 目录
#   - 否则 PDF 输出到输入文件同目录
OUTPUT_DIR=""

get_output_path() {
    local input="$1"
    local dir base
    dir="$(dirname "$input")"
    base="$(basename "${input%.mmd}.pdf")"

    if [ -n "$OUTPUT_DIR" ]; then
        mkdir -p "$OUTPUT_DIR"
        echo "$OUTPUT_DIR/$base"
    elif [[ "$(basename "$dir")" == "mmd" ]]; then
        local pdf_dir
        pdf_dir="$(dirname "$dir")/pdf"
        mkdir -p "$pdf_dir"
        echo "$pdf_dir/$base"
    else
        echo "$dir/$base"
    fi
}

convert_one() {
    local input="$1"
    local output
    output=$(get_output_path "$input")
    local width=$BASE_WIDTH
    local height=$BASE_HEIGHT

    echo "📄 处理: $input"

    while true; do
        # 动态生成 puppeteer config（宽屏视口，减少竖向空白）
        local tmp_config="/tmp/mmd_puppeteer_$$.json"
        cat > "$tmp_config" <<EOF
{
  "viewport": { "width": $width, "height": $height },
  "args": ["--disable-gpu"]
}
EOF
        # 动态生成 mermaid config（含中文字体）
        local tmp_mermaid_config="/tmp/mmd_mermaid_$$.json"
        cat > "$tmp_mermaid_config" <<EOF
{
  "theme": "default",
  "themeVariables": {
    "fontFamily": "${CN_FONT}, PingFang SC, Noto Sans CJK SC, SimSun, Microsoft YaHei, sans-serif"
  }
}
EOF

        local mmdc_stderr
        mmdc_stderr=$(mmdc -i "$input" -o "$output" -b transparent \
                --scale "$SCALE" --pdfFit \
                -p "$tmp_config" -c "$tmp_mermaid_config" \
                2>&1 1>/dev/null)
        local mmdc_rc=$?
        if [ $mmdc_rc -eq 0 ]; then
            local pages
            pages=$(get_pdf_pages "$output")
            rm -f "$tmp_config" "$tmp_mermaid_config"

            if [ "$pages" -le 1 ]; then
                echo "   ✅ 成功 (${width}x${height}, ${pages}页) -> $output"
                return 0
            else
                echo "   ⚠️  ${pages}页，扩大画布重试..."
            fi
        else
            rm -f "$tmp_config" "$tmp_mermaid_config"
            echo "   ⚠️  渲染失败，扩大画布重试..."
            [ -n "$mmdc_stderr" ] && echo "   📝 错误详情: $mmdc_stderr"
        fi

        width=$((width + STEP))
        height=$((height + STEP * BASE_HEIGHT / BASE_WIDTH))
        if [ "$width" -gt "$MAX_WIDTH" ]; then
            echo "   ❌ 已达最大尺寸 ${MAX_WIDTH}px，停止: $input"
            return 1
        fi
    done
}

# 收集待处理文件（支持 -o/--output 指定输出目录）
files=()
while [[ $# -gt 0 ]]; do
    case "$1" in
        -o|--output)
            if [ -z "${2:-}" ] || [[ "$2" == -* ]]; then
                echo "❌ 错误: -o/--output 需要指定目录路径"
                exit 1
            fi
            OUTPUT_DIR="$2"
            shift 2
            ;;
        -*)
            echo "❌ 错误: 未知选项 $1"
            echo "用法: $0 [-o <输出目录>] [file.mmd ...]"
            exit 1
            ;;
        *)
            files+=("$1")
            shift
            ;;
    esac
done

if [ ${#files[@]} -eq 0 ]; then
    for f in *.mmd; do
        [ -f "$f" ] && files+=("$f")
    done
fi

if [ ${#files[@]} -eq 0 ]; then
    echo "未找到 .mmd 文件"
    exit 1
fi

echo "🔄 共 ${#files[@]} 个文件待转换"
echo ""

success=0
fail=0
for f in "${files[@]}"; do
    if convert_one "$f"; then
        success=$((success + 1))
    else
        fail=$((fail + 1))
    fi
done

echo ""
echo "🏁 完成: ✅ ${success} 成功, ❌ ${fail} 失败"