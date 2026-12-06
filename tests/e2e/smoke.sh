#!/usr/bin/env bash
# Customer-level checks through the public gateway: browse, check stock, place an order and see
# it confirmed and paid. (The synthetic shopper buys NW-1001..1006; this uses NW-1007.)
# shellcheck source=../../scripts/lib.sh
source "$(dirname "$0")/../../scripts/lib.sh"
trap stop_port_forwards EXIT

port_forward "$GATEWAY_NS" "$GATEWAY_SVC" 18080 80
BASE=http://localhost:18080
wait_http "$BASE/api/products"

log "catalog"
served_by="$(curl -fsS -o /dev/null -D - "$BASE/api/products" | awk 'tolower($1) == "x-served-by:" { print $2 }' | tr -d '\r')"
[[ "$served_by" == catalog ]] || fail "/api/products served by '$served_by'"
count="$(curl -fsS "$BASE/api/products" | python3 -c 'import json,sys; print(len(json.load(sys.stdin)))')"
((count > 0)) || fail "catalog is empty"
pass "$count products, served by catalog"

log "stock"
before="$(curl -fsS "$BASE/api/stock/NW-1007" | python3 -c 'import json,sys; print(json.load(sys.stdin)["available"])')"
pass "NW-1007 available: $before"

log "checkout"
order_id="$(curl -fsS -X POST "$BASE/api/orders" -H 'Content-Type: application/json' \
  -d '{"customer_id":"e2e","items":[{"sku":"NW-1007","quantity":1}]}' |
  python3 -c 'import json,sys; print(json.load(sys.stdin)["order_id"])')"
status=""
for _ in $(seq 1 60); do
  status="$(curl -fsS "$BASE/api/orders/$order_id" | python3 -c 'import json,sys; print(json.load(sys.stdin)["status"])')"
  [[ "$status" == CONFIRMED || "$status" == CANCELLED ]] && break
  sleep 2
done
[[ "$status" == CONFIRMED ]] || fail "order $order_id ended as '$status'"
payment="$(curl -fsS "$BASE/api/payments/$order_id" | python3 -c 'import json,sys; print(json.load(sys.stdin)["status"])')"
[[ "$payment" == CAPTURED ]] || fail "payment for $order_id is '$payment'"
pass "order $order_id CONFIRMED, payment CAPTURED"
