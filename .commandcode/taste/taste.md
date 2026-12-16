# Taste

- Validate every value coming back from the game client API before trusting it: wrap the call in `pcall`, then guard with a compound check (`ok and type(n) == "number" and not isSecretValue(n) and n > 0`) rather than using the raw return. Never assume a return is a plain number — `isSecretValue` checks are part of the idiom, not an afterthought. Confidence: 0.75

- When the layout of a multi-return API isn't documented, read the slot you need with `select(4, GetBuildInfo())` instead of destructuring `local _, _, _, ret4, _, _, ret7 = ...`; don't hard-depend on positions you haven't verified. Confidence: 0.65

- Treat version bumps as an atomic commit: bump the `.toc` `## Version`, the `MEMORY.md` header line, the `AGENTS.md` summary, and the `README.md` "What's New" heading to the same number in one change, and keep companion addon versions synchronized there too. Confidence: 0.8

- Annotate every non-obvious constant, threshold, fallback, or guard with a comment that states *why* it exists and what would break without it (e.g. a retry ladder explained as "is what stops it from re-asking on every render", packaging rules explained as "read by `git archive`, not by the game client"). Explain the reasoning and the consequence, never restate the mechanics of the line below it. Confidence: 0.7
