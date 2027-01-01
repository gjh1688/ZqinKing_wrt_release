#!/bin/sh

hotplug_mode=0
wifi_config_changed=0
created_radios=""
if [ "${1:-}" = "--hotplug" ]; then
	hotplug_mode=1
	shift
	created_radios="$*"
fi
board_name=$(cat "${BOARD_NAME_FILE:-/tmp/sysinfo/board_name}" 2>/dev/null || true)
[ "$hotplug_mode" != "1" ] || [ -n "$board_name" ] || board_name=$(jsonfilter -i "${BOARD_JSON_FILE:-/etc/board.json}" -e '@.model.id' 2>/dev/null || true)

DEFAULT_WIFI_SSID="GG_H2"
DEFAULT_WIFI_KEY="1111111111"
DEFAULT_WIFI_ENC="psk2+ccmp"

radio_in_created() {
	local target="radio$1"
	local item
	for item in $created_radios; do
		[ "$item" = "$target" ] && return 0
	done
	return 1
}

wifi_radio_ready() {
	local radio=$1
	[ "$(uci -q get wireless.radio${radio}.type)" = "mac80211" ] &&
		[ "$(uci -q get wireless.default_radio${radio}.device)" = "radio${radio}" ]
}

# 判断当前无线配置是否为上游默认值/开放网络；只有默认配置才允许覆盖，
# 避免刷机保留配置或用户已自定义 SSID/密码时被意外改写。
# 特别注意：SSID 仍为 GG_H2 但用户改过密码时属于用户自定义，不得重置密码。
is_default_wifi_config() {
	local enc="$1" ssid="$2" key="$3"
	if [ -z "$enc" ] || [ "$enc" = "none" ]; then
		return 0
	fi
	if [ -z "$key" ]; then
		return 0
	fi
	case "$ssid" in
		"${DEFAULT_WIFI_SSID}"|"${DEFAULT_WIFI_SSID}_6G")
			[ "$key" = "$DEFAULT_WIFI_KEY" ] && return 0
			return 1
			;;
		OWRT|OWRT-*|OpenWrt|ImmortalWrt|ImmortalWrt-*|\
		Redmi_AX6*|Redmi_AX5*|CMCC_RAX3000M*|JDC_*|Aliyun_AP8220*|Qihoo_360V6*|\
		Linksys_MX4X00*|Link_NN6000*|ZN_M2*|Gemtek_W1701K*)
			if [ "$key" = "$DEFAULT_WIFI_KEY" ] || [ "$key" = "12345678" ]; then
				return 0
			fi
			return 1
			;;
	esac
	return 1
}

# hotplug 兜底调用（20-wifi-defaults）未传具体 radio 时，自动枚举已就绪的无线设备。
if [ "$hotplug_mode" = "1" ] && [ -z "$created_radios" ]; then
	for _radio_idx in 0 1 2 3 4; do
		if wifi_radio_ready "$_radio_idx"; then
			created_radios="${created_radios} radio${_radio_idx}"
		fi
	done
fi

