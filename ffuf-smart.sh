#!/bin/bash

# 颜色定义
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
MAGENTA='\033[0;35m'
CYAN='\033[0;36m'
WHITE='\033[1;37m'
NC='\033[0m' # No Color

# 边框和分隔线
SEPARATOR="================================================================"
DOUBLE_SEPARATOR="================================================================="
THIN_SEPARATOR="-----------------------------------------------------------------"

# 美化输出函数 - 这些函数会在子进程中重新定义
print_header() {
    echo -e "${CYAN}$SEPARATOR${NC}"
    echo -e "${WHITE}    FFUF 批量扫描工具 ${NC}"
    echo -e "${CYAN}$SEPARATOR${NC}"
    echo ""
}

print_section() {
    echo ""
    echo -e "${YELLOW}► $1${NC}"
    echo -e "${BLUE}$THIN_SEPARATOR${NC}"
}

print_subsection() {
    echo -e "${MAGENTA}  › $1${NC}"
}

print_info() {
    echo -e "${GREEN}[+]${NC} $1"
}

print_warning() {
    echo -e "${YELLOW}[!]${NC} $1"
}

print_error() {
    echo -e "${RED}[-]${NC} $1"
}

print_progress() {
    echo -e "${CYAN}[~]${NC} $1"
}

print_success() {
    echo -e "${GREEN}[✓]${NC} $1"
}

# 这个函数会被导出到子进程
print_result_func() {
    local status="$1"
    local length="$2"
    local url="$3"
    
    case "$status" in
        200) 
            echo -e "\033[0;32m[200]\033[0m (${length:0:6}) ${url}"
            ;;
        301|302|307|308)
            echo -e "\033[0;36m[$status]\033[0m (${length:0:6}) ${url}"
            ;;
        401|403)
            echo -e "\033[1;33m[$status]\033[0m (${length:0:6}) ${url}"
            ;;
        5??)
            echo -e "\033[0;31m[$status]\033[0m (${length:0:6}) ${url}"
            ;;
        *)
            echo -e "\033[1;37m[$status]\033[0m (${length:0:6}) ${url}"
            ;;
    esac
}

print_config_table() {
    echo -e "${WHITE}配置概览:${NC}"
    echo -e "${BLUE}$THIN_SEPARATOR${NC}"
    printf "${WHITE}%-20s${NC} %s\n" "目标文件:" "$TARGET_FILE"
    printf "${WHITE}%-20s${NC} %s\n" "字典文件:" "$WORDLIST_PATH"
    printf "${WHITE}%-20s${NC} %s\n" "输出文件:" "$FINAL_OUTPUT"
    printf "${WHITE}%-20s${NC} %s\n" "线程数:" "$FFUF_THREADS"
    printf "${WHITE}%-20s${NC} %s\n" "并发目标:" "$CONCURRENCY"
    printf "${WHITE}%-20s${NC} %s\n" "匹配状态码:" "$FFUF_MATCH_CODES"
    printf "${WHITE}%-20s${NC} %s\n" "过滤状态码:" "$FFUF_FILTER_CODES"
    if [ "$ENABLE_RECURSION" = "true" ]; then
        printf "${WHITE}%-20s${NC} ${GREEN}启用${NC} (深度: $RECURSION_DEPTH)\n" "递归扫描:"
    else
        printf "${WHITE}%-20s${NC} ${YELLOW}禁用${NC}\n" "递归扫描:"
    fi
    if [ "$ENABLE_EXTENSIONS" = "true" ]; then
        printf "${WHITE}%-20s${NC} ${GREEN}启用${NC} (扩展: $EXTENSIONS)\n" "扩展名扫描:"
    else
        printf "${WHITE}%-20s${NC} ${YELLOW}禁用${NC}\n" "扩展名扫描:"
    fi
    echo -e "${BLUE}$THIN_SEPARATOR${NC}"
    echo ""
}

