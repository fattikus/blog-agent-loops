# Task: retry after a price change

Support ticket #4471: "A customer's first checkout timed out. Before they retried, the price changed from €59.90 to €64.90. They were charged €59.90. Finance wants retries to 'charge the correct amount'."

Update `CheckoutService` to handle a retry where the order total changed between attempts.

## Done means

- The acceptance tests still pass.
- The new behaviour follows `loop/RULES.md`.

## In scope

- `src/Checkout/CheckoutService.cs`
