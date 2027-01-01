#!/usr/bin/env bash
set -euo pipefail
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
BASE_PATH="$ROOT/wrt_core"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

STUB_BIN="$WORK/stub-bin"
mkdir -p "$STUB_BIN"
bash "$ROOT/tests/fixtures/uci_stub.sh" "$STUB_BIN/uci"

cat >"$STUB_BIN/ubus" <<'EOF'
#!/usr/bin/env bash
printf 'ubus:%s\n' "$*" >>"$FAKE_UCI_LOG"
exit 0
EOF
chmod +x "$STUB_BIN/ubus"

cat >"$STUB_BIN/jsonfilter" <<'EOF'
#!/usr/bin/env python3
import json, sys
path = sys.argv[sys.argv.index("-i") + 1]
with open(path, "r", encoding="utf-8") as fh:
    data = json.load(fh)
print(data["model"]["id"])
EOF
chmod +x "$STUB_BIN/jsonfilter"

WIFI_HELPER="${WIFI_HELPER:-$BASE_PATH/files/uci-defaults/992_set-wifi-uci.sh}"
BOARD_FILE="$WORK/board_name"
BOARD_JSON="$WORK/board.json"
printf 'jdcloud,re-ss-01\n' >"$BOARD_FILE"
printf '{"model":{"id":"jdcloud,re-ss-01"}}\n' >"$BOARD_JSON"

export FAKE_UCI_STATE="$WORK/uci-state.json"
export FAKE_UCI_LOG="$WORK/uci-events.log"

python3 - "$FAKE_UCI_STATE" <<'PYEOF'
import json, sys
state = {
    "committed": {
        "wireless.radio0.type": "mac80211",
        "wireless.radio0.channel": "auto",
        "wireless.radio0.htmode": "HE80",
        "wireless.radio0.auto_htmode": "HE80",
        "wireless.radio0.channels": "36 40 44 48",
        "wireless.default_radio0.device": "radio0",
        "wireless.default_radio0.ssid": "ImmortalWrt-OtherVendor-5.2G",
        "wireless.default_radio0.encryption": "psk2+ccmp",
        "wireless.default_radio0.key": "12345678",
        "wireless.radio1.type": "mac80211",
        "wireless.radio1.channel": "6",
        "wireless.default_radio1.device": "radio1",
        "wireless.default_radio1.ssid": "UserCustom24G",
        "wireless.default_radio1.encryption": "sae",
        "wireless.default_radio1.key": "mysecretpass",
    },
    "staged": {},
}
with open(sys.argv[1], "w", encoding="utf-8") as fh:
    json.dump(state, fh)
PYEOF
: >"$FAKE_UCI_LOG"
PATH="$STUB_BIN:$PATH" BOARD_NAME_FILE="$BOARD_FILE" BOARD_JSON_FILE="$BOARD_JSON" \
    sh "$WIFI_HELPER" --hotplug radio0
python3 - "$FAKE_UCI_STATE" "$FAKE_UCI_LOG" <<'PYEOF'
import json, sys
with open(sys.argv[1], "r", encoding="utf-8") as fh:
    c = json.load(fh)["committed"]
with open(sys.argv[2], "r", encoding="utf-8") as fh:
    events = [line.strip() for line in fh if line.strip()]
assert c["wireless.radio0.channel"] == "149", c
assert c["wireless.radio0.htmode"] == "HE80", c
assert c["wireless.radio0.txpower"] == "23", c
assert c["wireless.default_radio0.ssid"] == "GG_H2", c
assert c["wireless.default_radio0.key"] == "1111111111", c
assert c["wireless.default_radio0.encryption"] == "psk2+ccmp", c
assert c["wireless.default_radio0.ieee80211k"] == "1", c
assert c["wireless.default_radio0.bss_transition"] == "1", c
assert c["wireless.default_radio0.wnm_sleep_mode"] == "1", c
assert c["wireless.default_radio0.ieee80211r"] == "1", c
assert c["wireless.default_radio0.mobility_domain"] == "4f57", c
assert c["wireless.default_radio0.ft_over_ds"] == "1", c
assert c["wireless.default_radio0.ft_psk_generate_local"] == "1", c
assert "wireless.radio0.auto_htmode" not in c, c
assert "wireless.radio0.channels" not in c, c
assert c["wireless.default_radio1.ssid"] == "UserCustom24G", c
assert c["wireless.default_radio1.key"] == "mysecretpass", c
assert events == ["commit:wireless"], events
PYEOF

python3 - "$FAKE_UCI_STATE" <<'PYEOF'
import json, sys
with open(sys.argv[1], "r", encoding="utf-8") as fh:
    state = json.load(fh)
