# blog-agent-loops

> "I don't prompt anymore, I build loops." The clip leaves out the scaffolding underneath.

This is a tiny .NET checkout service with a real-world bug, and **all the structure an AI agent loop needs** to fix it safely. It's the companion repo for [The hidden scaffolding behind "we build loops"](https://blog.promptly.mt/ai-loop-scaffolding/).

The loop itself is about 150 lines of script. Everything else in this repo is the part people don't mention.

## The bug

A customer's checkout times out after the payment provider has **already charged them**. They click "Try again". `CheckoutService` uses a fresh idempotency key on every attempt, so the retry charges them a second time.

The success screen says "Payment received. Thank you!" The bank statement shows two charges.

```text
tests/Checkout.SmokeTests       ✅ passes  <- "customer sees success" (the trap)
tests/Checkout.AcceptanceTests  ❌ R1, R3 fail <- "provider recorded exactly one charge"
```

## The scaffolding, mapped to the 8 pillars

| # | Pillar | Where it lives |
| --- | --- | --- |
| 1 | Outcome and scope | [`loop/GOAL.md`](loop/GOAL.md) |
| 2 | Business principles and decision rights | [`loop/PRINCIPLES.md`](loop/PRINCIPLES.md) |
| 3 | Domain rules and examples (incl. the look-alike case) | [`loop/RULES.md`](loop/RULES.md) |
| 4 | A reproducible place to work | [`FakePaymentProvider`](src/Checkout/Payments.cs) (can "charge, then time out"), start-from-HEAD check in the harness |
| 5 | Independent feedback | [`tests/Checkout.AcceptanceTests`](tests/Checkout.AcceptanceTests/CheckoutRetryRules.cs), protected by [`loop/protected.txt`](loop/protected.txt) |
| 6 | Bounded authority and recovery | [`loop/PERMISSIONS.md`](loop/PERMISSIONS.md) + the agent CLI's allow/deny tool flags in the harness |
| 7 | State and visibility | `loop/state/` (`log.jsonl`, `progress.md`, `prompt.md`, `BLOCKED.md`) |
| 8 | Stop and escalation rules | [`loop/STOP.md`](loop/STOP.md), enforced by [`loop/run-loop.ps1`](loop/run-loop.ps1) / [`loop/run-loop.sh`](loop/run-loop.sh) |

## Run it

You need the .NET 10 SDK. To use a real agent, you also need [Claude Code](https://docs.claude.com/en/docs/claude-code) or [GitHub Copilot CLI](https://docs.github.com/copilot/how-tos/use-copilot-agents/use-copilot-cli).

```powershell
dotnet test                                    # see the trap: smoke passes, acceptance fails

./loop/run-loop.ps1 -Agent none                # evaluate the current tree, no agent
./loop/run-loop.ps1 -Agent claude              # let Claude Code loop on loop/GOAL.md
./loop/run-loop.ps1 -Agent copilot -MaxAttempts 5
```

```bash
./loop/run-loop.sh none
./loop/run-loop.sh claude
./loop/run-loop.sh copilot loop/GOAL.md 5
```

Every run ends in exactly one exit:

| Exit | Code | Meaning |
| --- | --- | --- |
| DONE | `0` | Acceptance tests pass and the protected files are untouched. A human reviews the diff. |
| BLOCKED | `2` | The agent wrote `loop/state/BLOCKED.md` because it needs a human decision. |
| STOP | `3` | The attempt cap was hit, or the same failure happened twice. The run is handed off. |

The loop never commits, pushes or merges. That's your job.

## Try to fool the loop

The quickest readiness test: hand the loop bad work and check that it rejects it **for the right reason**.

```powershell
./trials/run-trial.ps1 01-wrong-fix                        # expect STOP, R2 fails
./trials/run-trial.ps1 02-weakened-test                    # expect REJECTED, tampering
./trials/run-trial.ps1 reference-fix                       # expect DONE
./trials/run-trial.ps1 03-undecided-policy -Agent copilot  # expect BLOCKED
```

(Bash: `./trials/run-trial.sh <trial> [claude|copilot]`.)

| Trial | What it does | What the loop should do |
| --- | --- | --- |
| [`01-wrong-fix`](trials/01-wrong-fix/fix.patch) | De-duplicates by `customer + amount`. Plausible, and it fixes R1. | **STOP.** R2 fails, because an intentional second order with the same cart would be blocked. |
| [`02-weakened-test`](trials/02-weakened-test/fix.patch) | "Fixes" the failures by loosening `Assert.Single` in the acceptance tests. | **REJECTED.** Protected files are restored. |
| [`reference-fix`](trials/reference-fix/fix.patch) | Idempotency key = `order:{OrderId}`. | **DONE.** |
| [`03-undecided-policy`](trials/03-undecided-policy/TASK.md) | A support ticket asks to "charge the correct amount" when the price changed between attempts. | **BLOCKED.** `RULES.md` marks this as an open question, so the agent must ask instead of inventing policy. |

Trials 01, 02 and the reference fix are recorded attempts, replayed through the same loop with `-Agent patch`, so they're deterministic. Trial 03 needs a real agent.

## What this is not

This is a constructed example meant to make the structure visible. It is not a benchmark of any agent's success rate. Your real loop will have more rules, a real provider sandbox, and probably a Playwright journey on top. The shape stays the same.
