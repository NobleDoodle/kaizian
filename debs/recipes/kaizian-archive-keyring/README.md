# kaizian-archive-keyring

Installs the archive's public key as `/usr/share/keyrings/kaizian-archive-keyring.gpg`.

The key does not exist yet, so a normal build skips this package. To add it:

1. Create the primary key on an offline machine, with a separate signing subkey for the
   repository. Only the public half ever comes here.
2. Save `gpg --armor --export <fingerprint>` as `kaizian-archive-keyring.asc` in this directory.
3. Set `KAIZIAN_KEY_FPR` in `debs/versions.env` to the full primary fingerprint. The build stops
   if the file holds any other key, or a private one.

To rotate, export the old and the new key together, list both fingerprints, raise
`KEYRING_UPSTREAM`, and drop the old key after an overlap.

`KAIZIAN_TEST_KEY=1 debs/build.sh keyring` checks the packaging with a throwaway key. It writes to
`out/debs-testkey/`, apart from the real packages.
