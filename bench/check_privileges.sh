#!/usr/bin/env bash
# Verify effective privileges as the real application users.
set -euo pipefail
DB=shop_lab
HOST=${MYSQL_HOST:-127.0.0.1}
PORT=${MYSQL_PORT:-3306}
connection=(--protocol=tcp -h "$HOST" -P "$PORT")
if [[ -n ${SHOP_SOCKET:-} ]]; then connection=(--protocol=socket -S "$SHOP_SOCKET"); fi
ADMIN=${MYSQL_ADMIN_USER:-root}
clerk_client() { MYSQL_PWD="${SHOP_CLERK_PASSWORD:?}" mysql --no-defaults "${connection[@]}" -u shop_clerk --batch --skip-column-names "$DB" "$@"; }
admin=(mysql ${SHOP_NO_DEFAULTS:+--no-defaults} "${connection[@]}" -u "$ADMIN" "$DB")

analyst_client() { MYSQL_PWD="${SHOP_ANALYST_PASSWORD:?}" mysql --no-defaults "${connection[@]}" -u shop_analyst --batch --skip-column-names "$DB" "$@"; }

pass() { printf 'PASS  %s\n' "$1"; }
fail() { printf 'FAIL  %s\n' "$1" >&2; exit 1; }

[[ "$(analyst_client -e 'SELECT COUNT(*) FROM v_monthly_revenue')" == "12" ]] \
  && pass 'analyst reads reporting view' || fail 'analyst reporting view'
[[ "$(analyst_client -e 'SELECT COUNT(*) FROM v_supplier_database_coverage')" == "4" ]] \
  && pass 'analyst reads supplier coverage view' || fail 'analyst coverage view'
if analyst_client -e 'SELECT COUNT(*) FROM orders' >/dev/null 2>&1; then
  fail 'analyst unexpectedly read base orders'
else
  pass 'analyst cannot read base orders'
fi

clerk_client -e "INSERT INTO v_recent_orders(order_id,customer_id,order_date,status,shipping_city,total_amount) VALUES(999301,101,'2026-12-16 12:00:00','pending','Nanjing',0)" \
  && pass 'clerk inserts through checked view' || fail 'checked insert'
if clerk_client -e "INSERT INTO v_recent_orders(order_id,customer_id,order_date,status,shipping_city,total_amount) VALUES(999302,101,'2024-01-01 12:00:00','pending','Nanjing',0)" >/dev/null 2>&1; then
  fail 'clerk bypassed view CHECK OPTION'
else
  pass 'clerk cannot insert outside checked date range'
fi
if clerk_client -e 'DELETE FROM orders WHERE order_id=999301' >/dev/null 2>&1; then
  fail 'clerk unexpectedly has DELETE'
else
  pass 'clerk has no DELETE on orders'
fi
if clerk_client -e 'SELECT stock_qty FROM products WHERE product_id=203' >/dev/null 2>&1; then
  fail 'clerk unexpectedly read base products'
else
  pass 'clerk cannot read base products'
fi
response=$(clerk_client -e 'CALL sp_place_order(101,203,1,@oid,@status); SELECT @status,@oid')
read -r procedure_status oid <<< "$response"
[[ $oid =~ ^[0-9]+$ ]] || fail 'missing order id'
[[ "$procedure_status" == "placed" ]] \
  && pass 'clerk invokes order procedure; it commits the order' || fail "procedure outcome: $procedure_status"
error=$(clerk_client -e "UPDATE order_items SET quantity=9999 WHERE order_id=$oid AND product_id=203" 2>&1) && fail 'excessive update succeeded'
[[ $error == *"ERROR 1644"* ]] || fail 'expected trigger error 1644'
pass 'trigger rejects excessive quantity update'
"${admin[@]}" -e "DELETE FROM order_items WHERE order_id=$oid; DELETE FROM orders WHERE order_id IN ($oid,999301);"
"${admin[@]}" <<'SQL'
INSERT INTO test_audit_results(test_name,result,details)
VALUES ('11_privileges','PASS','analyst view-only; clerk checked inserts and procedure; denied base tables/DELETE/date bypass')
ON DUPLICATE KEY UPDATE result=VALUES(result),details=VALUES(details),tested_at=CURRENT_TIMESTAMP;
SELECT test_name,result,details,tested_at FROM test_audit_results WHERE test_name='11_privileges';
SQL
