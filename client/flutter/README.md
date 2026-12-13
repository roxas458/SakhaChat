# SakhaChat Flutter client (experimental)
Native Flutter UI, not a WebView. Requires Flutter with Dart 3.5+.
```sh
flutter create --platforms=android,ios --org org.sakhachat --project-name sakhachat .
python3 tools/android_permission.py
flutter pub get
flutter analyze
flutter test
flutter run --dart-define=SAKHACHAT_URL=https://YOUR-SERVER
```
Use an HTTPS server in release mode. Session tokens are memory-only. Android and unsigned iOS packages are prepared by the manual validation workflow, not built or signed yet. iOS requires signing for installation.
Supported in source: login/registration, direct/group/saved conversations, text messaging, edit/delete, reply, forward to existing chats, reactions, pins, search, pagination, explicit read receipts, Socket.IO invalidation and polling. Russian and Sakha interface labels are preliminary and need native speaker review.
Limitations: media shown as labels only; media recording/playback, group creation, profile editing, persistent secure sessions, push, offline synchronization and E2EE are not implemented. Legacy web retains its existing functionality. The latest 100 loaded messages are refreshed; older cached pages may be stale until the conversation is reopened. No production security certification.
