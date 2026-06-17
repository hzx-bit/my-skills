#!/bin/bash
# puml2pdf.sh - 将 .puml 文件转换为单页 PDF
# 用法:
#   ./puml2pdf.sh [file.puml ...]             转换指定文件
#   ./puml2pdf.sh -o <输出目录> [file.puml ...] 指定 PDF 输出目录
#   ./puml2pdf.sh                               转换当前目录所有 .puml
#
# PDF 输出规则:
#   - 若指定了 -o，PDF 直接输出到指定目录
#   - 若输入文件在 puml/ 子目录下，PDF 输出到同级 pdf/ 目录
#   - 否则 PDF 输出到输入文件同目录

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PLANTUML_JAR="$SCRIPT_DIR/plantuml.jar"
PLANTUML_VERSION="${PLANTUML_VERSION:-1.2026.5}"

# 下载源列表（优先国内镜像）
# Maven 坐标: net.sourceforge.plantuml:plantuml:${PLANTUML_VERSION}
PLANTUML_MIRRORS=(
    "https://maven.aliyun.com/repository/central/net/sourceforge/plantuml/plantuml/${PLANTUML_VERSION}/plantuml-${PLANTUML_VERSION}.jar"
    "https://mirrors.huaweicloud.com/repository/maven/net/sourceforge/plantuml/plantuml/${PLANTUML_VERSION}/plantuml-${PLANTUML_VERSION}.jar"
    "https://github.com/plantuml/plantuml/releases/download/v${PLANTUML_VERSION}/plantuml-${PLANTUML_VERSION}.jar"
)

# 自动检测可用的中文字体
detect_cn_font() {
    # 自行检测可用的 Python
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

# 优先字体列表（按顺序）
priority_fonts = [
    'Microsoft YaHei', 'SimSun', 'Noto Sans CJK SC', 'Noto Sans SC',
    'WenQuanYi Micro Hei', 'WenQuanYi Zen Hei',
    'PingFang SC', 'Heiti SC', 'STHeiti', 'DengXian', 'FangSong'
]

# Windows 字体文件名到字体家族的映射
win_font_map = {
    'msyh.ttc': 'Microsoft YaHei', 'msyhbd.ttc': 'Microsoft YaHei',
    'msyhl.ttc': 'Microsoft YaHei',
    'simsun.ttc': 'SimSun', 'simsunbd.ttc': 'SimSun',
    'deng.ttf': 'DengXian', 'dengb.ttf': 'DengXian',
    'simfang.ttf': 'FangSong',
    'notosanssc-vf.ttf': 'Noto Sans SC',
    'notoserifsc-vf.ttf': 'Noto Serif SC',
    'NotoSansSC-VF.ttf': 'Noto Sans SC',
    'NotoSerifSC-VF.ttf': 'Noto Serif SC',
    'Noto Sans SC (TrueType).otf': 'Noto Sans SC',
    'PingFang.ttc': 'PingFang SC',
    'Heiti.ttc': 'Heiti SC',
    'STHeiti.ttc': 'STHeiti', 'STHeiti Light.ttc': 'STHeiti',
}

# 收集字体目录
font_dirs = []
if sys.platform == 'win32':
    font_dirs = [os.environ.get('WINDIR', r'C:\Windows') + r'\Fonts']
elif sys.platform == 'darwin':
    font_dirs = ['/System/Library/Fonts', os.path.expanduser('~/Library/Fonts')]
else:
    font_dirs = ['/usr/share/fonts', '/usr/local/share/fonts', os.path.expanduser('~/.fonts')]

# 收集所有可用字体文件
available_files = set()
for d in font_dirs:
    if os.path.isdir(d):
        for root, dirs, files in os.walk(d):
            for f in files:
                available_files.add(f)

# 从可用文件推导出字体家族
available_families = set()
for f in available_files:
    f_lower = f.lower()
    # 先查 Windows 映射表
    if sys.platform == 'win32' and f in win_font_map:
        available_families.add(win_font_map[f])
    # 通用匹配：文件名通常包含字体家族名
    for font in priority_fonts:
        font_key = font.lower().replace(' ', '')
        f_key = f_lower.rsplit('.', 1)[0].replace(' ', '').replace('-', '').replace('_', '')
        if font_key in f_key:
            available_families.add(font)

# 按优先级返回第一个可用字体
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
    # 按平台回退
    case "$(uname -s)" in
        Darwin) echo "PingFang SC" ;;
        Linux)  echo "Noto Sans CJK SC" ;;
        *)      echo "Microsoft YaHei" ;;
    esac
}
# CN_FONT 在下方的环境检查之后设置

