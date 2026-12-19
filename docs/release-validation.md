# Release validation

Previous CI backend failed during docker create: single-quoted health command was split at -U. Changed to double quotes. PostgreSQL schema initialization serialized with advisory lock; test files run sequentially. Added shutdown handling and typed parsing at conversation boundary preserving full message payload. Older pages deduplicated. Full offline catch-up, memory profiling and stable release still pending. No APK/IPA build.