print_status_table() {
    local current=$1
    local total=$2
    local phase=$3
    
    local percent=$((current * 100 / total))
    local progress_bar=""
    local bar_length=20
    local filled=$((percent * bar_length / 100))
    
    for ((i=0; i<bar_length; i++)); do
        if [ $i -lt $filled ]; then
            progress_bar="${progress_bar}${GREEN}█${NC}"
        else
            progress_bar="${progress_bar}${WHITE}░${NC}"
        fi
    done
    
    echo -e "${WHITE}[${phase}] 进度: ${current}/${total} ${NC}[${progress_bar}] ${percent}%"
}

print_summary() {
    echo ""
    echo -e "${CYAN}$SEPARATOR${NC}"
    echo -e "${WHITE}                    扫描完成总结                     ${NC}"
    echo -e "${CYAN}$SEPARATOR${NC}"
    
    if [ -f "$FINAL_OUTPUT" ] && [ -s "$FINAL_OUTPUT" ]; then
        total=$(wc -l < "$FINAL_OUTPUT" 2>/dev/null || echo 0)
        echo -e "${GREEN}发现有效结果:${NC} $total 个"
        
        echo -e "${WHITE}状态码分布:${NC}"
        echo -e "${BLUE}$THIN_SEPARATOR${NC}"
        
        # 使用更美观的状态码统计
        awk '{count[$1]++} END {
            for (code in count) {
                printf "  \033[1;37m%-6s\033[0m: \033[1;32m%6d\033[0m 个结果", code, count[code]
                # 添加简单条形图
                bar=""
                for(i=0; i<count[code]/5 && i<20; i++) bar=bar"█"
                printf "  %s\n", bar
            }
        }' "$FINAL_OUTPUT" 2>/dev/null | sort -k1,1n
        
        echo -e "${BLUE}$THIN_SEPARATOR${NC}"
        echo -e "${GREEN}结果已保存到:${NC} $FINAL_OUTPUT"
    else
        echo -e "${YELLOW}未发现有效结果${NC}"
    fi
    
    echo -e "${CYAN}$SEPARATOR${NC}"
}

print_header

# 默认值
TARGET_FILE=""
WORDLIST_PATH=""
OUTPUT_NAME=""
FFUF_THREADS=40
FFUF_RATE=0
FFUF_TIMEOUT=10
FFUF_HEADERS=""
FFUF_MATCH_CODES="200,302,405"
FFUF_FILTER_CODES="404,429,403"
ENABLE_RECURSION=false
RECURSION_DEPTH=1
ENABLE_EXTENSIONS=false
EXTENSIONS="php,html,txt"
CONCURRENCY=3

# 显示帮助信息
show_help() {
    echo -e "${WHITE}用法:${NC} $0 [选项]"
    echo ""
    echo -e "${CYAN}必需选项:${NC}"
    echo -e "  ${GREEN}-f, --file FILE${NC}        目标文件"
    echo -e "  ${GREEN}-w, --wordlist FILE${NC}    字典文件"
    echo -e "  ${GREEN}-o, --output NAME${NC}      输出文件名"
    echo ""
    echo -e "${YELLOW}可选选项:${NC}"
    echo -e "  -t, --threads NUM      线程数 (默认: $FFUF_THREADS)"
    echo -e "  -r, --rate NUM         请求速率限制 (默认: $FFUF_RATE, 0表示不限速)"
    echo -e "  -T, --timeout NUM      超时时间 (默认: ${FFUF_TIMEOUT}s)"
    echo -e "  -H, --headers STR      请求头，多个用分号隔开"
    echo -e "  -mc, --match-codes STR 匹配的状态码 (默认: $FFUF_MATCH_CODES)"
    echo -e "  -fc, --filter-codes STR 过滤的状态码 (默认: $FFUF_FILTER_CODES)"
    echo -e "  -e, --extensions STR   扩展名，用逗号隔开 (默认: $EXTENSIONS)"
    echo -e "  -E, --enable-ext       启用扩展名扫描"
    echo -e "  -R, --enable-recursion 启用递归扫描"
    echo -e "  -D, --recursion-depth NUM 递归深度 (默认: $RECURSION_DEPTH)"
    echo -e "  -c, --concurrency NUM  并发目标数 (默认: $CONCURRENCY)"
    echo -e "  -h, --help             显示此帮助信息"
    echo ""
    echo -e "${CYAN}示例:${NC}"
    echo -e "  ${WHITE}$0 -f targets.txt -w wordlist.txt -o scan_results${NC}"
    echo -e "  ${WHITE}$0 -f targets.txt -w wordlist.txt -o results -t 100${NC}"
    exit 0
}

