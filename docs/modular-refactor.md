# 1.7 modular refactor

Server composition root injects shared dependencies into auth, accounts, legacy messaging, groups, media and realtime modules. Advanced messaging and moderation remain existing modules. Flutter part files separate screens while preserving library-private symbols; independent feature libraries are a later migration. Existing routes and socket names retained; group listing missing await corrected. No E2EE or calls implemented. No APK/IPA build. Runtime tests required.
