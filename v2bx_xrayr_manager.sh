#!/usr/bin/env bash

set -euo pipefail

V2BX_INSTALL_URL="https://raw.githubusercontent.com/sakz/V2bX-script/master/install.sh"
XRAYR_INSTALL_URL="https://raw.githubusercontent.com/sakz/wyx2685-XrayR-scripts/master/install.sh"

V2BX_CONFIGS=(
  # "配置名称|https://example.com/private-v2bx.zip"
)

XRAYR_CONFIGS=(
  # "配置名称|https://example.com/private-xrayr.zip"
)

if [ -t 1 ]; then
  C_RESET="\033[0m"
  C_RED="\033[31m"
  C_GREEN="\033[32m"
  C_YELLOW="\033[33m"
  C_BLUE="\033[34m"
  C_CYAN="\033[36m"
  C_BOLD="\033[1m"
else
  C_RESET=""
  C_RED=""
  C_GREEN=""
  C_YELLOW=""
  C_BLUE=""
  C_CYAN=""
  C_BOLD=""
fi

info() {
  printf "${C_CYAN}==>${C_RESET} %s\n" "$1"
}

ok() {
  printf "${C_GREEN}OK:${C_RESET} %s\n" "$1"
}

warn() {
  printf "${C_YELLOW}WARN:${C_RESET} %s\n" "$1"
}

die() {
  printf "${C_RED}ERROR:${C_RESET} %s\n" "$1" >&2
  exit 1
}

usage() {
  cat <<EOF
${C_BOLD}V2bX / XrayR 管理脚本${C_RESET}

用法:
  bash v2bx_xrayr_manager.sh
  bash v2bx_xrayr_manager.sh v2bx [config_zip_url]
  bash v2bx_xrayr_manager.sh xrayr [config_zip_url]
  bash v2bx_xrayr_manager.sh update-v2bx [config_zip_url]
  bash v2bx_xrayr_manager.sh update-xrayr [config_zip_url]
  bash v2bx_xrayr_manager.sh status [v2bx|xrayr]
  bash v2bx_xrayr_manager.sh backup-v2bx
  bash v2bx_xrayr_manager.sh backup-xrayr
  bash v2bx_xrayr_manager.sh fix-xrayr
  bash v2bx_xrayr_manager.sh help

环境变量:
  V2BX_CONFIG_URL          V2bX 配置 ZIP 链接
  XRAYR_CONFIG_URL         XrayR 配置 ZIP 链接

说明:
  v2bx / xrayr             安装或更新程序，然后覆盖配置目录并重启服务
                           交互菜单里配置链接留空则只升级程序，不覆盖配置
                           交互菜单安装时会提示输入版本号，留空则安装最新版
                           版本号可带 v 或不带 v，不带时会自动补 v
                           升级前会备份程序目录，上游下载失败时自动回滚并重启服务
  update-v2bx/update-xrayr 只覆盖配置目录并重启服务
  status                  默认输出 V2bX 和 XrayR 两个服务状态
  backup-v2bx/backup-xrayr 打包对应配置目录并上传到临时存储
  backup 依赖自定义命令 tmp（上传方式），打包成 /etc/v.zip / /etc/x.zip
  fix-xrayr               修复旧版 XrayR 菜单脚本里失效的仓库地址
                           菜单选「更新 XrayR」报 404: command not found 时使用
EOF
}

require_root() {
  [ "$(id -u)" -eq 0 ] || die "请使用 root 用户运行这个操作"
}

require_cmd() {
  command -v "$1" >/dev/null 2>&1 || die "缺少命令: $1"
}

service_name() {
  case "$1" in
    v2bx) printf "V2bX" ;;
    xrayr) printf "XrayR" ;;
    *) die "未知类型: $1" ;;
  esac
}

config_dir() {
  case "$1" in
    v2bx) printf "/etc/V2bX" ;;
    xrayr) printf "/etc/XrayR" ;;
    *) die "未知类型: $1" ;;
  esac
}

program_dir() {
  case "$1" in
    v2bx) printf "/usr/local/V2bX" ;;
    xrayr) printf "/usr/local/XrayR" ;;
    *) die "未知类型: $1" ;;
  esac
}

