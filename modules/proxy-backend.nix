# 当前系统代理后端: mihomo systemd 服务 + metacubexd Web 面板。
#
# 契约（端口/地址/no_proxy/镜像）在 modules/proxy.nix；本文件只负责后端
# 安装/启动/配置模板，换后端只改这里。订阅、控制器 secret 与局域网代理认证
# 走 sops (secrets/proxy/mihomo.yaml)；系统层 sops 基础设施在 modules/sops.nix。
{ config, lib, options, pkgs, ... }:

let
  cfg = config.machine.proxy;
in
{
  config = lib.optionalAttrs (options ? sops) (
    let
      # 单点定义：provider 健康检查与自动策略组共用
      testUrl = "https://www.gstatic.com/generate_204";
      # GEO 数据镜像基址，geoip/geosite/mmdb 共用
      geoBase = "https://testingcf.jsdelivr.net/gh/MetaCubeX/meta-rules-dat@release";
      # 三个机场：同时用于 sops secret key 后缀、provider 名和单机场分组名
      airports = [ "mojie" "ssrcloud" "kuromis" ];
      mihomoSecretsFile = ../secrets/proxy/mihomo.yaml;
      mkSopsSecret = key: { sopsFile = mihomoSecretsFile; inherit key; };

      airportGroupName = name: "✈️ ${name}";

      mkProvider = name: {
        type = "http";
        url = config.sops.placeholder."mihomo_subscription_url_${name}";
        path = "./proxy-providers/${name}.yaml";
        interval = 86400;
        header.User-Agent = [ "clash.meta" ];
        exclude-filter = "剩余|流量|到期|过期|官网|订阅|重置|套餐|Traffic|Expire";
        health-check = { enable = true; url = testUrl; interval = 300; lazy = true; };
        # 给节点加机场前缀，避免不同机场重名节点互相覆盖
        override.additional-prefix = "[${name}] ";
      };

      mkAirportGroup = name: {
        name = airportGroupName name;
        type = "select";
        use = [ name ];
      };

      mainGroup = "🚀 节点选择";
      finalGroup = "🐟 漏网之鱼";

      autoGroups = [
        { name = "♻️ 自动选择"; type = "url-test"; use = airports; url = testUrl; interval = 300; tolerance = 50; }
        { name = "🔄 故障转移"; type = "fallback"; use = airports; url = testUrl; interval = 300; }
        { name = "⚖️ 负载均衡"; type = "load-balance"; strategy = "consistent-hashing"; use = airports; url = testUrl; interval = 300; }
      ];

      regionGroups = [
        { name = "🇭🇰 香港"; filter = "(?i)香港|港|\\bhk\\b|hong ?kong"; }
        { name = "🇹🇼 台湾"; filter = "(?i)台湾|台|\\btw\\b|taiwan|taipei"; }
        { name = "🇯🇵 日本"; filter = "(?i)日本|日|\\bjp\\b|japan|tokyo|osaka"; }
        { name = "🇸🇬 新加坡"; filter = "(?i)新加坡|狮城|\\bsg\\b|singapore"; }
        { name = "🇺🇸 美国"; filter = "(?i)美国|美|\\busa?\\b|united ?states"; }
      ];

      mkRegionGroup = { name, filter }: {
        inherit name filter;
        type = "select";
        use = airports;
      };

      subscriptionSecrets = lib.listToAttrs (
        map (name: lib.nameValuePair "mihomo_subscription_url_${name}"
          (mkSopsSecret "subscription_url_${name}")) airports
      );

      # 只在有 sops 时求值（引用了 config.sops.placeholder）；必须用 options 判断
      # 声明树，结构位置读 config 会 infinite recursion，`lib.mkIf (config ? sops)`
      # 也挡不住未声明选项检查。
      mihomoConfig = {
        mixed-port = cfg.httpPort;
        allow-lan = cfg.lanListen;
        bind-address = "*";
        # 局域网代理认证：本机回环免认证，其他来源必须提供 mihomo_lan_auth
        authentication = [ config.sops.placeholder.mihomo_lan_auth ];
        skip-auth-prefixes = [ "127.0.0.1/8" "::1/128" ];
        mode = "rule";
        log-level = "info";
        ipv6 = true;

        external-controller = cfg.controllerAddress;
        secret = config.sops.placeholder.mihomo_api_secret;

        profile = { store-selected = true; store-fake-ip = true; };

        # GEO 下载走 jsDelivr 镜像（GitHub 实测偶发超时）；启用自动更新
        geo-auto-update = true;
        geo-update-interval = 24;
        geox-url = {
          geoip = "${geoBase}/geoip.dat";
          geosite = "${geoBase}/geosite.dat";
          mmdb = "${geoBase}/country.mmdb";
        };

        dns = {
          enable = true;
          ipv6 = true;
          enhanced-mode = "fake-ip";
          # mihomo 的 IPv4 fake-IP 默认值为 198.18.0.1/16；IPv6 默认空（AAAA 无结果），
          # 显式写官方示例值以保留 IPv6 fake-ip。契约 fakeIpRanges 只对外声明，
          # 不反向约束这里。
          fake-ip-range = "198.18.0.1/16";
          fake-ip-range6 = "fdfe:dcba:9876::1/64";
          fake-ip-filter = [ "*.lan" "*.local" "localhost.ptlogin2.qq.com" ];
          default-nameserver = [ "223.5.5.5" "119.29.29.29" ];
          proxy-server-nameserver = [ "https://doh.pub/dns-query" "https://dns.alidns.com/dns-query" ];
          nameserver = [ "https://doh.pub/dns-query" "https://dns.alidns.com/dns-query" ];
          fallback = [ "tls://8.8.4.4" "tls://1.1.1.1" ];
          fallback-filter = { geoip = true; geoip-code = "CN"; };
        };

        sniffer = {
          enable = true;
          sniff = {
            HTTP = { ports = [ 80 "8080-8880" ]; override-destination = true; };
            TLS = { ports = [ 443 8443 ]; };
            QUIC = { ports = [ 443 ]; };
          };
        };

        tun = {
          enable = cfg.tun.enable;
          stack = "mixed";          # TCP 走 system 栈、UDP 走 gVisor；TCP 回注依赖 trustedInterfaces
          device = "mihomo";        # 固定网卡名，便于排查；须与下方 trustedInterfaces 一致
          auto-route = true;
          auto-detect-interface = true;
          dns-hijack = [ "any:53" "tcp://any:53" ];
        };

        # 订阅自动拉取：path 相对 StateDirectory（可写）；每个机场一个 provider，
        # exclude-filter 剔除“剩余流量/到期”等伪节点。provider 只导入节点，
        # 不导入订阅自带的 proxy-groups/rules，所以策略组/规则在下面自行声明。
        proxy-providers = lib.genAttrs airports mkProvider;

        proxy-groups =
          [
            {
              name = mainGroup;
              type = "select";
              proxies =
                map (g: g.name) autoGroups
                ++ map airportGroupName airports
                ++ map (g: g.name) regionGroups
                ++ [ "DIRECT" ];
            }
          ]
          ++ autoGroups
          ++ map mkAirportGroup airports
          ++ map mkRegionGroup regionGroups
          ++ [
            { name = finalGroup; type = "select"; proxies = [ mainGroup "DIRECT" ]; }
          ];

        rules = [
          "IP-CIDR,127.0.0.0/8,DIRECT,no-resolve"
          "IP-CIDR,10.0.0.0/8,DIRECT,no-resolve"
          "IP-CIDR,172.16.0.0/12,DIRECT,no-resolve"
          "IP-CIDR,192.168.0.0/16,DIRECT,no-resolve"
          "GEOSITE,cn,DIRECT"
          "GEOIP,CN,DIRECT,no-resolve"
          "MATCH,${finalGroup}"
        ];
      };

      # YAML 生成器会把 <SOPS:...:PLACEHOLDER> 输出成裸标量（包括列表项）；
      # sops 替换是纯文本替换，若 secret 恰好是 null/true/数字会改变 YAML 类型，
      # 故给所有未被引号包裹的占位符统一加双引号。
      mihomoConfigTemplate = pkgs.runCommand "mihomo-config-template.yaml" { } ''
        sed -E 's#(^|[[:space:]])(<SOPS:[^>]+>)#\1"\2"#g' \
          ${(pkgs.formats.yaml_1_2 { }).generate "mihomo-config-template-raw.yaml" mihomoConfig} > $out
      '';

      # 构建期校验 mihomo 能解析模板（用假值替换占位符，不接触 sops 密钥）。
      # 沙箱无网络/geo 数据，去掉依赖 GeoIP/GeoSite 数据库的规则后再测试。
      mihomoConfigCheck = pkgs.runCommand "check-mihomo-config" {
        nativeBuildInputs = [ pkgs.mihomo ];
      } ''
        mkdir -p data
        sed -E 's#<SOPS:[^>]+:PLACEHOLDER>#https://example.com/sub?token=dummy#g' \
          ${mihomoConfigTemplate} \
          | grep -vE 'GEOSITE,|GEOIP,' \
          | sed 's/geoip: true/geoip: false/' > config.yaml
        mihomo -t -d "$PWD/data" -f config.yaml
        touch $out
      '';
    in
    {
      # 仅在 TUN 启用时声明给下游（pi 的 ssrf.allowRanges）的规范化 CIDR；
      # 只对外声明，不反向约束上面的 mihomo 配置。
      machine.proxy.fakeIpRanges = lib.optionals cfg.tun.enable [
        "198.18.0.0/16"
        "fdfe:dcba:9876::/64"
      ];

      sops.secrets = subscriptionSecrets // {
        mihomo_api_secret = mkSopsSecret "api_secret";
        mihomo_lan_auth = mkSopsSecret "mihomo_lan_auth";
      };

      sops.templates."mihomo.yaml" = {
        # 模板只含 <SOPS:…:PLACEHOLDER>（无明文）；明文由 activation 渲染到
        # /run/secrets/rendered/mihomo.yaml（root 0400），不进 /nix/store。
        file = mihomoConfigTemplate;
        mode = "0400";
        restartUnits = [ "mihomo.service" ];   # 模板/配置内容变化时重启
      };

      services.mihomo = {
        enable = true;
        configFile = config.sops.templates."mihomo.yaml".path;  # 字符串路径（/run/...），不进 store
        webui = pkgs.metacubexd;
        # 始终授予 TUN 能力，支持 Web UI 运行期开关；启动时是否启用由 `tun.enable` 控制
        tunMode = true;
      };

      # mixed 栈的 TCP 经 TUN 回注到本机临时端口，默认被 NixOS 防火墙丢弃；
      # 信任该本机 TUN 接口放行。
      networking.firewall.trustedInterfaces = [ "mihomo" ];

      # 可选调优：mihomo 连接多，NixOS 默认 soft nofile 1024 偏低
      systemd.services.mihomo.serviceConfig.LimitNOFILE = 65535;

      system.checks = [ mihomoConfigCheck ];
    }
  );
}
