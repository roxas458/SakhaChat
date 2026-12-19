# Application runtime

Login now delegates session ownership, client creation and persistence to SessionRuntime. Chats delegates socket lifecycle to RealtimeRuntime, with explicit reconnection and isolated socket manager. Typed chat summary and repository are introduced but not yet used by chat UI. Existing login and chat screens retain their local presentation state. User/message models, event bus, E2EE and WebRTC remain pending. No measured memory improvement or verified Flutter test result. No APK/IPA build.
