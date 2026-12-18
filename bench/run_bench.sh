#!/usr/bin/env bash
# ============================================================================
# bench/run_bench.sh - wall-clock benchmark for the report's performance section
#
# Usage:
#   ./run_bench.sh before 5    # indexes dropped, 5 runs per query
#   ./run_bench.sh after  5    # indexes present, 5 runs per query
#
# Credentials come from ~/.my.cnf (see README). Nothing is hard-coded here.
# ============================================================================
set -euo pipefail

STATE=${1:-after}
RUNS=${2:-5}
DB=${DB:-shop_lab}
MYSQLD=(mysql --defaults-file="$HOME/.my.cnf" --batch --skip-column-names "$DB")

here=$(cd "$(dirname "$0")" && pwd)

if [[ "$STATE" == "before" ]]; then
  echo ">> dropping performance indexes"
  "${MYSQLD[@]}" < "$here/drop_indexes.sql"
fi

measure() {
  local name="$1" sql="$2"
  local -a ms=()
  local i t0 t1
  # one untimed warm-up run so every measurement starts from a comparable
  # buffer-pool state
  "${MYSQLD[@]}" -e "$sql" > /dev/null
  for ((i = 0; i < RUNS; i++)); do
    t0=$(date +%s%N)
    "${MYSQLD[@]}" -e "$sql" > /dev/null
    t1=$(date +%s%N)
    ms+=($(( (t1 - t0) / 1000000 )))
  done
  local sorted
  sorted=$(printf '%s\n' "${ms[@]}" | sort -n)
  local median min max
  median=$(printf '%s\n' "$sorted" | awk -v n="$RUNS" 'NR==int((n+1)/2){print; exit}')
  min=$(printf '%s\n' "$sorted" | head -1)
  max=$(printf '%s\n' "$sorted" | tail -1)
  printf '%-42s median %6s ms   (min %s, max %s, n=%s)\n' "$name" "$median" "$min" "$max" "$RUNS"
}

echo ">> state=$STATE runs=$RUNS db=$DB"
printf '%-42s %s\n' "query" "result"

measure "client/server round-trip (SELECT 1)" "SELECT 1"

measure "P1 customer history" \
  "SELECT order_id, order_date, status, total_amount FROM orders WHERE customer_id = 1005 ORDER BY order_date DESC LIMIT 10"

measure "P2 month range" \
  "SELECT COUNT(*), ROUND(SUM(total_amount),2) FROM orders WHERE order_date >= '2026-12-01' AND order_date < '2027-01-01'"

measure "P3 revenue per product" \
  "SELECT product_id, ROUND(SUM(line_total),2) FROM order_items GROUP BY product_id ORDER BY 2 DESC LIMIT 10"

measure "P4 expensive lines" \
  "SELECT COUNT(*) FROM order_items WHERE line_total > 500"

measure "P5 category price band" \
  "SELECT product_id, product_name, unit_price FROM products WHERE category_id = 8 AND product_id <= 406 AND unit_price BETWEEN 40 AND 100 ORDER BY unit_price"

measure "P6a IN subquery" \
  "SELECT COUNT(DISTINCT customer_id) FROM orders WHERE order_id IN (SELECT order_id FROM order_items WHERE product_id = 201)"

measure "P6b EXISTS subquery" \
  "SELECT COUNT(*) FROM (SELECT DISTINCT o.customer_id FROM orders o WHERE EXISTS (SELECT 1 FROM order_items oi WHERE oi.order_id = o.order_id AND oi.product_id = 201)) x"

measure "P6c JOIN rewrite" \
  "SELECT COUNT(DISTINCT o.customer_id) FROM orders o JOIN order_items oi ON oi.order_id = o.order_id WHERE oi.product_id = 201"

measure "P7a correlated aggregate" \
  "SELECT COUNT(*) FROM customers c WHERE (SELECT COALESCE(SUM(oi.line_total),0) FROM orders o JOIN order_items oi ON oi.order_id = o.order_id WHERE o.customer_id = c.customer_id) > 100000"

measure "P7b CTE rewrite" \
  "WITH spend AS (SELECT c.customer_id, COALESCE(SUM(oi.line_total),0) AS total_spend FROM customers c LEFT JOIN orders o ON o.customer_id = c.customer_id LEFT JOIN order_items oi ON oi.order_id = o.order_id GROUP BY c.customer_id) SELECT COUNT(*) FROM spend WHERE total_spend > 100000"

measure "P8a UNION" \
  "SELECT COUNT(*) FROM (SELECT customer_id FROM orders WHERE order_date >= '2026-01-01' UNION SELECT customer_id FROM orders WHERE status = 'delivered') u"

measure "P8b UNION ALL" \
  "SELECT COUNT(*) FROM (SELECT customer_id FROM orders WHERE order_date >= '2026-01-01' UNION ALL SELECT customer_id FROM orders WHERE status = 'delivered') ua"

measure "P9 analytical view" \
  "SELECT * FROM v_monthly_revenue ORDER BY month"

echo ">> done. Paste these medians into report section 4."