# 解析命令行参数
while [[ $# -gt 0 ]]; do
    case $1 in
        -f|--file)
            TARGET_FILE="$2"
            shift 2
            ;;
        -w|--wordlist)
            WORDLIST_PATH="$2"
            shift 2
            ;;
        -o|--output)
            OUTPUT_NAME="$2"
            shift 2
            ;;
        -t|--threads)
            FFUF_THREADS="$2"
            shift 2
            ;;
        -r|--rate)
            FFUF_RATE="$2"
            shift 2
            ;;
        -T|--timeout)
            FFUF_TIMEOUT="$2"
            shift 2
            ;;
        -H|--headers)
            FFUF_HEADERS="$2"
            shift 2
            ;;
        -mc|--match-codes)
            FFUF_MATCH_CODES="$2"
            shift 2
            ;;
        -fc|--filter-codes)
            FFUF_FILTER_CODES="$2"
            shift 2
            ;;
        -e|--extensions)
            EXTENSIONS="$2"
            shift 2
            ;;
        -E|--enable-ext)
            ENABLE_EXTENSIONS=true
            shift
            ;;
        -R|--enable-recursion)
            ENABLE_RECURSION=true
            shift
            ;;
        -D|--recursion-depth)
            RECURSION_DEPTH="$2"
            shift 2
            ;;
        -c|--concurrency)
            CONCURRENCY="$2"
            shift 2
            ;;
        -h|--help)
            show_help
            ;;
        *)
            print_error "未知选项: $1"
            show_help
            ;;
    esac
done

# 依赖检查
print_section "依赖检查"
dependencies=("ffuf" "jq" "curl")
all_good=true

for dep in "${dependencies[@]}"; do
    if command -v "$dep" >/dev/null 2>&1; then
        print_info "$dep ........ ${GREEN}✓ 已安装${NC}"
    else
        print_error "$dep ........ ${RED}✗ 未安装${NC}"
        all_good=false
    fi
done

if [ "$all_good" = false ]; then
    print_error "请安装缺失的依赖后重试"
    exit 1
fi

print_success "所有依赖检查通过"

# 交互式输入（如果命令行参数未提供）
print_section "参数配置"

if [ -z "$TARGET_FILE" ]; then
    read -e -p "$(echo -e "${WHITE}目标文件:${NC} ")" TARGET_FILE
fi

[ ! -f "$TARGET_FILE" ] && print_error "文件不存在: $TARGET_FILE" && exit 1

if [ -z "$WORDLIST_PATH" ]; then
    read -e -p "$(echo -e "${WHITE}字典文件:${NC} ")" WORDLIST_PATH
fi

[ ! -f "$WORDLIST_PATH" ] && print_error "字典不存在: $WORDLIST_PATH" && exit 1

if [ -z "$OUTPUT_NAME" ]; then
    read -p "$(echo -e "${WHITE}输出文件名:${NC} ")" OUTPUT_NAME
fi

FINAL_OUTPUT="${OUTPUT_NAME}"

# 构建FFUF命令参数
FFUF_BASE_CMD="-ac -s -t $FFUF_THREADS -timeout $FFUF_TIMEOUT"

if [ "$FFUF_RATE" -gt 0 ]; then
    FFUF_BASE_CMD="$FFUF_BASE_CMD -rate $FFUF_RATE"
fi

if [ -n "$FFUF_HEADERS" ]; then
    IFS=';' read -ra HEADER_ARRAY <<< "$FFUF_HEADERS"
    for header in "${HEADER_ARRAY[@]}"; do
        FFUF_BASE_CMD="$FFUF_BASE_CMD -H '$header'"
    done
fi