# ============================================================
# 自动下载 plantuml.jar（首次运行，优先国内镜像）
# ============================================================
if [ ! -f "$PLANTUML_JAR" ]; then
    echo "📦 首次运行，正在下载 plantuml.jar v${PLANTUML_VERSION}..."
    echo "   将依次尝试 ${#PLANTUML_MIRRORS[@]} 个镜像源..."
    DOWNLOAD_OK=false
    for i in "${!PLANTUML_MIRRORS[@]}"; do
        url="${PLANTUML_MIRRORS[$i]}"
        mirror_num=$((i + 1))
        echo "   [${mirror_num}/${#PLANTUML_MIRRORS[@]}] 尝试: ${url%%/*}//${url#*//}"
        if command -v curl &>/dev/null; then
            if curl -fSL --connect-timeout 10 --max-time 300 --progress-bar -o "$PLANTUML_JAR" "$url" 2>/dev/null; then
                # 验证下载的文件是有效的 jar（检查文件大小 > 1MB）
                if [ -f "$PLANTUML_JAR" ] && [ "$(stat -f%z "$PLANTUML_JAR" 2>/dev/null || stat -c%s "$PLANTUML_JAR" 2>/dev/null || echo 0)" -gt 1048576 ]; then
                    DOWNLOAD_OK=true
                    break
                else
                    echo "   ⚠️  下载文件过小，可能不完整，尝试下一个源..."
                    rm -f "$PLANTUML_JAR"
                fi
            fi
        elif command -v wget &>/dev/null; then
            if wget -q --timeout=10 --show-progress -O "$PLANTUML_JAR" "$url" 2>/dev/null; then
                if [ -f "$PLANTUML_JAR" ] && [ "$(stat -f%z "$PLANTUML_JAR" 2>/dev/null || stat -c%s "$PLANTUML_JAR" 2>/dev/null || echo 0)" -gt 1048576 ]; then
                    DOWNLOAD_OK=true
                    break
                else
                    echo "   ⚠️  下载文件过小，可能不完整，尝试下一个源..."
                    rm -f "$PLANTUML_JAR"
                fi
            fi
        fi
    done
    if [ "$DOWNLOAD_OK" = false ]; then
        if ! command -v curl &>/dev/null && ! command -v wget &>/dev/null; then
            echo "❌ 错误: 需要 curl 或 wget 来下载 plantuml.jar"
        else
            echo "❌ 错误: 所有镜像源均下载失败，请手动下载 plantuml.jar 到:"
        fi
        echo "   $PLANTUML_JAR"
        echo "   阿里云 Maven: ${PLANTUML_MIRRORS[0]}"
        echo "   GitHub Releases: ${PLANTUML_MIRRORS[2]}"
        exit 1
    fi
    echo "✅ 下载完成: $PLANTUML_JAR"
fi

# ============================================================
# 环境检查
# ============================================================
if ! command -v java &>/dev/null; then
    echo "❌ 错误: 需要 Java 8+ 来运行 plantuml.jar"
    echo "   安装方法: https://adoptium.net / brew install openjdk / apt install default-jre"
    exit 1
fi

JAVA_VERSION=$(java -version 2>&1 | head -1 | grep -oE '[0-9]+\.[0-9]+' | head -1 || echo "0")
JAVA_MAJOR=$(echo "$JAVA_VERSION" | cut -d. -f1)
if [ "${JAVA_MAJOR:-0}" -lt 8 ] 2>/dev/null; then
    echo "⚠️  警告: Java 版本过低 (${JAVA_VERSION})，建议 Java 8+"
fi

