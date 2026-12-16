# Code readability

Apply *The Art of Readable Code* by Dustin Boswell and Trevor Foucher to every change, including tests. Aim to minimize the time another developer needs to understand the code correctly.

- Choose names that convey intent, scope and units. Distinguish advertised services from discovered capabilities, and requested speed from measured speed.
- Give each function one clear job. Keep related steps together and separate policy, platform access and presentation.
- Prefer direct control flow. Use early returns for exceptional cases and name complex conditions when that makes their meaning clearer.
- Keep mutable state local to its owner. Make asynchronous lifetimes, cancellation and cleanup easy to trace.
- Use consistent layout and idiomatic Dart. Remove unnecessary code and avoid abstractions that only move complexity around.
- Explain assumptions, constraints and surprising decisions in comments. Keep comments and documentation current.
- Write tests around observable behavior. Make setup, action and expected result easy to identify.

Before finishing, reread the diff from a new contributor's perspective. Check ambiguous names, hidden side effects, nesting and stale comments. For Dart changes, run the formatting, analysis and test checks in [the toolchain guide](docs/toolchain.md).