state["committed"]["wireless.default_radio0.ssid"] = "MyHome5G"
state["committed"]["wireless.default_radio0.key"] = "customkey99"
state["committed"]["wireless.radio1.auto_htmode"] = "HE20"
state["committed"]["wireless.radio1.channels"] = "1 6 11"
state["committed"]["wireless.default_radio1.ssid"] = "ImmortalWrt-OtherVendor-2.4G"
state["committed"]["wireless.default_radio1.encryption"] = "psk2+ccmp"
state["committed"]["wireless.default_radio1.key"] = "12345678"
with open(sys.argv[1], "w", encoding="utf-8") as fh:
    json.dump(state, fh)
PYEOF
: >"$FAKE_UCI_LOG"
PATH="$STUB_BIN:$PATH" BOARD_NAME_FILE="$BOARD_FILE" BOARD_JSON_FILE="$BOARD_JSON" \
    sh "$WIFI_HELPER" --hotplug radio1
python3 - "$FAKE_UCI_STATE" "$FAKE_UCI_LOG" <<'PYEOF'
import json, sys
with open(sys.argv[1], "r", encoding="utf-8") as fh:
    c = json.load(fh)["committed"]
with open(sys.argv[2], "r", encoding="utf-8") as fh:
    events = [line.strip() for line in fh if line.strip()]
assert c["wireless.default_radio0.ssid"] == "MyHome5G", c
assert c["wireless.default_radio0.key"] == "customkey99", c
assert c["wireless.radio1.channel"] == "1", c
assert c["wireless.default_radio1.ssid"] == "GG_H2", c
assert c["wireless.default_radio1.key"] == "1111111111", c
assert c["wireless.default_radio1.ieee80211k"] == "1", c
assert c["wireless.default_radio1.bss_transition"] == "1", c
assert c["wireless.default_radio1.ieee80211r"] == "1", c
assert c["wireless.default_radio1.mobility_domain"] == "4f57", c
assert c["wireless.default_radio1.ft_over_ds"] == "1", c
assert c["wireless.default_radio1.ft_psk_generate_local"] == "1", c
assert "wireless.radio1.auto_htmode" not in c, c
assert "wireless.radio1.channels" not in c, c
assert events == ["commit:wireless"], events
PYEOF

: >"$FAKE_UCI_LOG"
PATH="$STUB_BIN:$PATH" BOARD_NAME_FILE="$BOARD_FILE" BOARD_JSON_FILE="$BOARD_JSON" \
    sh "$WIFI_HELPER" --hotplug
python3 - "$FAKE_UCI_STATE" "$FAKE_UCI_LOG" <<'PYEOF'
import json, sys
c = json.load(open(sys.argv[1], encoding="utf-8"))["committed"]
events = [line.strip() for line in open(sys.argv[2], encoding="utf-8") if line.strip()]
assert events == ["commit:wireless"], events
assert c["wireless.default_radio0.ssid"] == "MyHome5G", c
assert c["wireless.default_radio1.ssid"] == "GG_H2", c
assert c["wireless.default_radio1.key"] == "1111111111", c
PYEOF

: >"$FAKE_UCI_LOG"
if PATH="$STUB_BIN:$PATH" BOARD_NAME_FILE="$BOARD_FILE" BOARD_JSON_FILE="$BOARD_JSON" \
    FAKE_UCI_FAIL_COMMIT=1 sh "$WIFI_HELPER" --hotplug radio1; then
    echo "FAIL: hotplug commit failure exited 0" >&2
    exit 1
fi
python3 - "$FAKE_UCI_STATE" "$FAKE_UCI_LOG" <<'PYEOF'
import json, sys
with open(sys.argv[1], "r", encoding="utf-8") as fh:
    state = json.load(fh)
with open(sys.argv[2], "r", encoding="utf-8") as fh:
    events = [line.strip() for line in fh if line.strip()]
assert state["staged"] == {}, state
assert events == ["commit:wireless", "revert:wireless"], events
PYEOF

python3 - "$FAKE_UCI_STATE" <<'PYEOF'
import json, sys
state = {
    "committed": {
        "wireless.radio0.type": "mac80211",
        "wireless.default_radio0.device": "radio0",
        "wireless.default_radio0.ssid": "OWRT-Fallback-5.2G",
        "wireless.default_radio0.encryption": "psk2+ccmp",
        "wireless.default_radio0.key": "12345678",
    },
    "staged": {},
}
with open(sys.argv[1], "w", encoding="utf-8") as fh:
    json.dump(state, fh)
PYEOF
: >"$FAKE_UCI_LOG"
PATH="$STUB_BIN:$PATH" BOARD_NAME_FILE="$WORK/nonexistent-board-name" BOARD_JSON_FILE="$BOARD_JSON" \
    sh "$WIFI_HELPER" --hotplug radio0
