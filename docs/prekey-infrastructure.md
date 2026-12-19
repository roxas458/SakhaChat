# Experimental prekey infrastructure

Database schema and internal atomic claim helper only. Consumed rows remain as tombstones to prevent reuse. Signature binds key ID and public key. No public upload or claim endpoint is enabled: authenticated enrollment, quotas, protocol interoperability and client private-key lifecycle must be reviewed first. This is not a Signal protocol implementation. QR scanning, trust pinning, change alerts and automatic replenishment are pending. Android/iOS compilation and PostgreSQL concurrency tests are not yet verified.
