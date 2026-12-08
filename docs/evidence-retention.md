# Evidence retention

Minder keeps durable receipts, not build scratch.

The requirements traceability ledger owns the claim and its boundary. A receipt under `docs/evidence/` preserves the smallest primary output needed to inspect that claim after the raw test directory is gone.

## Retention rules

- `DerivedData` is reproducible build scratch. It is never durable evidence.
- A passing `.xcresult` is reduced to its `xcresulttool` summary after the result, counts, device, runtime, and source claim are checked.
- The git source reference comes from the contemporaneous traceability entry because an `.xcresult` does not embed the repository commit. Receipts label that provenance instead of presenting it as bundle-derived fact.
- An unresolved failure may retain only the diagnostics needed to reproduce or decide the issue. Once resolved, the durable receipt records the outcome and the raw bundle becomes disposable.
- Physical-device receipts record the signed app identity, source commit, device/runtime, operation performed, and observation boundary. Installation is not launch, workflow acceptance, TestFlight availability, or human acceptance.
- Raw confirmation text, Calendar content, email, provider data, credentials, and personal activity data do not belong in test receipts.
- A cleanup captures `df` before and after. `du` inventories candidate files but is not the recovery claim.

## Capture an accepted test result

Run the repository helper while the result bundle still exists:

```sh
tools/capture-xcresult-receipt.sh E-FOCUSED-34 f179dce /path/to/MinderUITests.xcresult
```

Then verify the generated JSON against the result bundle, link the receipt from `requirements-traceability.md`, commit it, and only then remove the raw bundle and its DerivedData.

## Cleanup gate

Delete Minder scratch only when all of these are true:

1. no matching `xcodebuild`, `MinderTests`, or `MinderUITests` process is active;
2. every governing traceability claim points to a committed receipt or explicitly says the raw artifact was not retained;
3. unresolved failures have retained only the attachments they still need;
4. the exact candidate paths are enumerated before deletion; and
5. the cleanup reports the `df` delta rather than a sum of apparent directory sizes.
