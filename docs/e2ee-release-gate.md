# E2EE release gate

1. Select and pin a maintained protocol implementation after license review. No library selected yet.
2. Implement native Android and iOS adapters and secure transactional session stores.
3. Run upstream interoperability vectors, concurrent prekey claims, replay and out-of-order tests.
4. Verify device enrollment and identity changes, then enable ciphertext-only messaging with explicit conversation mode.
5. Independently review before claiming E2EE.

This increment integrates explicit contact fingerprint confirmation and change warnings on directory refresh. It does not authenticate the server directory, deliver push key-change notifications, or implement Double Ratchet. The native method channel fails closed when absent. Existing chats are unchanged and are not E2EE. No native build or interoperability test was run.
