# Stop and escalation rules

**Pillar 8.** Every run ends in exactly one of three exits.

| Exit | When | Code |
| --- | --- | --- |
| **DONE** | The acceptance tests pass and the protected files are untouched. | `0` |
| **BLOCKED** | Intent, access or evidence is missing. The agent writes `loop/state/BLOCKED.md` stating the question and the options it can see. | `2` |
| **STOP** | The attempt cap is reached, or the same tests fail twice in a row. | `3` |

## Rules for the agent

- If `RULES.md` doesn't answer your question, you're **blocked**. Don't guess.
- If a rule seems wrong, you're **blocked**. Don't "fix" the test.
- Hitting the same failure again means you hand off. It doesn't mean you keep spending.
