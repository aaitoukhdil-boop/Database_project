#!/usr/bin/env bash
# Two independent sessions each request 50 of product 203 (70 in stock).
# Exactly one should succeed; the other should report only 20 remaining.
# Set SHOP_CLERK_PASSWORD to the password chosen in 05b_privileges.sql.
set -euo pipefail
HOST=${MYSQL_HOST:-127.0.0.1}
PORT=${MYSQL_PORT:-3306}
connection=(--protocol=tcp -h "$HOST" -P "$PORT")
if [[ -n ${SHOP_SOCKET:-} ]]; then connection=(--protocol=socket -S "$SHOP_SOCKET"); fi
ADMIN=${MYSQL_ADMIN_USER:-root}
DB=shop_lab
: "${SHOP_CLERK_PASSWORD:?set SHOP_CLERK_PASSWORD to the clerk password}"
m_client() { MYSQL_PWD="${SHOP_CLERK_PASSWORD:?}" mysql --no-defaults "${connection[@]}" -u shop_clerk --batch --skip-column-names "$DB" "$@"; }
admin=(mysql ${SHOP_NO_DEFAULTS:+--no-defaults} "${connection[@]}" -u "$ADMIN" "$DB")
stock=$("${admin[@]}" -Nse 'SELECT stock_qty FROM products WHERE product_id=203')
[[ $stock == 70 ]] || { echo 'Expected fixture stock 70' >&2; exit 1; }
l1=$(mktemp results/session.XXXXXXXX)
l2=$(mktemp results/session.XXXXXXXX)
trap 'rm -f "$l1" "$l2"' EXIT
m_client -e 'CALL sp_place_order(101,203,50,@oid,@status); SELECT @status,@oid;' > "$l1" & p1=$!
m_client -e 'CALL sp_place_order(102,203,50,@oid,@status); SELECT @status,@oid;' > "$l2" & p2=$!
wait "$p1"
wait "$p2"
printf 'Session A: '; cat "$l1"
printf 'Session B: '; cat "$l2"
read -r a first < "$l1"
read -r b second < "$l2"
if [[ $a == placed && $b == rejected:* ]]; then oid=$first
elif [[ $b == placed && $a == rejected:* ]]; then oid=$second
else echo 'Expected one placement and one rejection' >&2; exit 1; fi
[[ $oid =~ ^[0-9]+$ ]]
[[ "$("${admin[@]}" --batch --skip-column-names -e 'SELECT stock_qty FROM products WHERE product_id=203')" == 20 ]] \
  && echo 'PASS  stock remains 20; no overselling under concurrent requests' \
  || { echo 'FAIL: stock mismatch' >&2; exit 1; }
"${admin[@]}" -e "DELETE FROM order_items WHERE order_id=$oid; DELETE FROM orders WHERE order_id=$oid;"
[[ $("${admin[@]}" -Nse 'SELECT stock_qty FROM products WHERE product_id=203') == 70 ]]
"${admin[@]}" <<'SQL'
INSERT INTO test_audit_results(test_name,result,details)
VALUES ('12_concurrency','PASS','two sessions requesting 50 of stock 70: one placed, one rejected; final stock 20')
ON DUPLICATE KEY UPDATE result=VALUES(result),details=VALUES(details),tested_at=CURRENT_TIMESTAMP;
SELECT test_name,result,details,tested_at FROM test_audit_results WHERE test_name='12_concurrency';
SQL
