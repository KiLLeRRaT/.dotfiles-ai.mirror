# Why this skill exists

Created on 2026-06-02 while doing an IDOR audit of the **TIL.Orca** codebase (`~/source/TIL.Orca`).

## The repeating shape

TIL.Orca and the broader SAL/Sandfield/Orca family share a structural fingerprint that makes IDOR
a recurring risk:

- WebAPI controllers with route-parameter IDs (`{bookingID}`, `{ssoID}`, `{accountID}`) that are
  passed directly into data-access calls.
- Auth attributes (`[APIAuthorise]`, `[AuthorisedSession]`) that verify the caller *is* logged in
  or *has a role*, but do not extract or bind a user-identity claim for downstream ownership
  assertions.
- Request body models (e.g. `CVQuickEditRequest`) that carry `SsoId`/`AccountId` fields — the
  business-layer session is then constructed from these body fields rather than the validated
  token's claims, so any authenticated user can substitute another user's identity.
- A *correct* ownership-check pattern that does exist in some controllers: loading the resource
  then asserting `resource.AgencyID == _orcaSession.OrcaContextState.AgencyID`. The problem is
  this pattern is applied inconsistently.

## What the audit revealed

Four confirmed IDOR issues in TIL.Orca:

1. `Archive.WebApi / BookingController.GetBooking` — `[APIAuthorise]` proves session validity only;
   no ownership check after fetching the booking. Any authenticated user can enumerate any booking
   by ID.

2. `Crm.WebApi / CVBookingsController.GetBookings` — B2C JWT validated for signature/audience but
   `ssoID`/`accountID` come from URL params and are never compared to the token's `sub` claim.

3. `Crm.WebApi / CVBookingsController.QuickEdit` — `SsoId`/`AccountId` taken from request body,
   used to construct an `OrcaBLSession`, with no assertion they match the token's identity. Allows
   an authenticated attacker to mutate another user's booking.

4. `Crm.WebApi / CVBookingsController.BookingAction` — same body-supplied identity pattern as
   QuickEdit, applied to booking confirm/cancel operations.

## Why a skill is worth it

Without a skill, each audit means re-deriving the grep set, re-explaining the distinction between
authentication ("is logged in") and authorization ("owns this record"), and re-discussing the
specific Sandfield patterns (`OrcaContextState`, `CreateOrcaBLSession`, `B2CTokens.ValidateAndDecodeAsync`).

With the skill, the recipe is fixed:
- the correct greps are documented,
- the per-attribute classification table avoids re-reading each attribute implementation from scratch,
- the body-supplied-identity anti-pattern is explicitly called out, and
- the output format is consistent across projects, making before/after comparisons tractable.
