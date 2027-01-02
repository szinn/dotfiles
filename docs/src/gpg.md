# GPG

- The master key lives only in 1Password. It is used to rotate subkeys and to revoke the key.
- Machines get the subkeys only: one to sign, one classical and one Kyber to encrypt.
- Git and jj sign with the SSH key, not with GPG.
- There is no authentication subkey. Its main use is SSH logins through `gpg-agent`, and SSH here uses `~/.ssh/id_ed25519`. One can be added later with the master key, without changing the fingerprint.
- Kyber needs GnuPG 2.5 or later at both ends. Others use the classical subkey.

Commands below are for fish.

## Files

- `home/.chezmoidata/gpg.yaml`: fingerprint, 1Password ID of the subkeys, rotation date
- `home/.gpg/contacts.sops.yaml`: other people's keys, encrypted with sops
- `home/private_dot_gnupg`: GnuPG configuration
- `scripts/gpg-new-key.sh`: creates a key and saves it to 1Password
- `scripts/gpg-rotate-key.sh`: extends or replaces the subkeys, keeping the master key

## New machine

`chezmoi apply` installs everything. If `~/.gnupg` was emptied on a machine that already ran the scripts, stop the old GnuPG daemons and force the scripts to run again:

```shell
gpgconf --kill all
for s in 02-install-gpg-keys 03-install-gpg-contacts
    chezmoi state delete --bucket=entryState --key=$HOME/.chezmoiscripts/$s.sh
end
chezmoi apply
```

## Contacts

Edit the list with `sops home/.gpg/contacts.sops.yaml`, then commit and apply.

```yaml
contacts:
  - name: Alice
    fingerprint: '<full fingerprint>'
    trusted: true
  - name: Bob
    fingerprint: '<full fingerprint>'
    trusted: false
    key: | # optional
      -----BEGIN PGP PUBLIC KEY BLOCK-----
```

- Set `trusted: true` only after checking the fingerprint with its owner. Otherwise gpg warns before encrypting.
- Without `key`, the key comes from keys.openpgp.org. Add `key` for Kyber keys, and for keys published there without a verified email.
- Removing an entry leaves the key on each machine. Delete it with `gpg --delete-keys <fingerprint>`.

## Rotation

The master key and fingerprint stay the same. Do this about a month before the subkeys expire (`gpg -K` shows the date). It needs the key's passphrase and access to 1Password.

1. Run the script. It loads the master key from 1Password into a temporary keyring, extends the subkeys to 2 years from today, checks the result, updates "GPG Master Key" and the subkeys item, and changes `rotated` in `gpg.yaml`.

   ```shell
   cd ~/.local/share/chezmoi
   scripts/gpg-rotate-key.sh
   ```

2. Install the result here with `chezmoi apply`, and check the new date with `gpg -K`.
3. Publish the key (below), so other people see the new date. No email check is needed this time.
4. Commit and push `home/.chezmoidata/gpg.yaml`, then run `chezmoi update` on each other machine.
5. Send the Kyber key again to anyone who uses it.

If the script fails while saving, it prints where the new exports are. Save them to the two 1Password items by hand, then delete that directory.

### Replacing the subkeys

Extending is enough unless a machine or its subkeys may be compromised. To create new subkeys, run `scripts/gpg-rotate-key.sh --new` instead, then follow the same steps. The old subkeys stay, so older messages can still be read.

- If a subkey was compromised, also revoke it: load "GPG Master Key" into a temporary keyring, and use `gpg --edit-key` with `key <number>` and `revkey`.
- With GnuPG 2.5.24, `--new` works once. A third Kyber subkey exceeds gpg's secure memory, and the script stops without changing 1Password.

## Publishing

keys.openpgp.org is reported to reject GnuPG's Kyber subkeys, so leave them out there:

```shell
gpg --export-filter 'drop-subkey=key_algo = 8' --export <fingerprint> | curl -T - https://keys.openpgp.org
```

The first time, open the link it prints to verify the email address. For Kyber, send people the output of `gpg --armor --export <fingerprint>`.

## Revocation

Get "GPG Master Key Revocation" from 1Password, remove the colon before `-----BEGIN`, import it with `gpg --import`, and publish.