# Auto-detect Python command (python3 or python)
PYTHON=""
for cmd in python3 python; do
    if command -v "$cmd" &>/dev/null && "$cmd" -c "print('ok')" 2>/dev/null | grep -q ok; then
        PYTHON="$cmd"
        break
    fi
done
if [ -z "$PYTHON" ]; then
    echo "❌ 错误: 未找到可用的 Python (需要 python3 或 python)"
    exit 1
fi

# 检查 cairosvg（Python 依赖，用于 SVG 转 PDF）
if ! "$PYTHON" -c "import cairosvg" 2>/dev/null; then
    echo "⚠️  cairosvg 未安装，正在安装..."
    pip install cairosvg 2>/dev/null || "$PYTHON" -m pip install cairosvg 2>/dev/null || {
        echo "❌ cairosvg 安装失败，请手动安装: pip install cairosvg"
        exit 1
    }
    echo "✅ cairosvg 安装完成"
fi

# 获取系统临时目录（确保 Java 可访问）
get_tmp_dir() {
    if [ -n "${TMPDIR:-}" ] && [ -d "$TMPDIR" ]; then
        echo "$TMPDIR"
    elif [ -n "${TEMP:-}" ] && [ -d "$TEMP" ]; then
        echo "$TEMP"
    elif [ -n "${TMP:-}" ] && [ -d "$TMP" ]; then
        echo "$TMP"
    elif [ -d /tmp ]; then
        echo /tmp
    else
        echo "${TMPDIR:-/tmp}"
    fi
}
TMP_DIR="$(get_tmp_dir)"

# 检测可用的中文字体
CN_FONT="${PLANTUML_CN_FONT:-$(detect_cn_font)}"

# ============================================================
# 获取绝对路径（兼容相对路径）
# ============================================================
abs_path() {
    local p="$1"
    if [ -d "$p" ]; then
        (cd "$p" && pwd)
    else
        (cd "$(dirname "$p")" 2>/dev/null && echo "$(pwd)/$(basename "$p")") || echo "$p"
    fi
}

# 将 Git Bash 路径 (/c/xxx) 转换为 Windows 可识别路径 (C:/xxx)
to_win_path() {
    local p="$1"
    # 检查是否在类 Unix 环境（MSYS2/Git Bash/Cygwin）
    if [[ "$p" =~ ^/([a-zA-Z])/ ]]; then
        # /c/Users/... -> C:/Users/...
        local drive="${BASH_REMATCH[1]}"
        echo "${drive^^}:/${p#/*/}"
    else
        echo "$p"
    fi
}

# ============================================================
# 根据输入路径计算 PDF 输出路径（返回绝对路径）
#   - 若指定了 OUTPUT_DIR (-o)，直接输出到该目录
#   - 若父目录名为 puml，输出到同级 pdf/ 目录
#   - 否则 PDF 输出到输入文件同目录
# ============================================================
OUTPUT_DIR=""

get_output_path() {
    local input="$1"
    local input_abs dir base
    input_abs="$(abs_path "$input")"
    dir="$(dirname "$input_abs")"
    base="$(basename "${input_abs%.puml}.pdf")"

    if [ -n "$OUTPUT_DIR" ]; then
        mkdir -p "$OUTPUT_DIR"
        echo "$OUTPUT_DIR/$base"
    elif [ "$(basename "$dir")" = "puml" ]; then
        local pdf_dir
        pdf_dir="$(dirname "$dir")/pdf"
        mkdir -p "$pdf_dir"
        echo "$pdf_dir/$base"
    else
        echo "$dir/$base"
    fi
}