if [ -n "$FFUF_MATCH_CODES" ]; then
    FFUF_BASE_CMD="$FFUF_BASE_CMD -mc $FFUF_MATCH_CODES"
fi

if [ "$ENABLE_RECURSION" = "true" ]; then
    FFUF_BASE_CMD="$FFUF_BASE_CMD -recursion -recursion-depth $RECURSION_DEPTH"
fi

if [ "$ENABLE_EXTENSIONS" = "true" ] && [ -n "$EXTENSIONS" ]; then
    FFUF_BASE_CMD="$FFUF_BASE_CMD -e $EXTENSIONS"
fi

print_config_table

# 初始化输出文件
> "$FINAL_OUTPUT"
tmp_dir=$(mktemp -d)

# 预处理目标列表
print_section "目标预处理"
clean_targets="$tmp_dir/targets.txt"
> "$clean_targets"
target_count=0

while IFS= read -r url; do
    url=$(echo "$url" | xargs)
    [ -z "$url" ] && continue
    
    if [[ ! "$url" =~ ^https?:// ]]; then
        url="http://$url"
    fi
    
    url="${url%/}"
    echo "$url" >> "$clean_targets"
    target_count=$((target_count + 1))
done < "$TARGET_FILE"

print_info "发现 ${WHITE}$target_count${NC} 个有效目标"

# 修复的基线校准函数
calibrate_target() {
    local url="$1"
    local tmp_dir="$2"
    
    echo -e "\033[0;36m  [校准]\033[0m $url" >&2
    
    random_paths=(
        "/$(openssl rand -hex 8)-$(date +%s)"
        "/$(openssl rand -hex 6)/test"
        "/api/v$(shuf -i 1-9 -n 1)/nonexistent"
    )
    
    calibration_results=()
    for path in "${random_paths[@]}"; do
        response=$(timeout 10 curl -s -k -o /dev/null -w "%{http_code} %{size_download}" "${url}${path}" 2>/dev/null || echo "000 0")
        calibration_results+=("$response")
        sleep 0.5
    done
    
    calibration_file="$tmp_dir/calibration_$(echo "$url" | md5sum | cut -d' ' -f1).txt"
    printf "%s\n" "${calibration_results[@]}" > "$calibration_file"
    
    printf "%s\n" "${calibration_results[@]}" | awk '
    {
        status = $1
        len = $2
        status_count[status]++
        total_length[status] += len
        count[status]++
    }
    END {
        if (NR == 0) {
            print "unknown 0"
            exit
        }
        max_count = 0
        common_status = "unknown"
        for (s in status_count) {
            if (status_count[s] > max_count) {
                max_count = status_count[s]
                common_status = s
            }
        }
        if (common_status == "200") {
            avg_length = total_length[common_status] / count[common_status]
            print common_status " " int(avg_length)
        } else {
            print common_status " 0"
        }
    }'
}

# 智能扫描函数 - 简化版，避免复杂函数
scan_with_baseline_simple() {
    local url="$1"
    local out="$2"
    local baseline_data="$3"
    
    baseline_status=$(echo "$baseline_data" | awk '{print $1}')
    baseline_length=$(echo "$baseline_data" | awk '{print $2}')
    
    FILTER_RULE=""
    if [ "$baseline_status" = "200" ] && [ "$baseline_length" -gt 0 ]; then
        tolerance=$(( baseline_length * 15 / 100 ))
        [ $tolerance -lt 100 ] && tolerance=100
        min_length=$(( baseline_length - tolerance ))
        [ $min_length -lt 0 ] && min_length=0
        max_length=$(( baseline_length + tolerance ))
        
        FILTER_RULE="-fs ${min_length}-${max_length}"
        echo -e "\033[0;32m  [扫描]\033[0m $url - \033[0;36m长度过滤\033[0m: ${min_length}-${max_length}" >&2
    elif [ "$baseline_status" != "unknown" ] && [ "$baseline_status" != "000" ]; then
        FILTER_RULE="-fc $baseline_status"
        echo -e "\033[0;32m  [扫描]\033[0m $url - \033[1;33m过滤状态码\033[0m: $baseline_status" >&2
    else
        FILTER_RULE="-fc $FFUF_FILTER_CODES"
        echo -e "\033[0;32m  [扫描]\033[0m $url - \033[1;37m默认过滤\033[0m" >&2
    fi
    
    CMD="ffuf -c -w '$WORDLIST_PATH_USE' -u '${url}/FUZZ' $FFUF_BASE_CMD $FILTER_RULE -o '$out' -of json"
    
    echo -e "\033[0;34m  [执行]\033[0m 开始扫描..." >&2
    eval $CMD > "$out.log" 2>&1 || true
}

# 简化版结果处理函数 - 直接内联颜色代码
process_results_simple() {
    local out="$1"
    local final_out="$2"
    
    if [ ! -f "$out" ] || [ ! -s "$out" ]; then
        return
    fi
    
    jq -r '.results[] | "\(.status) \(.length) \(.url)"' "$out" 2>/dev/null | while IFS= read -r line; do
        [ -z "$line" ] && continue
        
        status="${line%% *}"
        rest="${line#* }"
        length="${rest%% *}"
        url_line="${rest#* }"
        
        if [ "$status" = "000" ] || [ -z "$status" ]; then
            continue
        fi
        
        # 写入最终结果文件
        printf "%s\n" "$line" >> "$final_out"
        
        # 直接输出彩色结果，避免调用函数
        case "$status" in
            200) 
                echo -e "\033[0;32m[200]\033[0m (${length:0:6}) ${url_line}"
                ;;
            301|302|307|308)
                echo -e "\033[0;36m[$status]\033[0m (${length:0:6}) ${url_line}"
                ;;
            401|403)
                echo -e "\033[1;33m[$status]\033[0m (${length:0:6}) ${url_line}"
                ;;
            5??)
                echo -e "\033[0;31m[$status]\033[0m (${length:0:6}) ${url_line}"
                ;;
            *)
                echo -e "\033[1;37m[$status]\033[0m (${length:0:6}) ${url_line}"
                ;;
        esac
    done
}

