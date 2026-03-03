#!/usr/bin/env bash

set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
PKI="$ROOT/pki"
OUT="$ROOT/out"
BIN="$ROOT/bin"

mkdir -p "$PKI" "$OUT"

# Clean old material (keep bin/)
rm -f "$PKI"/*.pem "$PKI"/*.der "$PKI"/*.key "$PKI"/*.csr "$PKI"/*.srl "$PKI"/*.ext

cd "$PKI"

# Root (pathlen=0)
openssl genrsa -out root.key 2048
openssl req -x509 -new -key root.key -sha256 -days 3650 -out root.pem \
  -subj "/CN=Report Root CA" \
  -addext "basicConstraints=critical,CA:TRUE,pathlen:0" \
  -addext "keyUsage=critical,keyCertSign,cRLSign"
openssl x509 -in root.pem -outform der -out root.der

# Intermediate baseline (pathlen=0)
openssl genrsa -out int.key 2048
openssl req -new -key int.key -out int.csr -subj "/CN=Report Intermediate CA"
cat > int.ext <<'EOF'
basicConstraints = critical, CA:TRUE, pathlen:0
keyUsage = critical, keyCertSign, cRLSign
subjectKeyIdentifier = hash
authorityKeyIdentifier = keyid:always
EOF
openssl x509 -req -in int.csr -CA root.pem -CAkey root.key -CAcreateserial \
  -out int.pem -days 3650 -sha256 -extfile int.ext
openssl x509 -in int.pem -outform der -out int.der

# Intermediate huge (huge pathLenConstraint)
cat > int_huge.ext <<'EOF'
basicConstraints = critical, CA:TRUE, pathlen:452312848583266388373324160190187140051835877600158453279131187530910662655
keyUsage = critical, keyCertSign, cRLSign
subjectKeyIdentifier = hash
authorityKeyIdentifier = keyid:always
EOF
openssl x509 -req -in int.csr -CA root.pem -CAkey root.key -CAcreateserial \
  -out int_huge.pem -days 3650 -sha256 -extfile int_huge.ext
openssl x509 -in int_huge.pem -outform der -out int_huge.der

# SubCA (signed by baseline intermediate)
openssl genrsa -out sub.key 2048
openssl req -new -key sub.key -out sub.csr -subj "/CN=Report SubCA"
cat > sub.ext <<'EOF'
basicConstraints = critical, CA:TRUE
keyUsage = critical, keyCertSign, cRLSign
subjectKeyIdentifier = hash
authorityKeyIdentifier = keyid:always
EOF
openssl x509 -req -in sub.csr -CA int.pem -CAkey int.key -CAcreateserial \
  -out sub.pem -days 3650 -sha256 -extfile sub.ext
openssl x509 -in sub.pem -outform der -out sub.der

# Leaf (signed by SubCA)
openssl genrsa -out leaf.key 2048
openssl req -new -key leaf.key -out leaf.csr -subj "/CN=Report Leaf"
cat > leaf.ext <<'EOF'
basicConstraints = CA:FALSE
keyUsage = critical, digitalSignature, keyEncipherment
extendedKeyUsage = serverAuth, clientAuth
subjectAltName = @alt_names

[alt_names]
DNS.1 = localhost
IP.1 = 127.0.0.1
EOF
openssl x509 -req -in leaf.csr -CA sub.pem -CAkey sub.key -CAcreateserial \
  -out leaf_from_sub.pem -days 825 -sha256 -extfile leaf.ext
openssl x509 -in leaf_from_sub.pem -outform der -out leaf_from_sub.der

cd "$ROOT"

# Run BoringSSL harness (baseline)
"$BIN/verify_chain_custom" \
  "$PKI/root.der" "$PKI/int.der" "$PKI/sub.der" "$PKI/leaf_from_sub.der" \
  > "$OUT/boringssl_baseline.txt" 2>&1 || true

# Run BoringSSL harness (huge)
"$BIN/verify_chain_custom" \
  "$PKI/root.der" "$PKI/int_huge.der" "$PKI/sub.der" "$PKI/leaf_from_sub.der" \
  > "$OUT/boringssl_huge.txt" 2>&1 || true

# OpenSSL verify baseline
openssl verify \
  -CAfile "$PKI/root.pem" -untrusted "$PKI/sub.pem" -untrusted "$PKI/int.pem" \
  "$PKI/leaf_from_sub.pem" \
  > "$OUT/openssl_baseline.txt" 2>&1 || true

# OpenSSL verify huge
openssl verify \
  -CAfile "$PKI/root.pem" -untrusted "$PKI/sub.pem" -untrusted "$PKI/int_huge.pem" \
  "$PKI/leaf_from_sub.pem" \
  > "$OUT/openssl_huge.txt" 2>&1 || true

{
  echo "=== BoringSSL baseline ==="
  grep -E "verify ok=|verify error=" -n "$OUT/boringssl_baseline.txt" || true
  echo
  echo "=== BoringSSL huge ==="
  grep -E "verify ok=|verify error=" -n "$OUT/boringssl_huge.txt" || true
  echo
  echo "=== OpenSSL baseline ==="
  cat "$OUT/openssl_baseline.txt"
  echo
  echo "=== OpenSSL huge ==="
  cat "$OUT/openssl_huge.txt"
} > "$OUT/summary.txt"

echo "Wrote outputs to $OUT"
echo "Summary: $OUT/summary.txt"
