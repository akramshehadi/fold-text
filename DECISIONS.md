# DECISIONS

Decisions made without the owner present, newest last.

1. **"Subsession for each phase" = forked subagents.** The brief asks for a subsession per phase and also forbids ending the turn. Separate app sessions only report back after the turn ends, so each phase's bulk work runs in forked or fresh subagents that return within this run. The main thread keeps the idea, the judgment calls and the verification.
2. **Build tooling.** XcodeGen generates the Xcode project from `project.yml` so the project file is reproducible from a clean checkout. The generated `.xcodeproj` is committed too.
