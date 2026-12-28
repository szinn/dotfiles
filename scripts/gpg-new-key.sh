#!/usr/bin/env bash
# Create a new GPG master key with subkeys, and store it in 1Password.
# Works in a temporary keyring and leaves ~/.gnupg alone. See docs/src/gpg.md.
set -euo pipefail

NAME="${1:?usage: $0 NAME EMAIL}"
EMAIL="${2:?usage: $0 NAME EMAIL}"
VAULT="Private"
PINENTRY="${PINENTRY:-$(command -v pinentry-mac || command -v pinentry-curses)}"
GPG_TTY=$(tty || true)
export GPG_TTY

existing=$(op item list --categories Document --vault "${VAULT}" --format json |
  jq -r '.[].title | select(. == "GPG Master Key" or . == "GPG Master Key Revocation" or . == "GPG Subkeys")')
if [[ -n "${existing}" ]]; then
  echo "Already in the ${VAULT} vault. Rename or delete these first:" >&2
  echo "${existing}" >&2
  exit 1
fi

work=$(mktemp -d)
cleanup() {
  GNUPGHOME="${work}/new" gpgconf --kill all || true
  GNUPGHOME="${work}/check" gpgconf --kill all || true
  rm -rf "${work}"
}
trap cleanup EXIT

mkdir -m 700 "${work}/new" "${work}/check"
for home in new check; do
  echo "pinentry-program ${PINENTRY}" >"${work}/${home}/gpg-agent.conf"
done

save() { # title, file name; content on stdin, which op requires to be a pipe
  op document create - --title "$1" --file-name "$2" --vault "${VAULT}" --format json | jq -er '.uuid // .id'
}

secret_kinds() { # one line per key: record type, algorithm, "#" if the secret part is missing
  gpg --batch --with-colons --list-secret-keys "$1" | awk -F: '$1 == "sec" || $1 == "ssb" { print $1, $4, ($15 == "#" ? "#" : "+") }'
}

export GNUPGHOME="${work}/new"
echo "Creating the master key. Choose a strong passphrase."
gpg --quiet --quick-generate-key "${NAME} <${EMAIL}>" ed25519 cert never
fingerprint=$(gpg --batch --with-colons --list-keys "${EMAIL}" | awk -F: '$1 == "fpr" { print $10; exit }')

echo "Creating subkeys"
gpg --quiet --quick-add-key "${fingerprint}" ed25519 sign 2y
gpg --quiet --quick-add-key "${fingerprint}" cv25519 encr 2y
sleep 2 # gpg encrypts to the newest subkey, so Kyber must be created last
gpg --quiet --quick-add-key "${fingerprint}" ky768_cv25519 encr 2y

echo "Saving to 1Password"
master_id=$(gpg --armor --export-secret-keys "${fingerprint}" | save "GPG Master Key" master.asc)
# shellcheck disable=SC2002 # op rejects a redirected file
revoke_id=$(cat "${GNUPGHOME}/openpgp-revocs.d/${fingerprint}.rev" | save "GPG Master Key Revocation" revocation.asc)
subkeys_id=$(gpg --armor --export-secret-subkeys "${fingerprint}" | save "GPG Subkeys" subkeys.asc)

echo "Checking the saved copies"
all=$(secret_kinds "${fingerprint}")
export GNUPGHOME="${work}/check"
op document get "${revoke_id}" | cmp - "${work}/new/openpgp-revocs.d/${fingerprint}.rev"
op document get "${subkeys_id}" | gpg --batch --quiet --import
[[ "$(secret_kinds "${fingerprint}")" == "${all/sec 22 +/sec 22 #}" ]] || { echo "The subkeys copy is wrong" >&2; exit 1; }
gpgconf --kill all
rm -rf "${GNUPGHOME}"
mkdir -m 700 "${GNUPGHOME}"
echo "pinentry-program ${PINENTRY}" >"${GNUPGHOME}/gpg-agent.conf"
op document get "${master_id}" | gpg --batch --quiet --import
[[ "$(secret_kinds "${fingerprint}")" == "${all}" ]] || { echo "The master copy is wrong" >&2; exit 1; }

cat <<EOF

Saved and checked. Put this in home/.chezmoidata/gpg.yaml:

gpg:
  fingerprint: "${fingerprint}"
  subkeysDocument: "${subkeys_id}"
  rotated: "$(date +%F)"
EOF