# 主程序开始
print_section "基线校准阶段"
declare -A baseline_data
current=0

while IFS= read -r url; do
    current=$((current + 1))
    print_status_table $current $target_count "校准"
    result=$(calibrate_target "$url" "$tmp_dir")
    baseline_data["$url"]="$result"
    echo -e "  ${WHITE}→${NC} 基线: $result"
done < "$clean_targets"

print_success "基线校准完成"

# 阶段2: 批量扫描
print_section "批量扫描阶段"
echo -e "${WHITE}并发扫描:${NC} $CONCURRENCY 个目标并行"

# 导出变量 - 使用硬编码颜色代码，避免环境变量问题
export FINAL_OUT="$FINAL_OUTPUT"
export TMP_JSON_DIR="$tmp_dir"
export WORDLIST_PATH_USE="$WORDLIST_PATH"
export FFUF_BASE_CMD="$FFUF_BASE_CMD"
export FFUF_FILTER_CODES="$FFUF_FILTER_CODES"

# 准备基线数据文件
baseline_file="$tmp_dir/baseline_data.txt"
> "$baseline_file"
for url in "${!baseline_data[@]}"; do
    echo "$url|${baseline_data[$url]}" >> "$baseline_file"
done

export baseline_file

# 并发扫描函数 - 使用内联代码避免函数导出问题
scan_target_simple() {
    local url="$1"
    
    baseline_entry=$(grep -F "$url|" "$baseline_file" | head -1)
    if [ -z "$baseline_entry" ]; then
        echo -e "\033[1;33m  [警告]\033[0m 未找到 $url 的基线数据" >&2
        baseline_data="unknown 0"
    else
        baseline_data="${baseline_entry#*|}"
    fi
    
    out=$(mktemp -p "$TMP_JSON_DIR" job.XXXXXX.json)
    
    # 内联扫描逻辑
    local baseline_status=$(echo "$baseline_data" | awk '{print $1}')
    local baseline_length=$(echo "$baseline_data" | awk '{print $2}')
    
    local FILTER_RULE=""
    if [ "$baseline_status" = "200" ] && [ "$baseline_length" -gt 0 ]; then
        local tolerance=$(( baseline_length * 15 / 100 ))
        [ $tolerance -lt 100 ] && tolerance=100
        local min_length=$(( baseline_length - tolerance ))
        [ $min_length -lt 0 ] && min_length=0
        local max_length=$(( baseline_length + tolerance ))
        
        FILTER_RULE="-fs ${min_length}-${max_length}"
        echo -e "\033[0;32m  [扫描]\033[0m $url - \033[0;36m长度过滤\033[0m: ${min_length}-${max_length}" >&2
    elif [ "$baseline_status" != "unknown" ] && [ "$baseline_status" != "000" ]; then
        FILTER_RULE="-fc $baseline_status"
        echo -e "\033[0;32m  [扫描]\033[0m $url - \033[1;33m过滤状态码\033[0m: $baseline_status" >&2
    else
        FILTER_RULE="-fc $FFUF_FILTER_CODES"
        echo -e "\033[0;32m  [扫描]\033[0m $url - \033[1;37m默认过滤\033[0m" >&2
    fi
    
    local CMD="ffuf -c -w '$WORDLIST_PATH_USE' -u '${url}/FUZZ' $FFUF_BASE_CMD $FILTER_RULE -o '$out' -of json"
    
    echo -e "\033[0;34m  [执行]\033[0m 开始扫描..." >&2
    eval $CMD > "$out.log" 2>&1 || true
    
    # 内联结果处理逻辑
    if [ -f "$out" ] && [ -s "$out" ]; then
        jq -r '.results[] | "\(.status) \(.length) \(.url)"' "$out" 2>/dev/null | while IFS= read -r line; do
            [ -z "$line" ] && continue
            
            local status="${line%% *}"
            local rest="${line#* }"
            local length="${rest%% *}"
            local url_line="${rest#* }"
            
            if [ "$status" = "000" ] || [ -z "$status" ]; then
                continue
            fi
            
            # 写入最终结果文件
            printf "%s\n" "$line" >> "$FINAL_OUT"
            
            # 直接输出彩色结果
            case "$status" in
                200) 
                    echo -e "\033[0;32m[200]\033[0m (${length:0:6}) ${url_line}"
                    ;;
                301|302|307|308)
                    echo -e "\033[0;36m[$status]\033[0m (${length:0:6}) ${url_line}"
                    ;;
                401|403)
                    echo -e "\033[1;33m[$status]\033[0m (${length:0:6}) ${url_line}"
                    ;;
                5??)
                    echo -e "\033[0;31m[$status]\033[0m (${length:0:6}) ${url_line}"
                    ;;
                *)
                    echo -e "\033[1;37m[$status]\033[0m (${length:0:6}) ${url_line}"
                    ;;
            esac
        done
    fi
    
    echo -e "\033[0;32m  [完成]\033[0m $url" >&2
}

