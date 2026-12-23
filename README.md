# SakhaChat

SakhaChat is an open-source cross-platform messenger with Sakha and Russian interfaces, real-time private and group conversations, media sharing and native Flutter clients.

**Development release 1.7.0-dev.7 — Modular server architecture.** Built with Flutter, Dart, Node.js, Express, Socket.IO and PostgreSQL, with a legacy SQLite server. MIT licensed. Android experimental builds via GitHub Actions; iOS and desktop remain development targets.

## Local development

Requires Node.js 22.5+ and PostgreSQL for the default server.

```sh
npm install
npm run check
npm test
```

Set `DATABASE_URL` in the environment, run `npm run db:init`, then `npm start`. Open http://localhost:3000. Use `PORT` to configure the listening port.

For legacy SQLite development, use `npm run start:sqlite` with `DATABASE_PATH`.
Back up the SQLite database before migration. Never commit databases or credentials.

## Features

Private and group chats, profiles, photos, voice messages, saved messages and live typing.
The web app now includes a manifest and network-only service worker. Installability depends on browser support and HTTPS. Offline messaging is not implemented. Android/iOS native packages are not built yet.

## Security

Development software, not audited for production. Use HTTPS, persistent database storage, backups, rate limits and access controls before public deployment. Messages are stored on the server, not end-to-end encrypted. Do not send sensitive information. New passwords require at least eight characters (maximum 72 UTF-8 bytes).

## Advanced messaging API

See [API reference](docs/messaging-api.md) for private/group messages, replies, forwarding, reactions, pins, receipts, search and pagination. Flutter sources are in `client/flutter/`. The old web client remains available. Flutter now includes profile and group management, native media controls, optional secure session persistence, encrypted opt-in text history, responsive Material 3 UI, redesigned message bubbles and selectable color palettes. Back up the database before upgrading.

## Roadmap

- Account protection, session expiry, rate limiting, blocking/reporting, invitation controls.
- Message pagination, edit/delete, delivery/read state and multi-device synchronization.
- Accessible localization, attachment storage, push notifications.
- Android and iOS clients, desktop packaging, automated integration tests.
- Evaluate established end-to-end encryption protocols and independent security review.

## License

MIT for project-owned code; third-party dependencies retain their respective licenses.
