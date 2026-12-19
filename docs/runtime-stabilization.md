# Runtime stabilization increment

Added typed user/group/message models, feature repositories, a lightweight broadcast event bus and app connection state. Chat list now consumes ChatRepository and typed ChatSummary while converting to legacy screen DTO at navigation boundary. Other repositories are foundations and not yet wired to all screens. MessageRepository assumes the current v2 response envelope and requires integration tests against live PostgreSQL. Flutter analyze/test not executed; no memory profiling. No APK/IPA build.