install_url() {
  case "$1" in
    v2bx) printf "%s" "$V2BX_INSTALL_URL" ;;
    xrayr) printf "%s" "$XRAYR_INSTALL_URL" ;;
    *) die "未知类型: $1" ;;
  esac
}

default_config_url() {
  local item env_url

  case "$1" in
    v2bx)
      env_url="${V2BX_CONFIG_URL:-}"
      [ -n "$env_url" ] && printf "%s" "$env_url" && return
      [ "${#V2BX_CONFIGS[@]}" -gt 0 ] || return
      item="${V2BX_CONFIGS[0]}"
      ;;
    xrayr)
      env_url="${XRAYR_CONFIG_URL:-}"
      [ -n "$env_url" ] && printf "%s" "$env_url" && return
      [ "${#XRAYR_CONFIGS[@]}" -gt 0 ] || return
      item="${XRAYR_CONFIGS[0]}"
      ;;
    *) die "未知类型: $1" ;;
  esac

  printf "%s" "${item#*|}"
}

print_title() {
  printf "\n${C_BOLD}${C_BLUE}%s${C_RESET}\n" "$1"
}

normalize_version() {
  local version="$1"

  if [ -z "$version" ]; then
    return
  fi

  case "$version" in
    v*|V*) printf "v%s" "${version:1}" ;;
    *) printf "v%s" "$version" ;;
  esac
}

prompt_version() {
  local kind="$1"
  local version

  printf "请输入 %s 版本号（留空安装最新版，可带 v 或不带 v）: " "$(service_name "$kind")" >&2
  read -r version
  normalize_version "$version"
}

config_count() {
  case "$1" in
    v2bx) printf "%s" "${#V2BX_CONFIGS[@]}" ;;
    xrayr) printf "%s" "${#XRAYR_CONFIGS[@]}" ;;
    *) die "未知类型: $1" ;;
  esac
}

config_item() {
  local kind="$1"
  local index="$2"

  case "$kind" in
    v2bx) printf "%s" "${V2BX_CONFIGS[$index]}" ;;
    xrayr) printf "%s" "${XRAYR_CONFIGS[$index]}" ;;
    *) die "未知类型: $kind" ;;
  esac
}

choose_config_url() {
  local kind="$1"
  local count choice item name url i env_url env_name

  print_title "请选择配置" >&2
  count="$(config_count "$kind")"
  case "$kind" in
    v2bx)
      env_url="${V2BX_CONFIG_URL:-}"
      env_name="V2BX_CONFIG_URL"
      ;;
    xrayr)
      env_url="${XRAYR_CONFIG_URL:-}"
      env_name="XRAYR_CONFIG_URL"
      ;;
    *) die "未知类型: $kind" ;;
  esac

  if [ -n "$env_url" ]; then
    printf "  1) 使用环境变量 %s\n" "$env_name" >&2
    i=0
    while [ "$i" -lt "$count" ]; do
      item="$(config_item "$kind" "$i")"
      name="${item%%|*}"
      printf "  %s) %s\n" "$((i + 2))" "$name" >&2
      i="$((i + 1))"
    done
    printf "  %s) 手动输入配置 ZIP 链接\n" "$((count + 2))" >&2
    printf "\n" >&2

    read -r -p "请输入选项 [默认 1]: " choice
    choice="${choice:-1}"

    if [ "$choice" -eq 1 ] 2>/dev/null; then
      printf "%s" "$env_url"
      return
    fi

    if [ "$choice" -ge 2 ] 2>/dev/null && [ "$choice" -le "$((count + 1))" ]; then
      item="$(config_item "$kind" "$((choice - 2))")"
      url="${item#*|}"
      printf "%s" "$url"
      return
    fi

    if [ "$choice" -eq "$((count + 2))" ] 2>/dev/null; then
      read -r -p "请输入 ${kind} 配置 ZIP 链接: " url
      [ -n "$url" ] || die "配置链接不能为空"
      printf "%s" "$url"
      return
    fi

    die "无效选项: $choice"
  fi

  i=0
  while [ "$i" -lt "$count" ]; do
    item="$(config_item "$kind" "$i")"
    name="${item%%|*}"
    printf "  %s) %s\n" "$((i + 1))" "$name" >&2
    i="$((i + 1))"
  done
  printf "  %s) 手动输入配置 ZIP 链接\n" "$((count + 1))" >&2
  printf "\n" >&2

  read -r -p "请输入选项 [默认 1]: " choice
  choice="${choice:-1}"

  if [ "$choice" -ge 1 ] 2>/dev/null && [ "$choice" -le "$count" ]; then
    item="$(config_item "$kind" "$((choice - 1))")"
    url="${item#*|}"
    printf "%s" "$url"
    return
  fi

  if [ "$choice" -eq "$((count + 1))" ] 2>/dev/null; then
    read -r -p "请输入 ${kind} 配置 ZIP 链接: " url
    [ -n "$url" ] || die "配置链接不能为空"
    printf "%s" "$url"
    return
  fi

  die "无效选项: $choice"
}