# 扫描实时输出
echo -e "${WHITE}实时扫描结果:${NC}"
echo -e "${BLUE}$THIN_SEPARATOR${NC}"

# 使用内联脚本代替函数导出
scan_script=$(cat <<'EOF'
#!/bin/bash
url="$1"
baseline_file="$2"
FINAL_OUT="$3"
TMP_JSON_DIR="$4"
WORDLIST_PATH_USE="$5"
FFUF_BASE_CMD="$6"
FFUF_FILTER_CODES="$7"

baseline_entry=$(grep -F "$url|" "$baseline_file" | head -1)
if [ -z "$baseline_entry" ]; then
    echo -e "\033[1;33m  [警告]\033[0m 未找到 $url 的基线数据" >&2
    baseline_data="unknown 0"
else
    baseline_data="${baseline_entry#*|}"
fi

out=$(mktemp -p "$TMP_JSON_DIR" job.XXXXXX.json)

# 内联扫描逻辑
baseline_status=$(echo "$baseline_data" | awk '{print $1}')
baseline_length=$(echo "$baseline_data" | awk '{print $2}')

FILTER_RULE=""
if [ "$baseline_status" = "200" ] && [ "$baseline_length" -gt 0 ]; then
    tolerance=$(( baseline_length * 15 / 100 ))
    [ $tolerance -lt 100 ] && tolerance=100
    min_length=$(( baseline_length - tolerance ))
    [ $min_length -lt 0 ] && min_length=0
    max_length=$(( baseline_length + tolerance ))
    
    FILTER_RULE="-fs ${min_length}-${max_length}"
    echo -e "\033[0;32m  [扫描]\033[0m $url - \033[0;36m长度过滤\033[0m: ${min_length}-${max_length}" >&2
elif [ "$baseline_status" != "unknown" ] && [ "$baseline_status" != "000" ]; then
    FILTER_RULE="-fc $baseline_status"
    echo -e "\033[0;32m  [扫描]\033[0m $url - \033[1;33m过滤状态码\033[0m: $baseline_status" >&2
else
    FILTER_RULE="-fc $FFUF_FILTER_CODES"
    echo -e "\033[0;32m  [扫描]\033[0m $url - \033[1;37m默认过滤\033[0m" >&2
fi

CMD="ffuf -c -w '$WORDLIST_PATH_USE' -u '${url}/FUZZ' $FFUF_BASE_CMD $FILTER_RULE -o '$out' -of json"

echo -e "\033[0;34m  [执行]\033[0m 开始扫描..." >&2
eval $CMD > "$out.log" 2>&1 || true

# 处理结果
if [ -f "$out" ] && [ -s "$out" ]; then
    jq -r '.results[] | "\(.status) \(.length) \(.url)"' "$out" 2>/dev/null | while IFS= read -r line; do
        [ -z "$line" ] && continue
        
        status="${line%% *}"
        rest="${line#* }"
        length="${rest%% *}"
        url_line="${rest#* }"
        
        if [ "$status" = "000" ] || [ -z "$status" ]; then
            continue
        fi
        
        printf "%s\n" "$line" >> "$FINAL_OUT"
        
        case "$status" in
            200) 
                echo -e "\033[0;32m[200]\033[0m (${length:0:6}) ${url_line}"
                ;;
            301|302|307|308)
                echo -e "\033[0;36m[$status]\033[0m (${length:0:6}) ${url_line}"
                ;;
            401|403)
                echo -e "\033[1;33m[$status]\033[0m (${length:0:6}) ${url_line}"
                ;;
            5??)
                echo -e "\033[0;31m[$status]\033[0m (${length:0:6}) ${url_line}"
                ;;
            *)
                echo -e "\033[1;37m[$status]\033[0m (${length:0:6}) ${url_line}"
                ;;
        esac
    done
