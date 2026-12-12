---
name: bead-lease
description: >
  Runs `bd heartbeat <ticket>` every few minutes while you work to hold the ticket's claim.
---

# Hold your ticket

Your claim expires while you work. Run this every few minutes:

```bash
bd heartbeat <ticket>
```

If you go quiet it lapses with no warning, and someone else can take your ticket.