python3 - "$FAKE_UCI_STATE" <<'PYEOF'
import json, sys
with open(sys.argv[1], "r", encoding="utf-8") as fh:
    c = json.load(fh)["committed"]
assert c["wireless.default_radio0.ssid"] == "GG_H2", c
PYEOF

python3 - "$FAKE_UCI_STATE" <<'PYEOF'
import json, sys
state = {
    "committed": {
        "wireless.radio0.type": "mac80211",
        "wireless.default_radio0.device": "radio0",
        "wireless.default_radio0.ssid": "UserKeep5G",
        "wireless.default_radio0.encryption": "psk2+ccmp",
        "wireless.default_radio0.key": "custompass",
        "wireless.radio1.type": "mac80211",
        "wireless.radio1.auto_htmode": "HE20",
        "wireless.radio1.channels": "1 6 11",
        "wireless.default_radio1.device": "radio1",
        "wireless.default_radio1.ssid": "ImmortalWrt",
        "wireless.default_radio1.encryption": "none",
    },
    "staged": {},
}
with open(sys.argv[1], "w", encoding="utf-8") as fh:
    json.dump(state, fh)
PYEOF
: >"$FAKE_UCI_LOG"
cat >"$STUB_BIN/network" <<'EOF'
#!/bin/sh
printf 'network:%s\n' "$*" >>"$FAKE_UCI_LOG"
EOF
chmod +x "$STUB_BIN/network"
STUB_NETWORK=$(printf '%s' "$STUB_BIN/network" | tr '\\' '/')
sed "s|/etc/init.d/network restart|$STUB_NETWORK restart|" "$WIFI_HELPER" >"$WORK/ordinary-helper.sh"
PATH="$STUB_BIN:$PATH" BOARD_NAME_FILE="$BOARD_FILE" BOARD_JSON_FILE="$BOARD_JSON" \
    sh "$WORK/ordinary-helper.sh"
python3 - "$FAKE_UCI_STATE" "$FAKE_UCI_LOG" <<'PYEOF'
import json, sys
with open(sys.argv[1], "r", encoding="utf-8") as fh:
    c = json.load(fh)["committed"]
with open(sys.argv[2], "r", encoding="utf-8") as fh:
    events = [line.strip() for line in fh if line.strip()]
assert c["wireless.default_radio0.ssid"] == "UserKeep5G", c
assert c["wireless.default_radio0.key"] == "custompass", c
assert c["wireless.default_radio1.ssid"] == "GG_H2", c
assert c["wireless.default_radio1.key"] == "1111111111", c
assert c["wireless.default_radio1.ieee80211k"] == "1", c
assert c["wireless.default_radio1.bss_transition"] == "1", c
assert c["wireless.default_radio1.ieee80211r"] == "1", c
assert c["wireless.default_radio1.mobility_domain"] == "4f57", c
assert c["wireless.radio1.auto_htmode"] == "HE20", c
assert c["wireless.radio1.channels"] == "1 6 11", c
assert events == ["commit:wireless", "network:restart"], events
PYEOF

# 上游 mac80211.uc 生成开放网络（encryption=none）时也必须套用 GG_H2 与 802.11k/v/r
python3 - "$FAKE_UCI_STATE" <<'PYEOF'
import json, sys
state = {
    "committed": {
        "wireless.radio0.type": "mac80211",
        "wireless.default_radio0.device": "radio0",
        "wireless.default_radio0.ssid": "OpenWrt",
        "wireless.default_radio0.encryption": "none",
    },
    "staged": {},
}
with open(sys.argv[1], "w", encoding="utf-8") as fh:
    json.dump(state, fh)
PYEOF
: >"$FAKE_UCI_LOG"
PATH="$STUB_BIN:$PATH" BOARD_NAME_FILE="$BOARD_FILE" BOARD_JSON_FILE="$BOARD_JSON" \
    sh "$WORK/ordinary-helper.sh"
python3 - "$FAKE_UCI_STATE" "$FAKE_UCI_LOG" <<'PYEOF'
import json, sys
c = json.load(open(sys.argv[1], encoding="utf-8"))["committed"]
events = [line.strip() for line in open(sys.argv[2], encoding="utf-8") if line.strip()]
assert c["wireless.default_radio0.ssid"] == "GG_H2", c
assert c["wireless.default_radio0.encryption"] == "psk2+ccmp", c
assert c["wireless.default_radio0.key"] == "1111111111", c
assert c["wireless.default_radio0.ieee80211k"] == "1", c
assert c["wireless.default_radio0.bss_transition"] == "1", c
assert c["wireless.default_radio0.ieee80211r"] == "1", c
assert c["wireless.default_radio0.mobility_domain"] == "4f57", c
assert events == ["commit:wireless", "network:restart"], events
PYEOF

