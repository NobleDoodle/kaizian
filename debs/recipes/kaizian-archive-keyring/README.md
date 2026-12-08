# kaizian-archive-keyring

Installs the archive's public key as `/usr/share/keyrings/kaizian-archive-keyring.gpg`.

`kaizian-archive-keyring.asc` is that public key:

- Primary key `7B1B DB53 D28E 4394 8F46  F923 1937 E44C E882 582F`, which only certifies. It does
  not expire.
- A signing subkey for the repository, valid until December 2028. Renew it before then
  and ship the new export here well ahead of the date, or `apt` will reject the archive.

The private key is never in this repository. The build stops if the file holds a private key, or any
primary key other than `KAIZIAN_KEY_FPR` in `debs/versions.env`.

To rotate, export the old and the new key together, list both fingerprints, raise
`KEYRING_UPSTREAM`, and drop the old key after an overlap.

`KAIZIAN_TEST_KEY=1 debs/build.sh keyring` checks the packaging with a throwaway key. It writes to
`out/debs-testkey/`, apart from the real packages.
