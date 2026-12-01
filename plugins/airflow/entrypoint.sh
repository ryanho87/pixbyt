#!/usr/bin/env bash
set -euo pipefail
if [[ -n ${AIRFLOW_DATABASE_SQL_ALCHEMY_CONN:-} ]]; then
    export AIRFLOW__DATABASE__SQL_ALCHEMY_CONN="${AIRFLOW__DATABASE__SQL_ALCHEMY_CONN:-$AIRFLOW_DATABASE_SQL_ALCHEMY_CONN}"
fi
airflow=/project/.meltano/utilities/airflow/venv/bin/airflow
case ${1:-} in
    airflow) shift; exec "$airflow" "$@" ;;
    serve) ;;
    *) exec /venv/bin/meltano "$@" ;;
esac

# These processes share one lifecycle and one ephemeral task-token signing key.
export AIRFLOW__API_AUTH__JWT_SECRET="${AIRFLOW__API_AUTH__JWT_SECRET:-$(python -c 'import secrets; print(secrets.token_hex(32))')}"
pids=()
stop() {
    trap - TERM INT EXIT
    kill -TERM "${pids[@]}" 2>/dev/null || true
    wait || true
}
trap stop EXIT
trap 'exit 143' TERM
trap 'exit 130' INT
"$airflow" api-server --apps execution &
pids+=("$!")
"$airflow" dag-processor &
pids+=("$!")
"$airflow" scheduler --skip-serve-logs &
pids+=("$!")
wait -n "${pids[@]}" || exit $?
exit 1
