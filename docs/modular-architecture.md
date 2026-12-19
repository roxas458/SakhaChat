# Modular architecture

First migration: security server modules and Flutter security feature. Legacy imports re-export implementations for compatibility. No protocol behavior intentionally changed.

Target server modules: auth, accounts, messaging, groups, media, security, moderation, presence, calls, notifications. Infrastructure owns PostgreSQL, HTTP and Socket.IO adapters. Composition root injects dependencies. Modules must not import the composition root or access another module's private storage directly.

Target Flutter features: auth, chats, conversation, groups, profile, security, calls, settings. Shared core owns transport, storage and localization; shared UI owns theme and reusable widgets. Move features incrementally with tests and compatibility exports. Do not treat target directories as implemented modules. E2EE remains unavailable; no APK/IPA build.