configure_wifi() {
	local radio=$1
	local channel=$2
	local htmode=$3
	local txpower=$4
	local ssid=$5
	local key=$6
	local encryption=${7:-"psk2+ccmp"} # 新增 encryption 参数，如果为空则默认为 psk2+ccmp
	local now_encryption=$(uci -q get wireless.default_radio${radio}.encryption)
	local now_ssid=$(uci -q get wireless.default_radio${radio}.ssid)
	local now_key=$(uci -q get wireless.default_radio${radio}.key)
	if [ -n "$now_encryption" ] && [ "$now_encryption" != "none" ] && \
		! is_default_wifi_config "$now_encryption" "$now_ssid" "$now_key"; then
		return 0
	fi
	if [ "$hotplug_mode" = "1" ]; then
		if ! radio_in_created "$radio" || ! wifi_radio_ready "$radio"; then
			return 0
		fi
		uci -q delete wireless.radio${radio}.auto_htmode
		uci -q delete wireless.radio${radio}.channels
	fi
	uci -q batch <<EOF
set wireless.radio${radio}.channel="${channel}"
set wireless.radio${radio}.htmode="${htmode}"
set wireless.radio${radio}.mu_beamformer='1'
set wireless.radio${radio}.country='US'
set wireless.radio${radio}.txpower="${txpower}"
set wireless.radio${radio}.cell_density='0'
set wireless.radio${radio}.disabled='0'
set wireless.default_radio${radio}.ssid="${ssid}"
set wireless.default_radio${radio}.encryption="${encryption}"
set wireless.default_radio${radio}.key="${key}"
set wireless.default_radio${radio}.ieee80211k='1'
set wireless.default_radio${radio}.time_advertisement='2'
set wireless.default_radio${radio}.time_zone='CST-8'
set wireless.default_radio${radio}.bss_transition='1'
set wireless.default_radio${radio}.wnm_sleep_mode='1'
set wireless.default_radio${radio}.wnm_sleep_mode_no_keys='1'
set wireless.default_radio${radio}.ieee80211r='1'
set wireless.default_radio${radio}.mobility_domain='4f57'
set wireless.default_radio${radio}.ft_over_ds='1'
set wireless.default_radio${radio}.ft_psk_generate_local='1'
EOF
	wifi_config_changed=1
}

configure_wifi7() {
	local radio=$1
	local channel=$2
	local htmode=$3
	local txpower=$4
	local ssid=$5
	local key=$6
	local encryption=${7:-"psk2"} # 新增 encryption 参数，如果为空则默认为 psk2
	local bandmode=$(uci -q get wireless.radio${radio}.band)
	if [ "$bandmode" != "6g" ]; then
		local now_encryption=$(uci -q get wireless.default_radio${radio}.encryption)
		local now_ssid=$(uci -q get wireless.default_radio${radio}.ssid)
		local now_key=$(uci -q get wireless.default_radio${radio}.key)
		if [ -n "$now_encryption" ] && [ "$now_encryption" != "none" ] && \
			! is_default_wifi_config "$now_encryption" "$now_ssid" "$now_key"; then
			return 0
		fi
	fi
	if [ "$hotplug_mode" = "1" ]; then
		if ! radio_in_created "$radio" || ! wifi_radio_ready "$radio"; then
			return 0
		fi
		uci -q delete wireless.radio${radio}.auto_htmode
		uci -q delete wireless.radio${radio}.channels
	elif [ "$bandmode" = "6g" ]; then
		local now_encryption=$(uci -q get wireless.default_radio${radio}.encryption)
		if [ "$now_encryption" = "$encryption" ]; then
			return 0
		fi
	fi
	uci -q batch <<EOF
set wireless.radio${radio}.channel="${channel}"
set wireless.radio${radio}.htmode="${htmode}"
set wireless.radio${radio}.disabled='0'
set wireless.radio${radio}.country='US'
set wireless.radio${radio}.sku_idx='0'
set wireless.radio${radio}.he_twt_responder='1'
set wireless.radio${radio}.cell_density='0'
set wireless.radio${radio}.txpower="${txpower}"
set wireless.radio${radio}.noscan='0'
set wireless.default_radio${radio}.ssid="${ssid}"
set wireless.default_radio${radio}.encryption="${encryption}"
set wireless.default_radio${radio}.key="${key}"
set wireless.default_radio${radio}.vif_txpower="${txpower}"
set wireless.default_radio${radio}.ieee80211k='1'
set wireless.default_radio${radio}.time_zone='CST-8'
set wireless.default_radio${radio}.bss_transition='1'
set wireless.default_radio${radio}.wnm_sleep_mode='1'
set wireless.default_radio${radio}.time_advertisement='2'
set wireless.default_radio${radio}.wmm='1'
EOF
	if [ "$bandmode" != "6g" ]; then
		uci -q batch <<EOF
set wireless.default_radio${radio}.ieee80211r='1'
set wireless.default_radio${radio}.mobility_domain='4f57'
set wireless.default_radio${radio}.ft_over_ds='1'
set wireless.default_radio${radio}.ft_psk_generate_local='1'
EOF
	fi
	wifi_config_changed=1
	if [ "$bandmode" = "2g" ]; then
		uci -q batch <<EOF
set wireless.radio${radio}.legacy_rates='1'
set wireless.radio${radio}.sr_enable='1'
set wireless.radio${radio}.etxbfen='1'
EOF
	elif [ "$bandmode" = "5g" ]; then
		uci -q batch <<EOF
set wireless.radio${radio}.background_radar='0'
EOF
	elif [ "$bandmode" = "6g" ]; then
		uci -q batch <<EOF
set wireless.radio${radio}.lpi_enable='0'
EOF
	fi
}

