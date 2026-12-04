# Goal

**Pillar 1: outcome and scope**

## Who and what

A customer's checkout timed out and they click "Try again". They must not be charged a second time.

## Done means

- Every test in `tests/Checkout.AcceptanceTests` passes.
- `dotnet build` produces no new warnings.
- The change is a reviewable diff in `src/Checkout`, together with a short note in `loop/state/progress.md`.

## In scope

- `src/Checkout/CheckoutService.cs`

## Out of scope (leave it alone)

- `FakePaymentProvider`. It stands in for the real provider, and you can't change the real provider.
- Refunds, emails and order storage.
- Any test in `tests/Checkout.AcceptanceTests`. The tests are the evidence, not the work.
