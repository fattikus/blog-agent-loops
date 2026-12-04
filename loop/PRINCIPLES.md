# Principles

**Pillar 2: business principles and decision rights**

When goals conflict, these principles decide which one wins.

1. **Never charge a customer twice for one purchase.** This holds even when it makes payment confirmation slower or means asking the customer to wait.
2. **Never block a real purchase.** A customer who chooses to buy the same thing again must be able to.
3. **Tell the customer the truth, even if the screen is less smooth.** Don't show "Payment received" unless a charge exists.

## Decision rights

| Decision | Who decides |
| --- | --- |
| How to implement a rule in code | The agent |
| Which tests prove a rule | The rules owner (a human), via `RULES.md` |
| Anything `RULES.md` doesn't answer | **A human.** The agent stops and asks (see `STOP.md`) |
| Merging, deploying or touching real payments | A human, always |