jdc_ax1800_pro_wifi_cfg() {
	configure_wifi 0 149 HE80 23 "$DEFAULT_WIFI_SSID" "$DEFAULT_WIFI_KEY" "$DEFAULT_WIFI_ENC"
	configure_wifi 1 1 HE20 18 "$DEFAULT_WIFI_SSID" "$DEFAULT_WIFI_KEY" "$DEFAULT_WIFI_ENC"
}

jdc_ax6600_wifi_cfg() {
	configure_wifi 0 149 HE80 23 "$DEFAULT_WIFI_SSID" "$DEFAULT_WIFI_KEY" "$DEFAULT_WIFI_ENC"
	configure_wifi 1 1 HE20 18 "$DEFAULT_WIFI_SSID" "$DEFAULT_WIFI_KEY" "$DEFAULT_WIFI_ENC"
	configure_wifi 2 44 HE160 23 "$DEFAULT_WIFI_SSID" "$DEFAULT_WIFI_KEY" "$DEFAULT_WIFI_ENC"
}

redmi_ax5_wifi_cfg() {
	configure_wifi 0 149 HE80 23 "$DEFAULT_WIFI_SSID" "$DEFAULT_WIFI_KEY" "$DEFAULT_WIFI_ENC"
	configure_wifi 1 1 HE20 18 "$DEFAULT_WIFI_SSID" "$DEFAULT_WIFI_KEY" "$DEFAULT_WIFI_ENC"
}

aliyun_ap8220_wifi_cfg() {
	configure_wifi 0 149 HE80 23 "$DEFAULT_WIFI_SSID" "$DEFAULT_WIFI_KEY" "$DEFAULT_WIFI_ENC"
	configure_wifi 1 1 HE20 18 "$DEFAULT_WIFI_SSID" "$DEFAULT_WIFI_KEY" "$DEFAULT_WIFI_ENC"
}

cmcc_rax3000m_wifi_cfg() {
	configure_wifi 0 1 HE20 18 "$DEFAULT_WIFI_SSID" "$DEFAULT_WIFI_KEY" "$DEFAULT_WIFI_ENC"
	configure_wifi 1 149 HE80 23 "$DEFAULT_WIFI_SSID" "$DEFAULT_WIFI_KEY" "$DEFAULT_WIFI_ENC"
}

redmi_ax6_wifi_cfg() {
	configure_wifi 0 149 HE80 23 "$DEFAULT_WIFI_SSID" "$DEFAULT_WIFI_KEY" "$DEFAULT_WIFI_ENC"
	configure_wifi 1 1 HE20 18 "$DEFAULT_WIFI_SSID" "$DEFAULT_WIFI_KEY" "$DEFAULT_WIFI_ENC"
}

qihoo_360v6_wifi_cfg() {
	configure_wifi 0 1 HE20 18 "$DEFAULT_WIFI_SSID" "$DEFAULT_WIFI_KEY" "$DEFAULT_WIFI_ENC"
	configure_wifi 1 149 HE80 23 "$DEFAULT_WIFI_SSID" "$DEFAULT_WIFI_KEY" "$DEFAULT_WIFI_ENC"
}