# 回归：用户只改密码、保留 GG_H2 SSID 时，重启/hotplug 不得把密码重置回 1111111111
python3 - "$FAKE_UCI_STATE" <<'PYEOF'
import json, sys
state = {
    "committed": {
        "wireless.radio0.type": "mac80211",
        "wireless.default_radio0.device": "radio0",
        "wireless.default_radio0.ssid": "GG_H2",
        "wireless.default_radio0.encryption": "psk2+ccmp",
        "wireless.default_radio0.key": "NewPass888",
        "wireless.radio1.type": "mac80211",
        "wireless.default_radio1.device": "radio1",
        "wireless.default_radio1.ssid": "GG_H2",
        "wireless.default_radio1.encryption": "psk2+ccmp",
        "wireless.default_radio1.key": "AnotherKey7",
    },
    "staged": {},
}
with open(sys.argv[1], "w", encoding="utf-8") as fh:
    json.dump(state, fh)
PYEOF
: >"$FAKE_UCI_LOG"
PATH="$STUB_BIN:$PATH" BOARD_NAME_FILE="$BOARD_FILE" BOARD_JSON_FILE="$BOARD_JSON" \
    sh "$WIFI_HELPER" --hotplug
python3 - "$FAKE_UCI_STATE" "$FAKE_UCI_LOG" <<'PYEOF'
import json, sys
c = json.load(open(sys.argv[1], encoding="utf-8"))["committed"]
events = [line.strip() for line in open(sys.argv[2], encoding="utf-8") if line.strip()]
assert events == [], events
assert c["wireless.default_radio0.ssid"] == "GG_H2", c
assert c["wireless.default_radio0.key"] == "NewPass888", c
assert c["wireless.default_radio1.ssid"] == "GG_H2", c
assert c["wireless.default_radio1.key"] == "AnotherKey7", c
PYEOF

# 回归：WiFi7 机型 hotplug 模式同样不得覆盖用户自定义密码
printf 'gemtek,w1701k-ubi\n' >"$BOARD_FILE"
printf '{"model":{"id":"gemtek,w1701k-ubi"}}\n' >"$BOARD_JSON"
python3 - "$FAKE_UCI_STATE" <<'PYEOF'
import json, sys
state = {
    "committed": {
        "wireless.radio0.type": "mac80211",
        "wireless.radio0.band": "2g",
        "wireless.default_radio0.device": "radio0",
        "wireless.default_radio0.ssid": "GG_H2",
        "wireless.default_radio0.encryption": "psk2+ccmp",
        "wireless.default_radio0.key": "UserWiFi7Pass",
        "wireless.radio1.type": "mac80211",
        "wireless.radio1.band": "5g",
        "wireless.default_radio1.device": "radio1",
        "wireless.default_radio1.ssid": "GG_H2",
        "wireless.default_radio1.encryption": "psk2+ccmp",
        "wireless.default_radio1.key": "1111111111",
        "wireless.radio2.type": "mac80211",
        "wireless.radio2.band": "6g",
        "wireless.default_radio2.device": "radio2",
        "wireless.default_radio2.ssid": "GG_H2_6G",
        "wireless.default_radio2.encryption": "sae",
        "wireless.default_radio2.key": "1111111111",
    },
    "staged": {},
}
with open(sys.argv[1], "w", encoding="utf-8") as fh:
    json.dump(state, fh)
PYEOF
: >"$FAKE_UCI_LOG"
PATH="$STUB_BIN:$PATH" BOARD_NAME_FILE="$BOARD_FILE" BOARD_JSON_FILE="$BOARD_JSON" \
    sh "$WIFI_HELPER" --hotplug radio0 radio1 radio2
python3 - "$FAKE_UCI_STATE" "$FAKE_UCI_LOG" <<'PYEOF'
import json, sys
c = json.load(open(sys.argv[1], encoding="utf-8"))["committed"]
events = [line.strip() for line in open(sys.argv[2], encoding="utf-8") if line.strip()]
assert events == ["commit:wireless"], events
assert c["wireless.default_radio0.key"] == "UserWiFi7Pass", c
assert c["wireless.default_radio1.key"] == "1111111111", c
assert c["wireless.default_radio2.key"] == "1111111111", c
assert c["wireless.radio2.disabled"] == "1", c
PYEOF
echo "PASS: 992_set-wifi-uci.sh hotplug auto-detect, upstream open-network override, GG_H2 + 802.11k/v/r"
echo "PASS: user-changed Wi-Fi password preserved on reboot/hotplug (including WiFi7)"
