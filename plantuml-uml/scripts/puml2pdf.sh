#!/bin/bash
# puml2pdf.sh - 将 .puml 文件转换为单页 PDF
# 用法:
#   ./puml2pdf.sh [file.puml ...]       转换指定文件
#   ./puml2pdf.sh                        转换当前目录所有 .puml
#
# PDF 输出规则:
#   - 若输入文件在 puml/ 子目录下，PDF 输出到同级 pdf/ 目录
#   - 否则 PDF 输出到输入文件同目录

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PLANTUML_JAR="$SCRIPT_DIR/plantuml.jar"
PLANTUML_VERSION="${PLANTUML_VERSION:-1.2026.5}"
PLANTUML_URL="https://github.com/plantuml/plantuml/releases/download/v${PLANTUML_VERSION}/plantuml-${PLANTUML_VERSION}.jar"

# ============================================================
# 自动下载 plantuml.jar（首次运行）
# ============================================================
if [ ! -f "$PLANTUML_JAR" ]; then
    echo "📦 首次运行，正在下载 plantuml.jar v${PLANTUML_VERSION}..."
    if command -v curl &>/dev/null; then
        curl -fSL --progress-bar -o "$PLANTUML_JAR" "$PLANTUML_URL"
    elif command -v wget &>/dev/null; then
        wget -q --show-progress -O "$PLANTUML_JAR" "$PLANTUML_URL"
    else
        echo "❌ 错误: 需要 curl 或 wget 来下载 plantuml.jar，请手动下载到:"
        echo "   $PLANTUML_JAR"
        echo "   下载地址: $PLANTUML_URL"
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

# ============================================================
# 根据输入路径计算 PDF 输出路径（返回绝对路径）
# ============================================================
get_output_path() {
    local input="$1"
    local input_abs dir base
    input_abs="$(abs_path "$input")"
    dir="$(dirname "$input_abs")"
    base="$(basename "${input_abs%.puml}.pdf")"

    # 若输入在 puml/ 目录下，输出到同级 pdf/ 目录
    if [ "$(basename "$dir")" = "puml" ]; then
        local pdf_dir
        pdf_dir="$(dirname "$dir")/pdf"
        mkdir -p "$pdf_dir"
        echo "$pdf_dir/$base"
    else
        echo "$dir/$base"
    fi
}

# ============================================================
# 转换单个文件
# ============================================================
convert_one() {
    local input="$1"
    local input_abs output output_dir input_name
    input_abs="$(abs_path "$input")"
    output=$(get_output_path "$input")
    output_dir="$(dirname "$output")"
    input_name="$(basename "${input_abs%.puml}")"

    echo "📄 处理: $input"

    # 确保输出目录存在
    mkdir -p "$output_dir"

    # plantuml.jar 渲染 PDF
    local stderr
    stderr=$(java \
        -DPLANTUML_LIMIT_SIZE=8192 \
        -jar "$PLANTUML_JAR" \
        -tpdf \
        -charset UTF-8 \
        -output "$output_dir" \
        "$input_abs" \
        2>&1 1>/dev/null)
    local rc=$?

    # 检查 PDF 是否生成在预期位置
    if [ $rc -eq 0 ] && [ -f "$output" ]; then
        echo "   ✅ 成功 -> $output"
        return 0
    elif [ $rc -eq 0 ]; then
        # PlantUML 可能把 PDF 生成在输入文件同目录（-output 被忽略时）
        # 或文件名不完全匹配（特殊字符处理），尝试找到并移动
        local unexpected
        unexpected="$(dirname "$input_abs")/$(basename "${input_abs%.puml}.pdf")"
        if [ -f "$unexpected" ] && [ "$(abs_path "$unexpected")" != "$(abs_path "$output")" ]; then
            mv "$unexpected" "$output"
            echo "   ✅ 成功 -> $output"
            return 0
        fi
        local latest_pdf
        latest_pdf=$(find "$(dirname "$input_abs")" "$output_dir" \
            -maxdepth 1 -name "${input_name}*.pdf" 2>/dev/null | head -1)
        if [ -n "$latest_pdf" ] && [ "$(abs_path "$latest_pdf")" != "$(abs_path "$output")" ]; then
            mv "$latest_pdf" "$output"
            echo "   ✅ 成功 -> $output"
            return 0
        fi
        echo "   ❌ PDF 未生成: $input"
        [ -n "$stderr" ] && echo "   📝 错误详情: $stderr"
        return 1
    else
        echo "   ❌ 渲染失败: $input"
        [ -n "$stderr" ] && echo "   📝 错误详情: $stderr"
        return 1
    fi
}

# ============================================================
# 收集待处理文件
# ============================================================
files=()
if [ $# -eq 0 ]; then
    for f in *.puml; do
        [ -f "$f" ] && files+=("$f")
    done
else
    for f in "$@"; do
        if [ -f "$f" ]; then
            files+=("$f")
        else
            echo "⚠️  跳过不存在的文件: $f"
        fi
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
