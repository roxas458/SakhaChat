# Messaging API v2

All endpoints require Authorization: Bearer <token>. Conversation path:
`/api/v2/chats/{direct|group}/{target}/messages`. Target is the other user's ID (your own ID for saved messages) or group ID.

- GET: optional limit (1–100, default 40), before (message ID), q (literal substring), pinned=1. Returns messages in ascending ID order plus hasMore.
- POST: text, optional photo/voice data URLs, voiceDuration, replyTo (same conversation ID), or forward: {kind,target,id} (source conversation accessible to sender). Returns 201.
- PATCH /{id}: {text}, author only.
- DELETE /{id}: author only, blanks content and leaves a tombstone; does not revoke copies already received or forwarded.
- PUT /{id}/reaction: {emoji} (👍 ❤️ 😂 🔥 😮 😢 🎉 👎 or null).
- PUT /{id}/pin: {pinned: boolean}, group creator or either direct participant.
- PUT /{id}/receipt: {read: boolean}, recipient only. Acknowledges delivery to client; read=true explicitly acknowledges display. Author sees receipts, not other recipients.
- Socket.IO message_sync: {kind,target,id,event}, sent to authorized participants and their devices. Clients should reload the affected conversation on reconnect and events. This is invalidation, not an offline durable event log.

Server-side permissions apply to every operation. No E2EE; no guarantee of erasure from backups. SQLite LIKE/lower case folding is limited for non-ASCII; exact Yakut substring works. Existing legacy API remains, but advanced actions are not all exposed in the web interface.
