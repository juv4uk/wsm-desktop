# Hardware report freshness

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

> **Status:** the FPC UI model has a freshness gate driven by the host-provided
> ReportFresh flag. A complete session/topology verifier is not part of the
> current FPC installer preview.

## Current behavior

ui/src/vy_install.pas does not read clocks, boot IDs, topology or report bytes.
It accepts normalized TInstallerEvidence and blocks downstream steps when
ReportPresent=false or ReportFresh=false. The hardware-report owner, not the
UI model, must perform recollection.

A green UI freshness gate is therefore a host assertion, not an independent
cryptographic proof from the FPC module. The current gate must not be described
as a complete freshness verifier.

## Future verifier contract

A separate verifier must compare exact report bytes with the plan-bound digest,
boot-session digest, monotonic age, architecture, kernel release, boot mode and
canonical device-inventory digest. Missing evidence must produce unverifiable,
not fresh.

Freshness is not target-disk identity. Immediately before any future
destructive operation, the target must be independently re-identified with a
read-only query, matched against the user's explicit choice and confirmed
separately.

Related: [FPC installer UI](INSTALLER-UI.md),
[hardware profile evidence](HARDWARE-PROFILE-EVIDENCE.md).