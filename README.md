# Post-quantum Swiss e-ID (PoC)

A fully local deployment of the Swiss *swiyu* e-ID ecosystem migrated to
post-quantum / hybrid cryptography:

- DIDs and credentials signed with composite **ML-DSA-65-ES256** 
- TLS 1.3 only, with the hybrid **X25519MLKEM768** key exchange.

## 1. Prerequisites

- **Tools on the host**: Docker with Docker Compose (the script calls them with
  `sudo`), `git`, `python3`, `psql` (PostgreSQL client), `curl`, `jq`, `openssl`.
- **Free ports** on the host: 80, 443, 2181, 4200, 5180, 5280, 5390, 5432, 5434, 5435,
  8080, 8081, 8083, 8180, 8190, 8200–8203, 8290, 8390, 9021, 9092. Stop any other stack
  that uses them first.
- **Name resolution**: the hostnames below must point to the machine running the stack. Add to `/etc/hosts`:

  ```
  10.192.124.23 identifier-reg.pqeid.g-roch.ch
  10.192.124.23 status-reg.pqeid.g-roch.ch
  10.192.124.23 issuer.pqeid.g-roch.ch
  10.192.124.23 verifier.pqeid.g-roch.ch
  10.192.124.23 wallet.pqeid.g-roch.ch
  ```

## 2. Deploy

```bash
bash scripts/disaster-recovery.sh
```

It builds and starts every service, seeds the business partner, generates and publishes
fresh DIDs for the issuer and the verifier.

The first run takes a while (everything is built from source).

## 3. End-to-end test

1. Issue a credential:

   ```bash
   bash scripts/issue-credential.sh   # prints a swiyu://?credential_offer=... deeplink
   ```

   Open `https://wallet.pqeid.g-roch.ch` and paste the deeplink to receive the credential.

2. Verify it:

   ```bash
   bash scripts/verify-credential.sh  # prints a swiyu-verify://... deeplink
   ```

   Paste the deeplink in the wallet, present the credential, then press Enter in the
   terminal. A `SUCCESS` state in the final output means the whole chain works.
