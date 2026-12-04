# Permissions

**Pillar 6: bounded authority and recovery**

| Action | Allowed? |
| --- | --- |
| Read any file in the repo | Yes |
| Edit `src/**` | Yes |
| Run `dotnet build` and `dotnet test` | Yes |
| Write `loop/state/progress.md` and `loop/state/BLOCKED.md` | Yes |
| Edit `tests/Checkout.AcceptanceTests/**` or `loop/*.md` | **No.** The harness rejects the attempt and restores the files |
| Add packages or call the network | No |
| `git commit`, `git push`, merge, deploy | No. A human does these after reviewing the diff |

## Recovery

Every change the loop makes is a working-tree change on top of a known commit. To undo all of it, run `git checkout -- . ; git clean -fd src`. The loop never does anything this can't undo. Irreversible steps (push, merge, deploy) happen after the loop, and only with a human's approval.