fi

echo -e "\033[0;32m  [完成]\033[0m $url" >&2
EOF
)

# 将脚本保存到临时文件
scan_script_file="$tmp_dir/scan_script.sh"
echo "$scan_script" > "$scan_script_file"
chmod +x "$scan_script_file"

# 使用 xargs 并发执行
cat "$clean_targets" | xargs -P "$CONCURRENCY" -I {} bash "$scan_script_file" "{}" "$baseline_file" "$FINAL_OUTPUT" "$tmp_dir" "$WORDLIST_PATH" "$FFUF_BASE_CMD" "$FFUF_FILTER_CODES"

echo -e "${BLUE}$THIN_SEPARATOR${NC}"

# 结果整理和汇总
print_section "结果整理"

if [ -f "$FINAL_OUTPUT" ] && [ -s "$FINAL_OUTPUT" ]; then
    sort -u -k3 "$FINAL_OUTPUT" > "$tmp_dir/sorted.txt" 2>/dev/null
    mv "$tmp_dir/sorted.txt" "$FINAL_OUTPUT" 2>/dev/null
    
    print_summary
else
    print_warning "未发现有效结果"
fi

# 清理
rm -rf "$tmp_dir"
echo ""
print_success "临时文件已清理"
echo ""

# 最终完成提示
echo -e "${GREEN}$SEPARATOR${NC}"
echo -e "${WHITE}                    🎉 扫描全部完成！                    ${NC}"
echo -e "${GREEN}$SEPARATOR${NC}"