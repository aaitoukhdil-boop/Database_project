#!/usr/bin/env bash
# Use a dedicated course server. Full and quick replace the project tables.
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p results
client=(mysql --default-character-set=utf8mb4 -u "${MYSQL_ADMIN_USER:-root}")
if [[ -n ${SHOP_SOCKET:-} ]]; then
  client=(mysql ${SHOP_NO_DEFAULTS:+--no-defaults} "${client[@]:1}" --protocol=socket -S "$SHOP_SOCKET")
else
  client+=(--protocol=tcp -h "${MYSQL_HOST:-127.0.0.1}" -P "${MYSQL_PORT:-3306}")
fi
run_sql() { echo ">> $1"; "${client[@]}" < "$1"; }
demo() {
  local errors
  errors=$(mktemp results/demo.XXXXXXXX)
  "${client[@]}" --force < "$1" 2>"$errors"
  if [[ $(awk '/^ERROR /{print $2}' "$errors" | paste -sd, -) != "$2" ]]; then
    cat "$errors" >&2
    rm -f "$errors"
    exit 1
  fi
  rm -f "$errors"
}
check_results() {
  "${client[@]}" --table < 07_selfcheck.sql | tee results/selfcheck.txt
  [[ $(grep -c '| PASS ' results/selfcheck.txt) == 30 ]] && ! grep -q FAIL results/selfcheck.txt
}
setup_access() {
  python3 - <<'PY' | "${client[@]}"
import os, pathlib,re
sql=pathlib.Path("05b_privileges.sql").read_text()
for role in ("CLERK","ANALYST"):
    value=os.environ["SHOP_"+role+"_PASSWORD"]
    if not re.fullmatch(r"[A-Za-z0-9@#%_!+=.-]{16,100}",value):
        raise SystemExit("Use 16-100 letters, digits or @#%_!+=.-")
    sql=sql.replace("REPLACE_WITH_SECURE_"+role+"_PASSWORD",value)
print(sql)
PY
}
verify() {
  "${client[@]}" --table < 10_regression_tests.sql | tee results/regression_tests.txt
  bash bench/check_privileges.sh | tee results/privileges.txt
  bash bench/check_concurrency.sh | tee results/concurrency.txt
  check_results
}
case ${1:-check} in
  quick) run_sql 01_schema.sql; run_sql 02_seed_base.sql ;;
  check) check_results ;;
  access) setup_access ;;
  verify) verify ;;
  full)
    : "${SHOP_CLERK_PASSWORD:?}" "${SHOP_ANALYST_PASSWORD:?}"
    for f in 01_schema.sql 02_seed_base.sql 03_generate_bulk.sql 04_analysis.sql; do run_sql "$f"; done
    demo 05_views.sql 1369,1369,1288
    run_sql 06_performance.sql
    demo 08_triggers.sql 1644
    run_sql 09_procedures.sql
    setup_access
    verify ;;
  *) echo 'Usage: ./run_all.sh quick|check|full|access|verify' >&2; exit 2 ;;
esac
