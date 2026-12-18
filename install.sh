#!/bin/bash
export PATH=/usr/local/sbin:/usr/local/bin:/sbin:/bin:/usr/sbin:/usr/bin

baseUrl=https://raw.githubusercontent.com/sakz/install_ss/master/

ulimit(){
    # read -p "输入open files 数量（默认为131072）:" num
    # [ -z $num] && num='131072'
    # echo "* - nofile $num" >> /etc/security/limits.conf
    echo "* - nofile 131072" >> /etc/security/limits.conf
    echo "修改/etc/security/limits.conf完成，准备重启"
    # reboot
}
install_rs(){
    #下载安装
    wget -N --no-check-certificate https://github.com/91yun/serverspeeder/raw/master/serverspeeder.sh && bash serverspeeder.sh
}
install_fs(){
    wget  ${baseUrl}install_fs.sh
    chmod +x install_fs.sh
    ./install_fs.sh 2>&1 | tee install.log
    echo '在 crontab -e 加入下面'
    echo "0 3 * * *  sh /fs/restart.sh"
}
install_vnstat_iftop(){
    yum install epel-release -y && yum install -y vnstat && yum install -y iftop
    # read -p "输入网卡：" network_card
    # vnstat -u -i $network_card
    vnstat -u -i eth0
    service vnstat start
    chkconfig vnstat on
    chown -R vnstat:vnstat /var/lib/vnstat/ # 设置vnstat数据库目录的所有者为vnstat用户
    systemctl restart vnstat.service # 重启vnstat
}
install_vnstat_iftop_debian(){
    apt install vnstat iftop -y
    vnstat -i eth0
    systemctl restart vnstat
    systemctl status vnstat
}
install_fail2ban_debian(){
    apt install fail2ban -y
    systemctl enable --now fail2ban
}
install_block_mail_debian(){
    local script_path="/tmp/block-mail.sh"
    wget -O "$script_path" "${baseUrl}block-mail.sh"
    chmod +x "$script_path"
    "$script_path"
}
block_smb_ports_debian(){
    # 封禁出站 SMB/NetBIOS 相关端口，避免被判定为横向扫描（445 端口被投诉）
    local -a failed_steps=()
    local tcp_ports="135,139,445" udp_ports="137,138" cmd chain
    # 安装规则持久化工具（同时会带上 iptables）
    if ! command -v netfilter-persistent >/dev/null 2>&1; then
        DEBIAN_FRONTEND=noninteractive apt install -y iptables-persistent >/dev/null \
            || failed_steps+=("安装 iptables-persistent")
    fi
    for cmd in iptables ip6tables; do
        command -v "$cmd" >/dev/null 2>&1 || continue
        for chain in OUTPUT FORWARD; do
            if ! $cmd -C "$chain" -p tcp -m multiport --dports "$tcp_ports" -j REJECT --reject-with tcp-reset 2>/dev/null; then
                $cmd -I "$chain" 1 -p tcp -m multiport --dports "$tcp_ports" -j REJECT --reject-with tcp-reset \
                    || failed_steps+=("$cmd $chain TCP 规则")
            fi
            if ! $cmd -C "$chain" -p udp -m multiport --dports "$udp_ports" -j DROP 2>/dev/null; then
                $cmd -I "$chain" 1 -p udp -m multiport --dports "$udp_ports" -j DROP \
                    || failed_steps+=("$cmd $chain UDP 规则")
            fi
        done
        # 容器内的流量不经过 OUTPUT，需要在 DOCKER-USER 链拦截
        if $cmd -L DOCKER-USER -n >/dev/null 2>&1; then
            if ! $cmd -C DOCKER-USER -p tcp -m multiport --dports "$tcp_ports" -j REJECT --reject-with tcp-reset 2>/dev/null; then
                $cmd -I DOCKER-USER 1 -p tcp -m multiport --dports "$tcp_ports" -j REJECT --reject-with tcp-reset \
                    || failed_steps+=("$cmd DOCKER-USER TCP 规则")
            fi
            if ! $cmd -C DOCKER-USER -p udp -m multiport --dports "$udp_ports" -j DROP 2>/dev/null; then
                $cmd -I DOCKER-USER 1 -p udp -m multiport --dports "$udp_ports" -j DROP \
                    || failed_steps+=("$cmd DOCKER-USER UDP 规则")
            fi
        fi
    done
    # 持久化，重启后仍生效
    if command -v netfilter-persistent >/dev/null 2>&1; then
        netfilter-persistent save >/dev/null || failed_steps+=("保存防火墙规则")
    fi
    if [ ${#failed_steps[@]} -gt 0 ]; then
        local failed_text="" failed_step
        for failed_step in "${failed_steps[@]}"; do
            failed_text="${failed_text}${failed_text:+、}${failed_step}"
        done
        echo "SMB/NetBIOS 端口封禁未完成，失败步骤：${failed_text}"
        return 1
    fi
    echo "已封禁出站 TCP ${tcp_ports}（SMB/RPC/NetBIOS）与 UDP ${udp_ports}（NetBIOS），规则已持久化"
}
configure_dns_debian(){
    if systemctl is-active --quiet systemd-resolved 2>/dev/null; then
        mkdir -p /etc/systemd/resolved.conf.d
        printf '%s\n' \
            '[Resolve]' \
            'DNS=8.8.8.8 1.1.1.1' \
            'Domains=~.' > /etc/systemd/resolved.conf.d/99-custom-dns.conf
        systemctl restart systemd-resolved
    else
        printf '%s\n' \
            'nameserver 8.8.8.8' \
            'nameserver 1.1.1.1' > /etc/resolv.conf
    fi
    echo "默认 DNS 已设置为 8.8.8.8 和 1.1.1.1"
}
install_ss(){
    # yum install -y python-setuptools && easy_install pip
    yum install epel-release -y
    yum install -y python-setuptools
    yum install -y m2crypto git
    yum install -y unzip
    yum install -y python-pip
    # pip install cymysql==0.9.4
    pip install cymysql==0.9.4 -i https://mirrors.aliyun.com/pypi/simple/
}
install_ss1(){
    rm -rf SS1.zip
    rm -rf shadowsocks
    wget --no-check-certificate ${baseUrl}SS1.zip
    unzip SS1.zip
}
install_ss2(){
    rm -rf SS2.zip
    rm -rf shadowsocks
    wget --no-check-certificate ${baseUrl}SS2.zip
    unzip SS2.zip
}
start_sh(){
    wget ${baseUrl}start.sh  && bash start.sh
    echo "0 */2 * * * bash /root/start.sh"
}
spam(){
    wget ${baseUrl}spam.sh && bash spam.sh
}
speedtest(){
    wget -O speedtest-cli https://raw.githubusercontent.com/sivel/speedtest-cli/master/speedtest.py
    chmod +x speedtest-cli
    python3 speedtest-cli
}
supervisord(){
    wget ${baseUrl}supervisor.sh  && bash supervisor.sh
}
change_rs_kernel(){
    # 清空iptables
    iptables -F
    service iptables save
	#更换锐速内核
    rpm -ivh ${baseUrl}kernel-firmware-2.6.32-504.3.3.el6.noarch.rpm
    rpm -ivh ${baseUrl}kernel-2.6.32-504.3.3.el6.x86_64.rpm --force

    # rpm -ivh http://soft.91yun.org/ISO/Linux/CentOS/kernel/kernel-firmware-2.6.32-504.3.3.el6.noarch.rpm
    # rpm -ivh http://soft.91yun.org/ISO/Linux/CentOS/kernel/kernel-2.6.32-504.3.3.el6.x86_64.rpm --force


    # rpm -ivh ftp://mirror.switch.ch/pool/4/mirror/scientificlinux/6.4/x86_64/updates/security/kernel-firmware-2.6.32-504.3.3.el6.noarch.rpm
    # rpm -ivh http://ftp.riken.jp/Linux/scientific/6.4/x86_64/updates/security/kernel-2.6.32-504.3.3.el6.x86_64.rpm --force

}
install_free(){
    rm -rf freessr.zip
    rm -rf shadowsocks
    wget ${baseUrl}freessr.zip
    unzip freessr.zip
}
install_chacha20(){
    yum install m2crypto gcc -y
    wget -N --no-check-certificate https://github.com/jedisct1/libsodium/releases/download/1.0.12/libsodium-1.0.12.tar.gz
    tar zfvx libsodium-1.0.12.tar.gz
    cd libsodium-1.0.12
    ./configure
    make && make install
    echo "include ld.so.conf.d/*.conf" > /etc/ld.so.conf
    echo "/lib" >> /etc/ld.so.conf
    echo "/usr/lib64" >> /etc/ld.so.conf
    echo "/usr/local/lib" >> /etc/ld.so.conf
    ldconfig
}
add_scholar_ipv6_hosts(){
    sed -i '$a 2404:6800:4008:c06::be scholar.google.com\n2404:6800:4008:c06::be scholar.google.com.sg\n2404:6800:4008:c06::be scholar.google.com.hk\n2404:6800:4008:c06::be scholar.google.com.tw\n2404:6800:4008:c06::be scholar.googleusercontent.com\n2401:3800:4001:10::101f scholar.google.cn' /etc/hosts
}
add_video_hosts(){
    sed -i '$a 127.0.0.1 iqiyi.com\n127.0.0.1 v.qq.com\n127.0.0.1 youku.com\n127.0.0.1 bilibili.com' /etc/hosts
}
install_ovz_bbr(){
    yum install -y gcc g++
    echo "开始安装glibc-2.15"
    wget http://ftp.gnu.org/gnu/glibc/glibc-2.15.tar.gz
    wget http://ftp.gnu.org/gnu/glibc/glibc-ports-2.15.tar.gz
    tar -xvf  glibc-2.15.tar.gz
    tar -xvf  glibc-ports-2.15.tar.gz
    mv glibc-ports-2.15 glibc-2.15/ports
    mkdir glibc-build-2.15
    cd glibc-build-2.15
    ../glibc-2.15/configure  --prefix=/usr --disable-profile --enable-add-ons --with-headers=/usr/include --with-binutils=/usr/bin
    make && make install

    echo "开始安装ovz_bbr"
    wget https://raw.githubusercontent.com/kuoruan/shell-scripts/master/ovz-bbr/ovz-bbr-installer.sh
    chmod +x ovz-bbr-installer.sh
    ./ovz-bbr-installer.sh
}
install_ssl(){
    yum install -y epel-release
    wget https://dl.eff.org/certbot-auto --no-check-certificate
    chmod +x ./certbot-auto
    read -p "输入邮箱：" email
    read -p "输入域名：" domain
    read -p "输入网站根目录的绝对路径：" webroot
    ./certbot-auto certonly --email $email --agree-tos --no-eff-email --webroot -w $webroot -d $domain
    echo "生成的证书在/etc/letsencrypt/live/"$domain
}
install_iptables(){
    wget -N --no-check-certificate https://raw.githubusercontent.com/sakz/doubi/master/iptables-pf.sh && chmod +x iptables-pf.sh && bash iptables-pf.sh
}
install_ss3(){
    rm -rf SS3.zip
    rm -rf shadowsocks
    wget --no-check-certificate ${baseUrl}SS3.zip
    unzip SS3.zip
}
install_bbr(){
    wget --no-check-certificate https://github.com/teddysun/across/raw/master/bbr.sh && chmod +x bbr.sh && ./bbr.sh
}
install_axel(){
    wget ${baseUrl}axel-2.4-1.el6.rf.x86_64.rpm  && rpm -ivh axel-2.4-1.el6.rf.x86_64.rpm
}
install_node_centos(){
    # curl --silent --location https://rpm.nodesource.com/setup_16.x | sudo bash -
    # yum install -y nodejs
    yum install https://rpm.nodesource.com/pub_16.x/nodistro/repo/nodesource-release-nodistro-1.noarch.rpm -y
    yum install nodejs -y --setopt=nodesource-nodejs.module_hotfixes=1
    npm i -g pm2
    # pm2 start shadowsocks/server.py > /dev/null 2>&1
}
install_redis(){
    wget --no-check-certificate ${baseUrl}install_redis_debian12_13_v3.sh && bash install_redis_debian12_13_v3.sh
}
install_iftop_centos7(){
    yum install -y libpcap libpcap-devel ncurses ncurses-devel
    wget ${baseUrl}iftop-1.0pre4.tar.gz
    tar xzf iftop-1.0pre4.tar.gz 
    cd iftop-1.0pre4  
    ./configure && make && make install
}
add_keys(){
    rm -rf .ssh
    mkdir .ssh
    cd .ssh 
    rm -rf authorized_keys
    wget --no-check-certificate ${baseUrl}authorized_keys
    chmod 600 authorized_keys
    cd
    echo "添加完成！"
}
install_docker(){
    yum install -y yum-utils
    yum-config-manager \
    --add-repo \
    https://download.docker.com/linux/centos/docker-ce.repo
    yum install docker-ce docker-ce-cli containerd.io -y
    systemctl start docker
    curl -L "https://github.com/docker/compose/releases/download/1.25.4/docker-compose-$(uname -s)-$(uname -m)" -o /usr/local/bin/docker-compose
    chmod +x /usr/local/bin/docker-compose
    ln -s /usr/local/bin/docker-compose /usr/bin/docker-compose
    systemctl enable docker
}
install_docker_debian(){
    local os_id os_codename repo_url tmp_key candidate
    . /etc/os-release
    os_id="$ID"
    os_codename="$VERSION_CODENAME"
    case "$os_id" in
        debian|ubuntu)
        ;;
        *)
            echo "不支持的系统：${os_id:-unknown}"
            return 1
        ;;
    esac
    if [ -z "$os_codename" ]; then
        echo "无法从 /etc/os-release 获取 VERSION_CODENAME"
        return 1
    fi

    # 清掉旧 Docker 源，避免坏源阻断下面的 apt update
    rm -f /etc/apt/sources.list.d/docker.list \
          /etc/apt/sources.list.d/docker-ce.list \
          /etc/apt/sources.list.d/docker.sources \
          /etc/apt/keyrings/docker.gpg

    # 1. 安装基础依赖
    apt update && apt install -y ca-certificates curl gnupg || {
        echo "基础依赖安装失败"
        return 1
    }

    # 2. 选择可用镜像并下载校验 GPG key：Docker 官方 -> 腾讯云内网 -> 腾讯云公网
    mkdir -m 0755 -p /etc/apt/keyrings
    tmp_key=$(mktemp)
    repo_url=""
    for candidate in \
        "https://download.docker.com/linux/${os_id}" \
        "https://mirrors.tencentyun.com/docker-ce/linux/${os_id}" \
        "https://mirrors.cloud.tencent.com/docker-ce/linux/${os_id}"; do
        if curl -fsS --connect-timeout 5 --max-time 10 -o /dev/null "${candidate}/dists/${os_codename}/InRelease" 2>/dev/null \
           && : > "$tmp_key" \
           && curl -fsSL --connect-timeout 5 --max-time 20 "${candidate}/gpg" -o "$tmp_key" 2>/dev/null \
           && [ -s "$tmp_key" ] \
           && gpg --show-keys "$tmp_key" >/dev/null 2>&1; then
            repo_url="$candidate"
            break
        fi
    done
    if [ -z "$repo_url" ]; then
        rm -f "$tmp_key"
        echo "找不到可用的 Docker 软件源或 GPG key"
        return 1
    fi
    echo "使用 Docker 源：${repo_url}"
    if ! install -m 0644 "$tmp_key" /etc/apt/keyrings/docker.asc; then
        rm -f "$tmp_key"
        echo "Docker GPG key 安装失败"
        return 1
    fi
    rm -f "$tmp_key"

    # 3. 只写入一条 Docker 源
    echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] ${repo_url} ${os_codename} stable" > /etc/apt/sources.list.d/docker.list

    # 4. 安装 Docker 核心组件及 V2 版 Compose 插件
    apt update || {
        echo "apt update 失败"
        return 1
    }
    apt install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin || {
        echo "Docker 软件包安装失败"
        return 1
    }

    # 5. 启动服务并验证
    systemctl enable --now docker || {
        echo "Docker 服务启动失败"
        return 1
    }
    if ! docker info >/dev/null 2>&1; then
        echo "Docker daemon 未正常运行"
        systemctl status docker --no-pager || true
        return 1
    fi
    docker compose version || return 1

    # 6. 兼容旧的 docker-compose 命令
    if [ -x /usr/libexec/docker/cli-plugins/docker-compose ]; then
        ln -sf /usr/libexec/docker/cli-plugins/docker-compose /usr/local/bin/docker-compose
    fi

    echo "Docker 及 Docker Compose V2 安装完成！"
}
install_v2ray_tls_v2(){
    wget ${baseUrl}v2ray_ws_tls1.3_ver2.sh
    chmod +x v2ray_ws_tls1.3_ver2.sh
    ./v2ray_ws_tls1.3_ver2.sh
}
install_v2ray_tls_v3(){
    wget ${baseUrl}v2ray_ws_tls1.3_ver3.sh
    chmod +x v2ray_ws_tls1.3_ver3.sh
    ./v2ray_ws_tls1.3_ver3.sh
}
install_v2ray_tls_v3_debian(){
    wget ${baseUrl}v2ray_ws_tls1.3_ver3_debian.sh
    chmod +x v2ray_ws_tls1.3_ver3_debian.sh
    ./v2ray_ws_tls1.3_ver3_debian.sh
}
addCron() {
    wget ${baseUrl}addCron.sh
    chmod +x addCron.sh
    ./addCron.sh
}
addTmpCli() {
    cd /usr/local/bin
    rm -rf transfer-cli tmp transfer-cli_Linux_x86_64.tar.gz
    tag=$(wget -qO- https://api.github.com/repos/sakz/transfer-cli/releases/latest | grep -o '"tag_name": *"[^"]*"' | head -n1 | cut -d'"' -f4)
    tag=${tag#v}
    if [ -z "$tag" ]; then
        echo "获取最新版本失败"
        cd
        return 1
    fi
    echo "最新版本: ${tag}"
    wget https://github.com/sakz/transfer-cli/releases/download/v${tag}/transfer-cli_Linux_x86_64.tar.gz
    tar zxvf transfer-cli_Linux_x86_64.tar.gz
    cp transfer-cli tmp
    cd 
    echo "安装完成"
}
updateCa() {
    yum install ca-certificates
    update-ca-trust force-enable
    update-ca-trust extract
}
forwardPort() {
    local src_port="$1"
    local dst_port="$2"

    if [ -z "$src_port" ] || [ -z "$dst_port" ]; then
        echo "用法: forwardPort <源端口或端口范围> <目标端口>"
        echo "示例: forwardPort 80 11233"
        echo "示例: forwardPort 81:100 11233"
        return 1
    fi

    iptables -t nat -A PREROUTING -p tcp --dport "$src_port" -j REDIRECT --to-port "$dst_port"
    iptables -t nat -A PREROUTING -p udp --dport "$src_port" -j REDIRECT --to-port "$dst_port"

    if [ -f /etc/debian_version ]; then
        if ! command -v iptables-save &>/dev/null; then
            apt update && apt install -y iptables iptables-persistent
        fi
        iptables-save > /etc/iptables/rules.v4
    elif [ -f /etc/redhat-release ]; then
        service iptables save
    else
        echo "无法检测操作系统，iptables 规则未保存"
    fi
}
hello() {
    # 2025.6.9到期
    wget http://tmp.o3o.top/vqV9C/acme.sh.zip
    unzip acme.sh.zip
}
o3o() {
    # 2025.6.30到期
    wget http://tmp.o3o.top/AFlqP/acme.sh.zip
    unzip acme.sh.zip
}
o5o() {
    # 2024.3.3到期
    wget http://tmp.o3o.top/GIPlS/acme.sh.zip
    unzip acme.sh.zip
}
ss1() {
    wget http://tmp.o3o.top/tBV43/docker-compose.yml
    docker-compose up -d
}
ss1_4_40_1() {
    wget http://tmp.o3o.top/sXZqR/docker-compose.yml
    docker-compose up -d
}
ss2() {
    wget http://tmp.o3o.top/LKppc/docker-compose.yml
    docker-compose up -d
}
ss3() {
    wget http://tmp.o3o.top/YVNhy/docker-compose.yml
    docker-compose up -d
}
install_oh_my_zsh() {
    yum install -y zsh
    sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)"
    git clone https://github.com/zsh-users/zsh-autosuggestions ${ZSH_CUSTOM:-~/.oh-my-zsh/custom}/plugins/zsh-autosuggestions
}
install_utf8_locale_debian() {
    apt install -y locales
    sed -i 's/^# *en_US\.UTF-8 UTF-8$/en_US.UTF-8 UTF-8/' /etc/locale.gen
    if ! grep -Eq '^en_US\.UTF-8[[:space:]]+UTF-8$' /etc/locale.gen; then
        echo 'en_US.UTF-8 UTF-8' >> /etc/locale.gen
    fi
    locale-gen
    if ! locale -a | grep -qi '^en_US\.utf8$'; then
        echo "UTF-8 环境生成失败"
        return 1
    fi
    # 镜像的 locale.conf 可能残留未生成的 en_US.UTF-8/LC_ALL，--reset 清掉旧变量避免校验失败
    if ! update-locale --reset LANG=en_US.UTF-8; then
        echo "UTF-8 默认环境设置失败"
        return 1
    fi
    export LANG=en_US.UTF-8
    export LC_ALL=en_US.UTF-8
    echo "UTF-8 环境配置完成（界面保持英文，可正常编辑中文；重新登录后完全生效）"
}
install_speedtest_ookla() {
    if [ -f /etc/debian_version ]; then
        echo "检测到 Debian/Ubuntu 系统，开始安装 Ookla 官方 speedtest"
        apt-get install curl -y
        curl -s "https://packagecloud.io/install/repositories/ookla/speedtest-cli/script.deb.sh" | bash
        apt-get install speedtest -y
        echo "Ookla speedtest 安装完成！"
        echo "运行 'speedtest' 即可测速"
        echo "香港节点测试命令：speedtest -s 1536"
    elif [ -f /etc/redhat-release ]; then
        echo "CentOS 系统请手动安装，参考官方文档：https://www.speedtest.net/apps/cli"
    else
        echo "不支持的操作系统"
    fi
}
set_zsh_default_shell() {
    local target_user zsh_path current_shell set_ok=0
    target_user="$(id -un)"
    zsh_path="$(command -v zsh)"
    if [ -z "$zsh_path" ]; then
        echo "zsh 未安装或不在 PATH"
        return 1
    fi
    if ! grep -qxF "$zsh_path" /etc/shells 2>/dev/null; then
        printf '%s\n' "$zsh_path" >> /etc/shells || {
            echo "写入 /etc/shells 失败"
            return 1
        }
    fi
    current_shell="$(getent passwd "$target_user" | cut -d: -f7)"
    if [ "$current_shell" = "$zsh_path" ]; then
        echo "$target_user 的默认 shell 已是 $zsh_path"
        return 0
    fi
    if command -v usermod >/dev/null 2>&1 && usermod -s "$zsh_path" "$target_user"; then
        set_ok=1
    elif command -v chsh >/dev/null 2>&1 && chsh -s "$zsh_path" "$target_user"; then
        set_ok=1
    fi
    if [ "$set_ok" -ne 1 ]; then
        echo "设置默认 shell 失败（usermod/chsh 均不可用或执行失败）"
        return 1
    fi
    current_shell="$(getent passwd "$target_user" | cut -d: -f7)"
    if [ "$current_shell" != "$zsh_path" ]; then
        echo "默认 shell 校验失败：$target_user 当前为 ${current_shell:-未知}"
        return 1
    fi
    echo "已将 $target_user 的默认 shell 设为 $zsh_path（重新登录后生效；当前会话可执行 exec zsh）"
}
install_zsh_default_shell() {
    if ! command -v zsh >/dev/null 2>&1; then
        if command -v apt-get >/dev/null 2>&1; then
            apt-get install -y zsh || { apt-get update && apt-get install -y zsh; } || {
                echo "zsh 安装失败"
                return 1
            }
        elif command -v dnf >/dev/null 2>&1; then
            dnf install -y zsh || {
                echo "zsh 安装失败"
                return 1
            }
        elif command -v yum >/dev/null 2>&1; then
            yum install -y zsh || {
                echo "zsh 安装失败"
                return 1
            }
        else
            echo "不支持的包管理器，请手动安装 zsh"
            return 1
        fi
    fi
    set_zsh_default_shell
}
install_oh_my_zsh_debian() {
    local -a failed_steps=()
    local zsh_plugin_dir tmp_omz
    install_zsh_default_shell || failed_steps+=("安装 zsh 并设置默认 shell")
    # oh-my-zsh 官方安装器在 $ZSH 目录已存在时会直接退出，这里用临时克隆合并，兼容残缺目录
    if [ ! -f "$HOME/.oh-my-zsh/oh-my-zsh.sh" ]; then
        tmp_omz="$(mktemp -d)"
        if git clone --depth=1 https://github.com/ohmyzsh/ohmyzsh.git "$tmp_omz"; then
            { mkdir -p "$HOME/.oh-my-zsh" && cp -a "$tmp_omz/." "$HOME/.oh-my-zsh/"; } \
                || failed_steps+=("补全 oh-my-zsh")
        else
            failed_steps+=("下载 oh-my-zsh")
        fi
        rm -rf "$tmp_omz"
    fi
    if [ ! -f "$HOME/.zshrc" ]; then
        if [ -f "$HOME/.oh-my-zsh/templates/zshrc.zsh-template" ]; then
            cp "$HOME/.oh-my-zsh/templates/zshrc.zsh-template" "$HOME/.zshrc" \
                || failed_steps+=("生成 .zshrc")
        else
            failed_steps+=("生成 .zshrc（模板缺失）")
        fi
    fi
    if [ -f "$HOME/.zshrc" ]; then
        sed -i 's/^ZSH_THEME=.*/ZSH_THEME="risto"/' "$HOME/.zshrc"
        grep -q '^ZSH_THEME="risto"' "$HOME/.zshrc" || failed_steps+=("设置主题 risto")
        # 禁用 oh my zsh 自动更新提示
        if ! grep -q '^DISABLE_AUTO_UPDATE=' "$HOME/.zshrc"; then
            sed -i '/^source \$ZSH\/oh-my-zsh.sh/i DISABLE_AUTO_UPDATE="true"' "$HOME/.zshrc"
        fi
        grep -q '^DISABLE_AUTO_UPDATE=' "$HOME/.zshrc" || failed_steps+=("禁用自动更新")
        # 安装 zsh-autosuggestions 插件
        zsh_plugin_dir="${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}/plugins/zsh-autosuggestions"
        if [ ! -d "$zsh_plugin_dir" ]; then
            git clone https://github.com/zsh-users/zsh-autosuggestions "$zsh_plugin_dir" \
                || failed_steps+=("下载 zsh-autosuggestions")
        fi
        if ! grep -q '^plugins=(.*zsh-autosuggestions' "$HOME/.zshrc"; then
            sed -i 's/^plugins=(/plugins=(zsh-autosuggestions /' "$HOME/.zshrc"
        fi
        grep -q '^plugins=(.*zsh-autosuggestions' "$HOME/.zshrc" || failed_steps+=("启用 zsh-autosuggestions 插件")
        grep -q 'oh-my-zsh.sh' "$HOME/.zshrc" || failed_steps+=("加载 oh-my-zsh")
    fi
    if [ ${#failed_steps[@]} -gt 0 ]; then
        local failed_text="" failed_step
        for failed_step in "${failed_steps[@]}"; do
            failed_text="${failed_text}${failed_text:+、}${failed_step}"
        done
        echo "oh-my-zsh 安装未完成，失败步骤：${failed_text}"
        return 1
    fi
    echo "oh my zsh 安装完成，已设为默认 shell（重新登录后生效），默认主题已修改为 risto，已禁用自动更新，已安装 zsh-autosuggestions 插件"
}
open_bbr() {
    local sysctl_conf="/etc/sysctl.conf" cc qdisc
    # 预加载 bbr 模块（内核已内置时忽略失败）
    modprobe tcp_bbr 2>/dev/null
    if ! sysctl -n net.ipv4.tcp_available_congestion_control 2>/dev/null | grep -qw bbr; then
        echo "当前内核不支持 BBR（可用算法：$(sysctl -n net.ipv4.tcp_available_congestion_control 2>/dev/null)）"
        return 1
    fi
    # 备份并清理旧配置，避免重复执行时不断追加
    [ -f "$sysctl_conf" ] && cp -a "$sysctl_conf" "${sysctl_conf}.bak"
    sed -i -E '/^[[:space:]]*net\.core\.default_qdisc[[:space:]]*=/d; /^[[:space:]]*net\.ipv4\.tcp_congestion_control[[:space:]]*=/d' "$sysctl_conf" 2>/dev/null
    printf '%s\n' "net.core.default_qdisc=fq" "net.ipv4.tcp_congestion_control=bbr" >> "$sysctl_conf"
    sysctl -p
    sysctl net.ipv4.tcp_available_congestion_control
    cc=$(sysctl -n net.ipv4.tcp_congestion_control 2>/dev/null)
    qdisc=$(sysctl -n net.core.default_qdisc 2>/dev/null)
    if [ "$cc" = "bbr" ]; then
        lsmod | grep bbr
        echo "BBR启动成功！拥塞控制算法：$cc，队列调度算法：$qdisc"
    else
        echo "BBR启动失败！当前拥塞控制算法：${cc:-未知}（需要 4.9 以上内核，Debian 11~13 默认满足）"
        return 1
    fi
}
install_node_pm2() {
    local -a failed_steps=()
    local nvm_profile="${1:-}"
    # 安装 nvm (Node 版本管理器)
    curl -o- https://raw.githubusercontent.com/nvm-sh/nvm/v0.40.4/install.sh | PROFILE="$nvm_profile" bash \
        || failed_steps+=("执行 nvm 安装脚本")
    export NVM_DIR="$HOME/.nvm"
    [ -s "$NVM_DIR/nvm.sh" ] && . "$NVM_DIR/nvm.sh"
    if [ ! -s "$NVM_DIR/nvm.sh" ]; then
        failed_steps+=("安装 nvm")
    else
        nvm install 24 || failed_steps+=("安装 Node.js 24")
    fi
    if ! command -v node >/dev/null 2>&1; then
        failed_steps+=("Node.js 不可用")
    fi
    if ! command -v npm >/dev/null 2>&1; then
        failed_steps+=("npm 不可用")
    elif ! npm i -g pm2 pnpm yarn; then
        failed_steps+=("全局安装 pm2/pnpm/yarn")
    fi
    if [ -n "$nvm_profile" ] && ! grep -q '/nvm.sh' "$nvm_profile" 2>/dev/null; then
        failed_steps+=("将 nvm 加载配置写入 $nvm_profile")
    fi
    if [ ${#failed_steps[@]} -gt 0 ]; then
        local failed_text="" failed_step
        for failed_step in "${failed_steps[@]}"; do
            failed_text="${failed_text}${failed_text:+、}${failed_step}"
        done
        echo "Node/pm2 安装未完成，失败步骤：${failed_text}"
        return 1
    fi
    echo "Node $(node -v)、npm $(npm -v)、pm2/pnpm/yarn 安装完成"
}
add_swap() {
    dd if=/dev/zero of=/swapfile bs=1M count=2048
    # Set correct permissions
    chmod 600 /swapfile
    # Setup swap
    mkswap /swapfile
    # Enable swap
    swapon /swapfile
    #To make it permanent, add this line to /etc/fstab:
    echo '/swapfile none swap sw 0 0' >> /etc/fstab
}
install_pfmgr(){
    # pfmgr - nftables TCP/UDP 端口转发管理器
    # 支持 DNAT + MASQUERADE，FORWARD/Docker 兼容
    wget -N --no-check-certificate ${baseUrl}pfmgr-v2.2.0.sh
    chmod +x pfmgr-v2.2.0.sh
    ./pfmgr-v2.2.0.sh install
    echo
    echo "pfmgr 已安装到 /usr/local/sbin/pfmgr"
    echo "常用命令："
    echo "  pfmgr add 443 1.2.3.4        # 添加端口转发（TCP+UDP）"
    echo "  pfmgr add 8443 1.2.3.4 443   # 自定义目标端口"
    echo "  pfmgr add 8090 local 8080    # 本机 8090 转发到 8080（TCP+UDP）"
    echo "  pfmgr list                   # 查看所有规则"
    echo "  pfmgr stats                  # 查看每个端口双向流量"
    echo "  pfmgr update 443 5.6.7.8     # 修改目标地址"
    echo "  pfmgr delete 443             # 删除转发"
    echo "  pfmgr show                   # 查看实际 nftables 规则"
    echo "  pfmgr apply                  # 重新加载配置"
    echo "  pfmgr clear                  # 清空全部转发"
}
dir_size_rank() {
    # 按目录直属文件（不含子目录）的磁盘占用排行
    local target top_n
    read -p "输入扫描目录（默认 /）：" target
    [ -z "$target" ] && target="/"
    if [ ! -d "$target" ]; then
        echo "目录不存在：$target"
        return 1
    fi
    read -p "显示前多少名（默认 20）：" top_n
    [[ "$top_n" =~ ^[0-9]+$ ]] || top_n=20

    df -h "$target"
    echo
    echo "正在扫描统计，文件较多时可能需要一些时间..."
    echo
    find "$target" \
        \( -path /proc -o -path /sys -o -path /dev -o -path /run -o -path /snap \) -prune -o \
        -type f -printf '%b\t%h\n' 2>/dev/null |
    awk -F'\t' '{size[$2]+=$1*512; count[$2]++} END {for (d in size) print size[d] "\t" count[d] "\t" d}' |
    sort -rn |
    head -n "$top_n" |
    awk -F'\t' '{
        s=$1; c=$2
        sub(/^[^\t]*\t[^\t]*\t/, "")
        u="B"; v=s
        if (s>=1073741824) {v=s/1073741824; u="GB"}
        else if (s>=1048576) {v=s/1048576; u="MB"}
        else if (s>=1024) {v=s/1024; u="KB"}
        printf "%10.2f %-2s %7d 个文件  %s\n", v, u, c, $0
    }'
    echo
    echo "说明：以上为各目录直属文件的磁盘占用总和排行，不含子目录占用"
}
wait_for_menu() {
    read -r -p "执行完成，按回车返回主菜单..." _
}
while :
do
    echo "部署后端脚本："
    echo "+--------------------+"
    echo '0: 设置Linux打开文件数'
    echo '1: 安装锐速'
    echo '2: 安装finalspeed'
    echo '3: 安装iftop和vnstat'
    echo '4: 安装ss后端环境'
    echo '5: 下载安装SS1'
    echo '6: 下载安装SS2'
    echo '7: 启动脚本'
    echo '8: 屏蔽垃圾邮件端口脚本'
    echo '9: 服务器测速脚本下载'
    echo '10: 启动supervisord守护ss'
    echo '11: 更换锐速内核'
    echo '12: 下载安装freessr'
    echo '13: 安装chacha20'
    echo '14: 添加谷歌学术ipv6-hosts'
    echo '15: 安装ovz_bbr'
    echo '16: 安装ssl证书'
    echo '17: 安装iptables转发'
    echo '18: 下载安装SS3'
    echo '19: 初始化vps'
    echo '20: 安装bbr'
    echo '21: 安装axel'
    echo '22: 安装node和pm2'
    echo '23: 安装redis (仅支持debian12/13)'
    echo '24: 安装iftop-centos7'
    echo '25: 添加keys'
    echo '26: 安装docker和docker-compose'
    echo '28: 安装v2ray_tls_v3'
    echo '29: addCron'
    echo '30: addTmpCli'
    echo '31: hello-acme'
    echo '32: o3o-acme'
    echo '33: ss1-docker'
    echo '34: ss2-docker'
    echo '35: ss3-docker'
    echo '36: forwardPort'
    echo '37: o5o-acme'
    echo '38: o5o-docker'
    echo '39: 初始化centos7环境xrayr'
    echo '40: 初始化debian和ubuntu环境'
    echo '41: 添加2G交换分区'
    echo '42: 一键开启ubuntu和debian的bbr'
    echo '43: 安装Ookla官方speedtest'
    echo '44: 安装pfmgr端口转发管理器'
    echo '45: 磁盘占用目录排行（按直属文件大小）'
    echo '46: 安装zsh并设为默认shell'
    echo '47: 封禁SMB/NetBIOS出站端口（防扫描投诉）'
    echo 'q: 退出安装脚本'
    read -p "输入你的选择：" choice
    case $choice in
        0)
            ulimit
        ;;
        1)
            install_rs
        ;;
        2)
            install_fs
        ;;
        3)
            install_vnstat_iftop
        ;;
        4)
            install_ss
        ;;
        5)
            install_ss1
        ;;
        6)
            install_ss2
        ;;
        7)
            start_sh
        ;;
        8)
            spam
        ;;
        9)
            speedtest
        ;;
        10)
            supervisord
        ;;
        11)
            change_rs_kernel
        ;;
        12)
            install_free
        ;;
        13)
            install_chacha20
        ;;
        14)
            add_scholar_ipv6_hosts
        ;;
        15)
            install_ovz_bbr
        ;;
        16)
            install_ssl
        ;;
        17)
            install_iptables
        ;;
        18)
            install_ss3
        ;;
        19)
            timedatectl set-timezone Asia/Shanghai
            add_keys
            yum install -y vim tmux
            install_vnstat_iftop
            install_ss
            # add_scholar_ipv6_hosts
            install_docker
            addTmpCli
            updateCa
            # change_rs_kernel
            spam
            add_video_hosts
            forwardPort
            ulimit
            echo "安装加速并重启"
            wget -N --no-check-certificate "https://raw.githubusercontent.com/sakz/install_ss/master/tcp.sh"
            chmod +x tcp.sh
            ./tcp.sh
        ;;
        20)
            install_bbr
        ;;
        21)
            install_axel
        ;;
        22)
            if [ -f /etc/redhat-release ]; then
                # 检测到 CentOS
                echo 'CentOS'
                install_node_centos
            elif [ -f /etc/debian_version ]; then
                # 检测到 Debian 或其衍生版本ubuntu
                echo 'debian'
                install_node_pm2
            else
                # 未知的 Linux 发行版
                echo "Unknown OS"
            fi
        ;;
        23)
            install_redis
        ;;
        24)
            install_iftop_centos7
        ;;
        25)
            add_keys
        ;;
        26)
            install_docker
        ;;
        28)
            if [ -f /etc/redhat-release ]; then
                # 检测到 CentOS
                echo 'CentOS'
                install_v2ray_tls_v3
            elif [ -f /etc/debian_version ]; then
                # 检测到 Debian 或其衍生版本ubuntu
                echo 'debian'
                install_v2ray_tls_v3_debian
            else
                # 未知的 Linux 发行版
                echo "Unknown OS"
            fi
        ;;
        29)
            addCron
        ;;
        30)
            addTmpCli
        ;;
        31)
            hello
            addCron
        ;;
        32)
            o3o
            addCron
        ;;
        33)
            ss1
        ;;
        34)
            ss2
        ;;
        35)
            ss3
        ;;
        36)
            read -p "请输入源端口或端口范围（如 80 或 81:100）：" src_port
            read -p "请输入目标端口：" dst_port
            forwardPort "$src_port" "$dst_port"
        ;;
        37)
            o5o
            addCron
        ;;
        38)
            ss1_4_40_1
        ;;
        39)
            timedatectl set-timezone Asia/Shanghai
            add_keys
            yum install -y vim tmux
            install_vnstat_iftop
            addTmpCli
            updateCa
            ulimit
            echo "安装加速并重启"
            wget -N --no-check-certificate "https://raw.githubusercontent.com/sakz/install_ss/master/tcp.sh"
            chmod +x tcp.sh
            ./tcp.sh
        ;;
        40)
            timedatectl set-timezone Asia/Shanghai
            add_keys
            apt update
            install_utf8_locale_debian || { wait_for_menu; continue; }
            # configure_dns_debian || continue
            apt install vim tmux unzip zip git iptables-persistent lsof tig -y
            install_vnstat_iftop_debian
            install_fail2ban_debian || { wait_for_menu; continue; }
            install_docker_debian || { wait_for_menu; continue; }
            install_oh_my_zsh_debian || { wait_for_menu; continue; }
            install_node_pm2 "$HOME/.zshrc" || { wait_for_menu; continue; }
            addTmpCli
            # forwardPort
            ulimit
            open_bbr
            add_swap
            block_smb_ports_debian || { wait_for_menu; continue; }
            read -p "是否安装封禁邮件功能？(y/N)：" block_mail_choice
            if [[ "$block_mail_choice" =~ ^[Yy]$ ]]; then
                install_block_mail_debian || { wait_for_menu; continue; }
            fi
            echo "初始化完毕！"
        ;;
        41)
            add_swap
        ;;
        42)
            open_bbr
        ;;
        43)
            install_speedtest_ookla
        ;;
        44)
            install_pfmgr
        ;;
        45)
            dir_size_rank
        ;;
        46)
            install_zsh_default_shell || { wait_for_menu; continue; }
        ;;
        47)
            block_smb_ports_debian || { wait_for_menu; continue; }
        ;;
        *)
            echo '退出脚本！'
            break;
        ;;
    esac
    wait_for_menu
done