# ============================================================
# 转换单个文件: .puml → SVG → PDF
# 使用 SVG 中间格式，避免 PlantUML PDF 渲染的 CJK 字体 bug
# ============================================================
convert_one() {
    local input="$1"
    local input_abs output output_dir input_name
    input_abs="$(abs_path "$input")"
    output="$(get_output_path "$input")"
    output_dir="$(dirname "$output")"
    output_dir_abs="$(abs_path "$output_dir")"
    input_name="$(basename "${input_abs%.puml}")"

    echo "📄 处理: $input"

    # 确保输出目录存在
    mkdir -p "$output_dir"

    # 若 .puml 文件未声明 defaultFontName，自动注入中文字体
    local render_input="$input_abs"
    local tmp_puml=""
    if ! grep -qi 'skinparam defaultFontName' "$input_abs" 2>/dev/null; then
        # 临时文件放在输出目录，确保 Java 可访问
        tmp_puml="$output_dir_abs/${input_name}.puml"
        local puml_win
        puml_win="$(to_win_path "$tmp_puml")"
        cat "$input_abs" > "$tmp_puml"
        # 在 @startuml 之后插入字体声明
        "$PYTHON" -c "
lines = open('$puml_win', 'r', encoding='utf-8').readlines()
out = []
inserted = False
for line in lines:
    out.append(line)
    if not inserted and line.strip().startswith('@startuml'):
        out.append('skinparam defaultFontName \"$CN_FONT\"\n')
        inserted = True
open('$puml_win', 'w', encoding='utf-8').writelines(out)
" 2>/dev/null || true
        render_input="$tmp_puml"
    fi

    # 步骤1: PlantUML 生成 SVG（SVG 渲染路径无 CJK bug）
    local tmp_svg="$output_dir_abs/${input_name}.svg"
    local stderr
    stderr=$(java \
        -Djava.awt.headless=true \
        -DPLANTUML_LIMIT_SIZE=8192 \
        -jar "$PLANTUML_JAR" \
        -tsvg \
        -charset UTF-8 \
        -output "$output_dir_abs" \
        "$render_input" \
        2>&1 1>/dev/null)
    local rc=$?

    # 清理临时 puml 文件
    [ -n "$tmp_puml" ] && rm -f "$tmp_puml"

    # 检查 SVG 是否生成
    if [ $rc -ne 0 ] || [ ! -f "$tmp_svg" ]; then
        # 尝试在输入文件同目录查找 SVG
        local alt_svg
        alt_svg="$(dirname "$input_abs")/${input_name}.svg"
        if [ -f "$alt_svg" ]; then
            tmp_svg="$alt_svg"
        else
            echo "   ❌ SVG 生成失败: $input"
            [ -n "$stderr" ] && echo "   📝 错误详情: $(echo "$stderr" | head -3)"
            return 1
        fi
    fi

    # 步骤2: cairosvg 将 SVG 转为 PDF（正确嵌入中文字体）
    # 将路径转为 Windows 格式（Python 无法直接使用 Git Bash 的 /c/xxx 路径）
    local svg_win pdf_win
    svg_win="$(to_win_path "$tmp_svg")"
    pdf_win="$(to_win_path "$output")"
    local svg2pdf_err
    svg2pdf_err=$("$PYTHON" -c "
import cairosvg
with open('$svg_win', 'rb') as f:
    cairosvg.svg2pdf(bytestring=f.read(), write_to='$pdf_win')
print('OK')
" 2>&1)
    local svg2pdf_rc=$?

    # 清理临时 SVG
    rm -f "$tmp_svg"

    if [ $svg2pdf_rc -eq 0 ] && [ -f "$output" ]; then
        echo "   ✅ 成功 -> $output"
        return 0
    else
        echo "   ❌ SVG→PDF 转换失败: $input"
        [ -n "$svg2pdf_err" ] && [ "$svg2pdf_err" != "OK" ] && echo "   📝 错误详情: $svg2pdf_err"
        return 1
    fi
}

# ============================================================
# 收集待处理文件（支持 -o/--output 指定输出目录）
# ============================================================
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
            echo "用法: $0 [-o <输出目录>] [file.puml ...]"
            exit 1
            ;;
        *)
            if [ -f "$1" ]; then
                files+=("$1")
            else
                echo "⚠️  跳过不存在的文件: $1"
            fi
            shift
            ;;
    esac
done

if [ ${#files[@]} -eq 0 ]; then
    for f in *.puml; do
        [ -f "$f" ] && files+=("$f")
    done
fi

if [ ${#files[@]} -eq 0 ]; then
    echo "未找到 .puml 文件"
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

if [ "$fail" -gt 0 ]; then
    exit 1
fi
