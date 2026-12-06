#!/usr/bin/env bash

set -Eeuo pipefail

: "${IMAGE_TAG:?IMAGE_TAG is required}"

SERVICES=(user-service product-service cart-service order-service frontend)

CONTEXT="kind-adaptiveops"
NAMESPACE="default"
BASE_URL="http://127.0.0.1:18081"
PROMETHEUS_URL="http://127.0.0.1:19090/api/v1/query"

STATE_DIR="release-state"
SNAPSHOT="$STATE_DIR/previous-images.tsv"

PF_PID=""
PROM_PF_PID=""
DEPLOY_STARTED=0

mkdir -p "$STATE_DIR"
: > "$SNAPSHOT"

kube() {
    kubectl --context "$CONTEXT" -n "$NAMESPACE" "$@"
}

container_name() {
    if [[ "$1" == "frontend" ]]; then
        echo "adaptiveops-automated-e-commerce-frontend"
    else
        echo "$1"
    fi
}

stop_forward() {
    if [[ -n "$PF_PID" ]]; then
        kill "$PF_PID" 2>/dev/null || true
        wait "$PF_PID" 2>/dev/null || true
        PF_PID=""
    fi
    if [[ -n "$PROM_PF_PID" ]]; then
        kill "$PROM_PF_PID" 2>/dev/null || true
        wait "$PROM_PF_PID" 2>/dev/null || true
        PROM_PF_PID=""
    fi
}

start_forward() {
    stop_forward

    kubectl --context "$CONTEXT" \
        -n traefik port-forward \
        --address 127.0.0.1 \
        svc/traefik 18081:80 \
        > "$STATE_DIR/port-forward.log" 2>&1 &

    PF_PID=$!

    for attempt in {1..30}; do
        if ! kill -0 "$PF_PID" 2>/dev/null; then
            cat "$STATE_DIR/port-forward.log"
            return 1
        fi

        if grep -q "Forwarding from 127.0.0.1:18081" \
            "$STATE_DIR/port-forward.log"; then
            return 0
        fi

        sleep 1
    done

    cat "$STATE_DIR/port-forward.log"
    return 1
}

start_prom_forward() {
    if [[ -n "$PROM_PF_PID" ]]; then
        kill "$PROM_PF_PID" 2>/dev/null || true
        wait "$PROM_PF_PID" 2>/dev/null || true
        PROM_PF_PID=""
    fi

    kubectl --context "$CONTEXT" \
        -n monitoring port-forward \
        --address 127.0.0.1 \
        svc/prometheus 19090:9090 \
        > "$STATE_DIR/prom-port-forward.log" 2>&1 &

    PROM_PF_PID=$!

    for attempt in {1..30}; do
        if ! kill -0 "$PROM_PF_PID" 2>/dev/null; then
            cat "$STATE_DIR/prom-port-forward.log"
            return 1
        fi

        if grep -q "Forwarding from 127.0.0.1:19090" \
            "$STATE_DIR/prom-port-forward.log"; then
            return 0
        fi

        sleep 1
    done

    cat "$STATE_DIR/prom-port-forward.log"
    return 1
}

rollback() {
    echo "===== AUTOMATIC ROLLBACK STARTED ====="

    local failed=0

    while IFS=$'\t' read -r service container image; do
        echo "Restoring $service to $image"

        if ! kube --request-timeout=20s set image \
            "deployment/$service" \
            "$container=$image"; then
            failed=1
        fi
    done < "$SNAPSHOT"

    for service in "${SERVICES[@]}"; do
        if ! kube rollout status \
            "deployment/$service" \
            --timeout=120s; then
            failed=1
        fi
    done

    while IFS=$'\t' read -r service container image; do
        if ! restored=$(kube --request-timeout=20s \
            get deployment "$service" \
            -o "jsonpath={.spec.template.spec.containers[?(@.name==\"$container\")].image}"); then
            failed=1
        elif [[ "$restored" != "$image" ]]; then
            failed=1
        fi
    done < "$SNAPSHOT"

    echo "===== VERIFYING RECOVERY ====="

    if ! start_forward; then
        failed=1
    elif ! python3 -u ci/smoke_test.py "$BASE_URL"; then
        failed=1
    fi

    if [[ "$failed" -eq 0 ]]; then
        echo "===== AUTOMATIC ROLLBACK SUCCESSFUL ====="
        return 0
    fi

    echo "===== ROLLBACK FAILED: MANUAL ATTENTION REQUIRED ====="
    return 1
}

finish() {
    local result=$?

    trap - EXIT
    set +e

    if [[ "$result" -ne 0 && "$DEPLOY_STARTED" -eq 1 ]]; then
        rollback
    fi

    stop_forward

    exit "$result"
}

trap finish EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

echo "===== SAVING CURRENT APPLICATION VERSION ====="

for service in "${SERVICES[@]}"; do
    container=$(container_name "$service")

    image=$(kube --request-timeout=20s \
        get deployment "$service" \
        -o "jsonpath={.spec.template.spec.containers[?(@.name==\"$container\")].image}")

    if [[ -z "$image" ]]; then
        echo "Could not identify previous image for $service"
        exit 1
    fi

    printf '%s\t%s\t%s\n' \
        "$service" "$container" "$image" >> "$SNAPSHOT"

    echo "$service: $image"
done

echo "===== VERIFYING EXISTING APPLICATION ====="

start_forward
python3 -u ci/smoke_test.py "$BASE_URL"

echo "===== DEPLOYING NEW VERSION ====="

DEPLOY_STARTED=1

for service in "${SERVICES[@]}"; do
    container=$(container_name "$service")
    image="adaptiveops/$service:$IMAGE_TAG"

    echo "Deploying $image"

    kube --request-timeout=20s set image \
        "deployment/$service" \
        "$container=$image"
done

echo "===== WAITING FOR ROLLOUT ====="

for service in "${SERVICES[@]}"; do
    kube rollout status \
        "deployment/$service" \
        --timeout=120s
done

echo "===== POST-DEPLOYMENT VERIFICATION ====="

python3 -u ci/smoke_test.py "$BASE_URL"

echo "===== PROMETHEUS METRICS VALIDATION ====="

sleep 6
start_prom_forward
PROMETHEUS_URL="$PROMETHEUS_URL" python3 -u ci/check_metrics.py

if [[ "${SIMULATE_POST_DEPLOY_FAILURE:-false}" == "true" ]]; then
    echo "DEMO: Simulating post-deployment verification failure"
    exit 1
fi

echo "===== DEPLOYMENT SUCCESSFUL ====="

kube get deployments

DEPLOY_STARTED=0