resolve_config_url() {
  local kind="$1"
  local given="${2:-}"
  local url

  if [ -n "$given" ]; then
    printf "%s" "$given"
    return
  fi

  url="$(default_config_url "$kind")"
  if [ -n "$url" ]; then
    printf "%s" "$url"
    return
  fi

  if [ -t 0 ]; then
    read -r -p "请输入 ${kind} 配置 ZIP 链接: " url
    [ -n "$url" ] || die "配置链接不能为空"
    printf "%s" "$url"
    return
  fi

  die "未提供配置链接。请传入 URL，或设置 V2BX_CONFIG_URL / XRAYR_CONFIG_URL"
}

safe_remove_config_dir() {
  local dir="$1"

  case "$dir" in
    /etc/V2bX|/etc/XrayR)
      rm -rf "$dir"
      ;;
    *)
      die "拒绝删除非固定配置目录: $dir"
      ;;
  esac
}

download_file() {
  local url="$1"
  local output="$2"

  if command -v curl >/dev/null 2>&1; then
    curl -fLk -o "$output" "$url"
    return $?
  fi

  if command -v wget >/dev/null 2>&1; then
    wget --no-check-certificate -O "$output" "$url"
    return $?
  fi

  die "缺少下载命令: curl 或 wget"
}

patch_install_script() {
  local script_path="$1"

  # 去掉上游脚本里 wget 的静默参数，让下载进度条可见
  sed -i "s/wget -q -N/wget -N/g" "$script_path"
}

patch_xrayr_menu() {
  local menu="/usr/bin/XrayR"

  [ -f "$menu" ] || return 1
  grep -q "leaderen/wyx2685-XrayR-release" "$menu" 2>/dev/null || return 1

  # 旧版菜单脚本写死了已删除的仓库地址，升级时 curl 拿回 404 页面被 bash 当脚本执行
  info "修复 XrayR 菜单脚本中失效的仓库地址"
  sed -i "s#leaderen/wyx2685-XrayR-release#sakz/wyx2685-XrayR-scripts#g" "$menu"
  ok "已修复: $menu"
}

fix_xrayr() {
  require_root

  [ -f /usr/bin/XrayR ] || die "未找到 /usr/bin/XrayR，请先安装 XrayR"

  if patch_xrayr_menu; then
    ok "修复完成，现在可以在 XrayR 菜单里执行更新"
  else
    ok "XrayR 菜单脚本无失效地址，无需修复"
  fi
}

backup_program_dir() {
  local kind="$1"
  local dir backup

  dir="$(program_dir "$kind")"
  [ -d "$dir" ] || return 0

  require_cmd tar
  backup="$(mktemp "/tmp/${kind}_program_backup.XXXXXX")"
  tar -czf "$backup" -C "$(dirname "$dir")" "$(basename "$dir")" || die "备份 $(service_name "$kind") 程序目录失败"

  printf "%s" "$backup"
}

restore_program_dir() {
  local kind="$1"
  local backup="$2"
  local dir

  [ -f "$backup" ] || return 1

  dir="$(program_dir "$kind")"
  rm -rf "$dir"
  tar -xzf "$backup" -C "$(dirname "$dir")" || die "恢复 $(service_name "$kind") 程序目录失败，备份保留在: $backup"
  rm -f "$backup"
  ok "$(service_name "$kind") 程序目录已恢复"
}

