# BoringSSL X.509 pathLenConstraint Divergence

## Summary

This research demonstrates a validation divergence between BoringSSL and OpenSSL
when processing large ASN.1 INTEGER values in the X.509 basicConstraints
pathLenConstraint field.

Under specific conditions, BoringSSL accepts a certificate chain that
OpenSSL correctly rejects due to a path length constraint violation.

## Impact

This may lead to inconsistent certificate validation behavior across
different TLS stacks in enterprise or private PKI environments.

## Structure

- `report/` — Reproduction lab and test materials
- `report/reproduce.sh` — End-to-end reproduction script
- `report/src/` — Verification and helper tools
- `report/pki/` — Generated certificate chain
- `report/out/` — Verification output comparison

## Reproduction

Run:

```bash
cd report
./reproduce.sh
