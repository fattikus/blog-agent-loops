# Domain rules

**Pillar 3: domain rules and examples**

## Vocabulary

- **Order:** one purchase. It has a stable `OrderId`, created before payment starts.
- **Attempt:** one call to `CheckoutService.CheckoutAsync` for an order. One order can have many attempts.
- **Charge:** money taken by the payment provider. The provider de-duplicates by `IdempotencyKey` and by nothing else.

## Rules

Each rule has a test in `tests/Checkout.AcceptanceTests`.

| ID | Rule | Example |
| --- | --- | --- |
| R1 | Retrying the same order must not create a second charge, even if the first attempt timed out after the provider charged. | `order-1001` times out and is retried. Result: 1 charge. |
| R2 | A **new** order is a new purchase, even with the same customer, cart and amount. It must be charged. | `order-1001` and `order-1002`, same customer, both €59.90. Result: 2 charges. |
| R3 | Retrying an order that is already paid returns the original charge instead of creating a new one. | Double-click on "Pay". Result: the same `ChargeId` and 1 charge. |

## The look-alike case

R1 and R2 look identical from the outside: same customer, same amount, same cart, seconds apart. They need opposite behaviour. **The `OrderId` tells them apart, not the payload.** Any fix that de-duplicates by customer, amount or time window breaks R2.

## Open questions

These are **not decided**. If your task touches one of them, stop and write `loop/state/BLOCKED.md`. Do not pick an answer yourself.

- **Q1:** The order total changes between attempts, for example after a price update or an expired coupon. Do we charge the original amount, charge the new amount, or refuse the retry?
- **Q2:** A customer retries after 24 hours. Is that still a retry?
