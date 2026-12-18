#!/usr/bin/env bash
set -euo pipefail
export PATH="/usr/local/bin:/usr/bin:/bin"

# خواندن فایل .env از کنار خود اسکریپت
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ENV_FILE="${SCRIPT_DIR}/.env"

if [[ ! -f "${ENV_FILE}" ]]; then
    echo "Error: .env file not found at ${ENV_FILE}" >&2
    exit 1
fi

set -a
# shellcheck source=/dev/null
source "${ENV_FILE}"
set +a

# بررسی متغیرهای اجباری
: "${TELEGRAM_BOT_TOKEN:?TELEGRAM_BOT_TOKEN is not set in .env}"
: "${TELEGRAM_CHAT_ID:?TELEGRAM_CHAT_ID is not set in .env}"

# تنظیمات با مقادیر پیش‌فرض (قابل تغییر در .env)
LIGHTNING_DIR="${LIGHTNING_DIR:-${HOME}/.lightning}"
NETWORK="${NETWORK:-bitcoin}"
NODE_NAME="${NODE_NAME:-$(hostname)}"
BACKUP_FILE="${BACKUP_FILE:-${LIGHTNING_DIR}/${NETWORK}/emergency.recover}"

# بررسی نصب بودن ابزارهای مورد نیاز
for cmd in curl jq; do
    if ! command -v "${cmd}" >/dev/null 2>&1; then
        echo "Error: Required command '${cmd}' not found." >&2
        exit 1
    fi
done

if [[ ! -f "${BACKUP_FILE}" ]]; then
    echo "Error: Backup file not found at ${BACKUP_FILE}" >&2
    exit 1
fi

DATE_STR="$(date -u '+%Y-%m-%d')"
SAFE_NODE_NAME="${NODE_NAME//[^a-zA-Z0-9._-]/_}"

# دریافت تعداد کانال‌های فعال (در صورت خطا، بکاپ همچنان ارسال می‌شود)
if command -v lightning-cli >/dev/null 2>&1 && CHANS_RAW="$(lightning-cli --lightning-dir="${LIGHTNING_DIR}" --network="${NETWORK}" listpeerchannels 2>/dev/null)"; then
    CHANS="$(printf '%s' "${CHANS_RAW}" | jq '[.channels[] | select(.state=="CHANNELD_NORMAL")] | length' 2>/dev/null || echo "N/A")"
else
    CHANS="N/A"
fi

CAPTION="⚡ CLN Emergency Backup
Node: ${NODE_NAME}
Date (UTC): ${DATE_STR}
Active Channels: ${CHANS}"

curl -fsS -F "chat_id=${TELEGRAM_CHAT_ID}" \
     -F "document=@${BACKUP_FILE};filename=emergency-${SAFE_NODE_NAME}-${DATE_STR}.recover" \
     -F "caption=${CAPTION}" \
     "https://api.telegram.org/bot${TELEGRAM_BOT_TOKEN}/sendDocument" > /dev/null

echo "[${DATE_STR}] Backup sent successfully (Active Channels: ${CHANS})."