install_panel_script() {
  local kind="$1"
  local version="${2:-}"
  local url script_path backup="" rc=0

  url="$(install_url "$kind")"
  script_path="/tmp/${kind}_install.sh"

  info "下载 $(service_name "$kind") 安装脚本"
  download_file "$url" "$script_path"

  patch_install_script "$script_path"

  # 上游安装脚本会先删除程序目录再下载，网络失败会导致服务不可用，先留一份可回滚的备份
  backup="$(backup_program_dir "$kind")"
  if [ -n "$backup" ]; then
    info "已备份现有 $(service_name "$kind") 程序目录"
  fi

  if [ -n "$version" ]; then
    info "运行 $(service_name "$kind") 安装脚本，安装指定版本 ${version}（需从 GitHub 下载程序包，网络慢时可能需要几分钟，请留意下方进度条）"
    bash "$script_path" "$version" || rc=$?
  else
    info "运行 $(service_name "$kind") 安装脚本，安装最新版（需从 GitHub 下载程序包，网络慢时可能需要几分钟，请留意下方进度条）"
    bash "$script_path" || rc=$?
  fi

  if [ "$rc" -ne 0 ]; then
    if [ -n "$backup" ]; then
      warn "安装失败（退出码 ${rc}），恢复升级前的程序并重启服务"
      restore_program_dir "$kind" "$backup"
      restart_service "$kind" || true
    fi
    die "安装失败，请检查网络后重试"
  fi

  if [ -n "$backup" ]; then
    rm -f "$backup"
  fi

  if [ "$kind" = "xrayr" ]; then
    patch_xrayr_menu || true
  fi
}

apply_config() {
  local kind="$1"
  local url="$2"
  local dir tmp_dir zip_path extract_dir source_dir bundled_dir entry_count first_entry

  require_root
  require_cmd unzip

  dir="$(config_dir "$kind")"
  tmp_dir="$(mktemp -d)"
  zip_path="${tmp_dir}/config.zip"
  extract_dir="${tmp_dir}/extracted"

  info "下载 $(service_name "$kind") 配置: $url"
  download_file "$url" "$zip_path"

  info "解压配置到临时目录"
  mkdir -p "$extract_dir"
  unzip -q "$zip_path" -d "$extract_dir"

  source_dir="$extract_dir"
  bundled_dir="${extract_dir}/$(service_name "$kind")"
  if [ -d "$bundled_dir" ]; then
    source_dir="$bundled_dir"
  else
    entry_count="$(find "$extract_dir" -mindepth 1 -maxdepth 1 ! -name "__MACOSX" | wc -l | tr -d " ")"
    first_entry="$(find "$extract_dir" -mindepth 1 -maxdepth 1 ! -name "__MACOSX" -print -quit)"
  fi
  if [ "$source_dir" = "$extract_dir" ] && [ "${entry_count:-0}" -eq 1 ] && [ -d "${first_entry:-}" ]; then
    source_dir="$first_entry"
  fi

  info "删除旧配置目录: $dir"
  safe_remove_config_dir "$dir"

  info "写入新配置到: $dir"
  mkdir -p "$dir"
  cp -a "${source_dir}/." "$dir/"

  rm -rf "$tmp_dir"
  ok "$(service_name "$kind") 配置已覆盖"
}

restart_service() {
  local kind="$1"
  local service

  service="$(service_name "$kind")"
  if ! command -v systemctl >/dev/null 2>&1; then
    warn "找不到 systemctl，已跳过重启 ${service}"
    return
  fi

  info "重启服务: $service"
  systemctl restart "$service"
  ok "服务已重启: $service"
}

backup_config() {
  local kind="$1"
  local dir zip_path

  require_root
  require_cmd zip
  require_cmd tmp

  case "$kind" in
    v2bx)
      dir="/etc/V2bX"
      zip_path="/etc/v.zip"
      ;;
    xrayr)
      dir="/etc/XrayR"
      zip_path="/etc/x.zip"
      ;;
    *) die "未知类型: $kind" ;;
  esac

  [ -d "$dir" ] || die "配置目录不存在: $dir"

  info "打包 $(service_name "$kind") 配置"
  rm -f "$zip_path"
  ( cd /etc && zip -r "$zip_path" "$(basename "$dir")" ) || die "打包失败: ${zip_path}"

  info "上传 $(service_name "$kind") 配置备份"
  tmp "$zip_path" || die "上传失败: $zip_path"
  ok "$(service_name "$kind") 配置已备份并上传: $zip_path"
}

