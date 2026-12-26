#!/bin/bash
# mac-cleanup の調査スクリプトが、残すものを見分け、前後の数値を正しく比べ、何も変更しないかを検証する

set -uo pipefail

TEST_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT_DIR="$(cd "${TEST_DIR}/../.." && pwd)"
SURVEY="${ROOT_DIR}/shared/ai/skills/mac-cleanup/scripts/survey.py"
WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT

failures=0

check() {
  if [[ "$2" == *"$3"* ]]; then
    printf '  ok   %s\n' "$1"
  else
    failures=$((failures + 1))
    printf '  FAIL %s\n     -> %s\n' "$1" "$2"
  fi
}

cat > "${WORK}/before.json" <<'JSON'
{"cpu_idle": 70.0, "mem_free": 38, "compressed": 6442450944, "swap": 11811160064, "disk_free": 60129542144, "disk_used": 87}
JSON
cat > "${WORK}/after.json" <<'JSON'
{"cpu_idle": 80.5, "mem_free": 46, "compressed": 5368709120, "swap": 6442450944, "disk_free": 76235669504, "disk_used": 84}
JSON
table="$(python3 "${SURVEY}" compare "${WORK}/before.json" "${WORK}/after.json")"
check "CPU の差" "${table}" "| CPU の空き | 70.0% | 80.5% | +10.5pt |"
check "メモリの差" "${table}" "| メモリの空き | 38% | 46% | +8pt |"
check "スワップの差" "${table}" "| スワップ使用量 | 11.0GB | 6.0GB | -5.0GB |"
check "ストレージの差" "${table}" "| ストレージの空き | 56.0GB | 71.0GB | +15.0GB |"

P="${WORK}/Program"
mkdir -p "${P}/app/build/Build" "${P}/app/node_modules/x/node_modules" "${P}/infra/.terraform/providers" "${P}/asr/.build/models" "${P}/app/src"
dd if=/dev/zero of="${P}/app/build/Build/big" bs=1024 count=2048 2>/dev/null
touch "${P}/app/build/App.ipa" "${P}/infra/.terraform/terraform.tfstate" "${P}/app/node_modules/x/node_modules/y"
before="$(find "${P}" | sort | xargs ls -ld)"
projects="$(python3 "${SURVEY}" projects "${P}" --min-mb 0)"
after="$(find "${P}" | sort | xargs ls -ld)"
check "ipa を残すものに出す" "$(grep 'app/build' <<<"${projects}")" "App.ipa"
check "tfstate を残すものに出す" "$(grep '.terraform' <<<"${projects}")" "terraform.tfstate"
check "モデルを残すものに出す" "$(grep 'asr/.build' <<<"${projects}")" "models"
check "入れ子は1回だけ数える" "$(grep -c node_modules <<<"${projects}")" "1"
check "ソースは出さない" "$(grep -c 'app/src' <<<"${projects}")" "0"
check "ファイルを変えない" "$([[ "${before}" == "${after}" ]] && echo same)" "same"
check "小さいものは省く" "$(python3 "${SURVEY}" projects "${P}" --min-mb 1 | grep -c '^| /')" "1"

[[ "${failures}" -eq 0 ]]
