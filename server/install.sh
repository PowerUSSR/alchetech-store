#!/bin/bash
# Установка серверной части магазина «АлХиТех Приложения».
# Ничего не трогает в nginx, xray и FASTPANEL: файлы кладутся в уже
# раздаваемую папку /opt/matrix/dl/store/.
set -e
REPO=https://raw.githubusercontent.com/PowerUSSR/alchetech-store/main/server
BASE=/opt/matrix/store
DL=/opt/matrix/dl

test -d "$DL" || { echo "НЕТ ПАПКИ $DL — остановился"; exit 1; }
mkdir -p "$BASE" "$DL/store/apk"

echo "== скачиваю store.py"
curl -fsSL "$REPO/store.py" -o "$BASE/store.py.new"
python3 -c "import ast,sys;ast.parse(open(sys.argv[1]).read())" "$BASE/store.py.new"
[ -f "$BASE/store.py" ] && cp "$BASE/store.py" "$BASE/store.py.bak-$(date +%F-%H%M)"
mv "$BASE/store.py.new" "$BASE/store.py"
chmod 755 "$BASE/store.py"

echo "== таймер раз в 5 минут"
cat > /etc/systemd/system/alchetech-store-sync.service <<UNIT
[Unit]
Description=АлХиТех Приложения: обновить каталог магазина
After=network-online.target

[Service]
Type=oneshot
ExecStart=/usr/bin/python3 $BASE/store.py sync
UNIT

cat > /etc/systemd/system/alchetech-store-sync.timer <<UNIT
[Unit]
Description=АлХиТех Приложения: каталог раз в 5 минут

[Timer]
OnBootSec=2min
OnUnitActiveSec=5min

[Install]
WantedBy=timers.target
UNIT

systemctl daemon-reload
systemctl enable --now alchetech-store-sync.timer

echo "== первый запуск"
systemctl start alchetech-store-sync.service
journalctl -u alchetech-store-sync.service -n 15 --no-pager -o cat
python3 "$BASE/store.py" status

echo "== проверка из интернета"
URL=https://chatcoop.a-vago.ru/dl/vw33759ty1ulx9y1gc4p/store/store.json
CODE=$(curl -s -o /dev/null -w '%{http_code}' "$URL")
echo "store.json: $CODE"
[ "$CODE" = "200" ] && echo "ГОТОВО" || echo "ВНИМАНИЕ: ожидался код 200 — пришлите этот вывод Claude"