run_install_or_update() {
  local kind="$1"
  local config_url="$2"
  local version="${3:-}"

  require_root
  install_panel_script "$kind" "$version"
  if [ -n "$config_url" ]; then
    apply_config "$kind" "$config_url"
  else
    ok "未提供配置链接，跳过配置覆盖，只更新程序"
  fi
  restart_service "$kind"
  show_status "$kind"
}

run_config_update() {
  local kind="$1"
  local config_url="$2"

  require_root
  apply_config "$kind" "$config_url"
  restart_service "$kind"
  show_status "$kind"
}

show_one_status() {
  local kind="$1"
  local service

  service="$(service_name "$kind")"
  print_title "[$service]"

  if ! command -v systemctl >/dev/null 2>&1; then
    warn "找不到 systemctl，无法读取服务状态"
    return
  fi

  if systemctl is-active --quiet "$service"; then
    printf "service: %s\nstatus: ${C_GREEN}active/running${C_RESET}\n" "$service"
    return
  fi

  if systemctl list-unit-files "$service.service" >/dev/null 2>&1; then
    printf "service: %s\nstatus: ${C_RED}%s${C_RESET}\n" "$service" "$(systemctl is-active "$service" 2>/dev/null || true)"
    return
  fi

  printf "service: %s\nstatus: ${C_YELLOW}not-found${C_RESET}\n" "$service"
}

show_status() {
  local target="${1:-all}"

  case "$target" in
    all|"")
      show_one_status v2bx
      show_one_status xrayr
      ;;
    v2bx|xrayr)
      show_one_status "$target"
      ;;
    *)
      die "status 只支持: v2bx 或 xrayr"
      ;;
  esac
}

interactive_menu() {
  local choice url version

  print_title "V2bX / XrayR 管理脚本"
  printf "  1) 安装/更新 V2bX\n"
  printf "  2) 安装/更新 XrayR\n"
  printf "  3) 只更新 V2bX 配置\n"
  printf "  4) 只更新 XrayR 配置\n"
  printf "  5) 查看服务状态\n"
  printf "  6) 备份并上传 V2bX 配置\n"
  printf "  7) 备份并上传 XrayR 配置\n"
  printf "\n"

  read -r -p "请输入选项: " choice

  case "$choice" in
    1)
      read -r -p "请输入 V2bX 配置 ZIP 链接（留空则只升级程序，不覆盖配置）: " url
      version="$(prompt_version v2bx)"
      run_install_or_update v2bx "$url" "$version"
      ;;
    2)
      read -r -p "请输入 XrayR 配置 ZIP 链接（留空则只升级程序，不覆盖配置）: " url
      version="$(prompt_version xrayr)"
      run_install_or_update xrayr "$url" "$version"
      ;;
    3)
      url="$(choose_config_url v2bx)"
      run_config_update v2bx "$url"
      ;;
    4)
      url="$(choose_config_url xrayr)"
      run_config_update xrayr "$url"
      ;;
    5)
      show_status all
      ;;
    6)
      backup_config v2bx
      ;;
    7)
      backup_config xrayr
      ;;
    *)
      die "无效选项: $choice"
      ;;
  esac
}

main() {
  local cmd="${1:-}"
  local url

  case "$cmd" in
    "")
      interactive_menu
      ;;
    help|--help|-h)
      usage
      ;;
    v2bx|xrayr)
      url="$(resolve_config_url "$cmd" "${2:-}")"
      run_install_or_update "$cmd" "$url"
      ;;
    update-v2bx)
      url="$(resolve_config_url v2bx "${2:-}")"
      run_config_update v2bx "$url"
      ;;
    update-xrayr)
      url="$(resolve_config_url xrayr "${2:-}")"
      run_config_update xrayr "$url"
      ;;
    status)
      show_status "${2:-all}"
      ;;
    backup-v2bx)
      backup_config v2bx
      ;;
    backup-xrayr)
      backup_config xrayr
      ;;
    fix-xrayr)
      fix_xrayr
      ;;
    *)
      usage
      die "未知命令: $cmd"
      ;;
  esac
}

main "$@"
