#!/bin/bash
# End-to-end test against a running server: bash test/smoke.sh [url]
set -euo pipefail
B=${1:-http://127.0.0.1:8080}
N=$(date +%s)
get() { python3 -c 'import json,sys; v=json.load(sys.stdin)
for k in sys.argv[1].split("."): v=v[int(k)] if isinstance(v,list) else v[k]
print(v)' "$1"; }
call() { curl -sS --fail-with-body -X "$1" "$B$2" -H "Authorization: Bearer ${T:-}" ${3:+-d "$3"}; }
is() { [ "$1" = "$2" ] || { echo "FAIL $3: got '$1', expected '$2'"; exit 1; }; echo "ok   $3"; }

for r in CUSTOMER DISTRIBUTOR; do
  call POST /auth/register "{\"name\":\"$r\",\"email\":\"$r$N@test.com\",\"password\":\"Passw0rd!23\",\"role\":\"$r\"}" >/dev/null
done
C=$(curl -sSf "$B/auth/login" -d "username=CUSTOMER$N@test.com" --data-urlencode 'password=Passw0rd!23' | get access_token)
S=$(curl -sSf "$B/auth/login" -d "username=DISTRIBUTOR$N@test.com" --data-urlencode 'password=Passw0rd!23' | get access_token)

T=$S; is "$(call PUT /auth/me/categories '{"categories":["Furniture"]}' | get supply_categories.0)" Furniture categories
T=$C; R=$(call POST /requirements '{"product_name":"Chairs","category":"Furniture","quantity":100,"location":"Chennai","deadline_days":5,"budget":"200000","description":"mesh"}' | get id)
T=$S; is "$(call GET /requirements/$R | get budget)" None "budget hidden from supplier"
Q=$(call POST /requirements/$R/quotations '{"unit_price":"1850","brand":"Acme","model":"M1","warranty_years":3,"delivery_days":7,"spec_match":"Full"}' | get id)
T=$C; is "$(call GET /requirements/$R/quotations/compare | get recommended_quotation_id)" "$Q" "comparison view"
is "$(call POST /requirements/$R/close | get status)" Closed "close bidding"
is "$(call POST /quotations/$Q/accept | get status)" Accepted "accept procedure"
O=$(call POST /orders "{\"quotation_id\":$Q,\"delivery_address\":\"1 Test Road\"}")
is "$(echo "$O" | get total_payable)" 186480.00 "order totals"
O=$(echo "$O" | get id)
T=$S; call PATCH /orders/$O/status '{"status":"In Progress"}' >/dev/null
is "$(call PATCH /orders/$O/status '{"status":"Delivered"}' | get status)" Delivered "order status"
T=$C; is "$(call POST /orders/$O/review '{"stars":4}' | get stars)" 4 "supplier review"
echo "All checks passed"