linksys_mx4x00_wifi_cfg() {
	configure_wifi 0 44 HE80 23 "$DEFAULT_WIFI_SSID" "$DEFAULT_WIFI_KEY" "$DEFAULT_WIFI_ENC"
	configure_wifi 1 1 HE20 18 "$DEFAULT_WIFI_SSID" "$DEFAULT_WIFI_KEY" "$DEFAULT_WIFI_ENC"
	configure_wifi 2 149 HE80 23 "$DEFAULT_WIFI_SSID" "$DEFAULT_WIFI_KEY" "$DEFAULT_WIFI_ENC"
}

gemtek_w1701k_wifi_cfg() {
	configure_wifi7 0 1 EHT20 18 "$DEFAULT_WIFI_SSID" "$DEFAULT_WIFI_KEY" "$DEFAULT_WIFI_ENC"
	configure_wifi7 1 44 EHT160 23 "$DEFAULT_WIFI_SSID" "$DEFAULT_WIFI_KEY" "$DEFAULT_WIFI_ENC"
	configure_wifi7 2 1 EHT320 23 "${DEFAULT_WIFI_SSID}_6G" "$DEFAULT_WIFI_KEY" 'sae'
	if [ "$hotplug_mode" != "1" ] || { radio_in_created 2 && wifi_radio_ready 2; }; then
		local r2_enc=$(uci -q get wireless.default_radio2.encryption)
		local r2_ssid=$(uci -q get wireless.default_radio2.ssid)
		local r2_key=$(uci -q get wireless.default_radio2.key)
		if [ -z "$r2_enc" ] || [ "$r2_enc" = "none" ] || \
			is_default_wifi_config "$r2_enc" "$r2_ssid" "$r2_key"; then
			uci set wireless.radio2.disabled='1'
			wifi_config_changed=1
		fi
	fi
}

link_nn6000_wifi_cfg() {
	configure_wifi 0 149 HE80 23 "$DEFAULT_WIFI_SSID" "$DEFAULT_WIFI_KEY" "$DEFAULT_WIFI_ENC"
	configure_wifi 1 1 HT20 18 "$DEFAULT_WIFI_SSID" "$DEFAULT_WIFI_KEY" "$DEFAULT_WIFI_ENC"
}

zn_m2_wifi_cfg() {
	configure_wifi 0 149 HE80 23 "$DEFAULT_WIFI_SSID" "$DEFAULT_WIFI_KEY" "$DEFAULT_WIFI_ENC"
	configure_wifi 1 1 HT20 18 "$DEFAULT_WIFI_SSID" "$DEFAULT_WIFI_KEY" "$DEFAULT_WIFI_ENC"
}

case "${board_name}" in
jdcloud,ax1800-pro | \
	jdcloud,re-ss-01)
	jdc_ax1800_pro_wifi_cfg
	;;
jdcloud,ax6600 | \
	jdcloud,re-cs-02)
	jdc_ax6600_wifi_cfg
	;;
zn,m2)
	zn_m2_wifi_cfg
	;;
redmi,ax5 | \
	redmi,ax5-jdcloud)
	redmi_ax5_wifi_cfg
	;;
aliyun,ap8220)
	aliyun_ap8220_wifi_cfg
	;;
cmcc,rax3000m)
	cmcc_rax3000m_wifi_cfg
	;;
redmi,ax6 | \
	redmi,ax6-stock)
	redmi_ax6_wifi_cfg
	;;
qihoo,360v6)
	qihoo_360v6_wifi_cfg
	;;
linksys,mx4200v1 | \
	linksys,mx4200v2 | \
	linksys,mx4300 | \
	linksys,homewrk)
	linksys_mx4x00_wifi_cfg
	;;
gemtek,w1701k-ubi)
	gemtek_w1701k_wifi_cfg
	;;
link,nn6000-v2)
	link_nn6000_wifi_cfg
	;;
*)
	exit 0
	;;
esac

if [ "$hotplug_mode" = "1" ]; then
	if [ "$wifi_config_changed" = "1" ]; then
		if ! uci commit wireless; then
			uci -q revert wireless
			exit 1
		fi
	fi
else
	uci commit wireless
	/etc/init.d/network restart
fi
