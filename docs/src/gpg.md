# GPG

- The master key lives only in 1Password. It is used to rotate subkeys and to revoke the key.
- Machines get the subkeys only: one to sign, one classical and one Kyber to encrypt.
- Git and jj sign with the SSH key, not with GPG.
- Kyber needs GnuPG 2.5 or later at both ends. Others use the classical subkey.

Commands below are for fish.

## Files

- `home/.chezmoidata/gpg.yaml`: fingerprint, 1Password ID of the subkeys, rotation date
- `home/.gpg/contacts.sops.yaml`: other people's keys, encrypted with sops
- `home/private_dot_gnupg`: GnuPG configuration
- `scripts/gpg-new-key.sh`: creates a key and saves it to 1Password

## New machine

`chezmoi apply` installs everything. If `~/.gnupg` was emptied on a machine that already ran the scripts, force them to run again:

```shell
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

Extend the subkeys before they expire, every 2 years.

```shell
set FPR <fingerprint>
set -x GNUPGHOME (mktemp -d)
echo "pinentry-program "(command -v pinentry-mac; or command -v pinentry-curses) > $GNUPGHOME/gpg-agent.conf
op document get "GPG Master Key" | gpg --import
gpg --quick-set-expire $FPR 2y '*'
gpg --armor --export-secret-keys $FPR | op document edit "GPG Master Key" -
gpg --armor --export-secret-subkeys $FPR | op document edit "GPG Subkeys" -
```

To replace a subkey instead, use `gpg --quick-add-key`, creating the Kyber one last because gpg encrypts to the newest.

Publish (below), then clean up:

```shell
gpgconf --kill all
rm -rf $GNUPGHOME
set -e GNUPGHOME
```

Finally, change `rotated` in `gpg.yaml`, commit, and apply on each machine.

## Publishing

keys.openpgp.org is reported to reject GnuPG's Kyber subkeys, so leave them out there:

```shell
gpg --export-filter 'drop-subkey=key_algo = 8' --export $FPR | curl -T - https://keys.openpgp.org
```

Open the link it prints to verify the email address. For Kyber, send people the output of `gpg --armor --export $FPR`.

## Revocation

Get "GPG Master Key Revocation" from 1Password, remove the colon before `-----BEGIN`, import it with `gpg --import`, and publish.
