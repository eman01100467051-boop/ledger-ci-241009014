#!/usr/bin/env bash

failures=0

check_structure() {
  local dir file
  for dir in batches scripts tests/sample_batches; do
    if [[ ! -d "$dir" ]]; then
      echo "[FAIL] Missing directory: $dir" >&2
      failures=$((failures + 1))
    fi
  done
  file="tests/expected_output.txt"
  if [[ ! -f "$file" ]]; then
    echo "[FAIL] Missing file: $file" >&2
    failures=$((failures + 1))
  fi
}

check_scripts() {
  local script first_line
  for script in scripts/*.sh; do
    [[ -e "$script" ]] || continue
    first_line="$(head -n 1 "$script")"
    if [[ "$first_line" != "#!/usr/bin/env bash" && "$first_line" != "#!/bin/bash" ]]; then
      echo "[FAIL] Invalid shebang in $script: $first_line" >&2
      failures=$((failures + 1))
    fi
    if [[ ! -x "$script" ]]; then
      echo "[FAIL] Script is not executable: $script" >&2
      failures=$((failures + 1))
    fi
    if ! bash -n "$script"; then
      echo "[FAIL] Syntax error in $script" >&2
      failures=$((failures + 1))
    fi
  done
}

check_secrets() {
  local matches
  matches="$(grep -rnE --exclude="check_ledger.sh" '(CARD_NUMBER=|CVV=|SECRET_KEY=)' batches/ scripts/ 2>/dev/null || true)"
  if [[ -n "$matches" ]]; then
    echo "[FAIL] Potential secret detected:" >&2
    echo "$matches" >&2
    failures=$((failures + 1))
  fi
}

check_batches() {
  local csv tx_id category status amount extra
  for csv in batches/*.csv; do
    [[ -e "$csv" ]] || continue
    if [[ ! -s "$csv" ]]; then
      echo "[FAIL] Empty CSV file: $csv" >&2
      failures=$((failures + 1))
      continue
    fi
    while IFS=, read -r tx_id category status amount extra; do
      if [[ -z "$tx_id" || -z "$category" || -n "$extra" ]]; then
        echo "[FAIL] Invalid column count in $csv: $tx_id,$category,$status,$amount,$extra" >&2
        failures=$((failures + 1))
      fi
      if [[ ! "$status" =~ ^(APPROVED|DECLINED|FLAGGED)$ ]]; then
        echo "[FAIL] Invalid status '$status' in $csv" >&2
        failures=$((failures + 1))
      fi
      if [[ ! "$amount" =~ ^[0-9]+$ ]]; then
        echo "[FAIL] Invalid amount '$amount' in $csv" >&2
        failures=$((failures + 1))
      fi
    done < "$csv"
  done
}

check_functional_test() {
  if ! diff -u <(./scripts/generate_ledger.sh tests/sample_batches) tests/expected_output.txt; then
    echo "[FAIL] Functional test diff failed!" >&2
    failures=$((failures + 1))
  fi
}

check_structure
check_scripts
check_secrets
check_batches
check_functional_test

if (( failures == 0 )); then
  echo "RESULT: ALL CHECKS PASSED!"
  exit 0
else
  echo "RESULT: $failures CHECK(S) FAILED!" >&2
  exit 1
fi
