#!/usr/bin/env bash
# Rotate my GPG subkeys, keeping the same master key. See docs/src/gpg.md.
#   gpg-rotate-key.sh         keep the current subkeys and extend them to 2 years from now
#   gpg-rotate-key.sh --new   add new subkeys, valid for 2 years; old ones stay for decryption
# Works in a temporary keyring and leaves ~/.gnupg alone.
set -euo pipefail

mode="${1:-extend}"
[[ "${mode}" == "extend" || "${mode}" == "--new" ]] || { echo "usage: $0 [--new]" >&2; exit 2; }

DATA="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/home/.chezmoidata/gpg.yaml"
VAULT="Private"
MASTER="GPG Master Key"
PINENTRY="${PINENTRY:-$(command -v pinentry-mac || command -v pinentry-curses)}"
GPG_TTY=$(tty || true)
export GPG_TTY

setting() { awk -F'"' -v key="$1:" '$1 ~ "^ *" key " *$" { print $2 }' "${DATA}"; }
fingerprint=$(setting fingerprint)
subkeys_id=$(setting subkeysDocument)
[[ -n "${fingerprint}" && -n "${subkeys_id}" ]] || { echo "No key details in ${DATA}" >&2; exit 1; }

work=$(mktemp -d)
cleanup() {
  GNUPGHOME="${work}/new" gpgconf --kill all || true
  GNUPGHOME="${work}/check" gpgconf --kill all || true
  if [[ -n "${saving}" ]]; then
    echo "Saving to 1Password failed. The new exports are in ${work}: save them by hand, then delete it." >&2
  else
    rm -rf "${work}"
  fi
}
saving=""
trap cleanup EXIT

mkdir -m 700 "${work}/new" "${work}/check"
echo "pinentry-program ${PINENTRY}" >"${work}/new/gpg-agent.conf"

secret_kinds() { # one line per key: record type, key ID, "#" if the secret part is missing
  gpg --batch --with-colons --list-secret-keys "${fingerprint}" | awk -F: '$1 == "sec" || $1 == "ssb" { print $1, $5, ($15 == "#" ? "#" : "+") }'
}

# gpg (2.5.24) skips the secret half of subkeys that follow a Kyber one on import,
# so write one copy of the master key's packets per subkey.
export_split() { # export command, file
  local parts="${work}/parts" head=() part first=1
  mkdir "${parts}"
  if ! gpg "$1" "${fingerprint}" >"${parts}/all"; then
    # Seen with three Kyber subkeys, which exceed gpg's secure memory
    echo "gpg could not export every subkey; 1Password is unchanged" >&2
    exit 1
  fi
  (cd "${parts}" && gpgsplit all && rm all)
  for part in "${parts}"/*; do
    if [[ "${part}" == *.secret_subkey ]]; then
      first=""
      cat "${head[@]}"
    fi
    if [[ -n "${first}" ]]; then head+=("${part}"); else cat "${part}"; fi
  done | gpg --enarmor | sed -e 's/PGP ARMORED FILE/PGP PRIVATE KEY BLOCK/' -e '/^Comment:/d' >"$2"
  rm -rf "${parts}"
}

replace() { # item, file: replace the item's content and check what was stored
  # shellcheck disable=SC2002 # op rejects a redirected file
  cat "$2" | op document edit "$1" - --vault "${VAULT}" >/dev/null
  op document get "$1" --vault "${VAULT}" | cmp - "$2"
}

export GNUPGHOME="${work}/new"
echo "Loading the master key from 1Password"
op document get "${MASTER}" --vault "${VAULT}" >"${work}/original.asc"
gpg --batch --quiet --import "${work}/original.asc"
[[ "$(secret_kinds | head -1)" == "sec "*" +" ]] || { echo "\"${MASTER}\" does not hold the master key" >&2; exit 1; }

if [[ "${mode}" == "extend" ]]; then
  echo "Extending the current subkeys"
  gpg --quiet --quick-set-expire "${fingerprint}" 2y '*'
else
  echo "Creating new subkeys. Use the same passphrase as before."
  gpg --quiet --quick-add-key "${fingerprint}" ed25519 sign 2y
  gpg --quiet --quick-add-key "${fingerprint}" cv25519 encr 2y
  sleep 2 # gpg encrypts to the newest subkey, so Kyber must be created last
  gpg --quiet --quick-add-key "${fingerprint}" ky768_cv25519 encr 2y
fi

echo "Checking the result before changing 1Password"
export_split --export-secret-keys "${work}/master.asc"
export_split --export-secret-subkeys "${work}/subkeys.asc"
all=$(secret_kinds)
check() { # file, expected keys
  gpgconf --kill all
  rm -rf "${work}/check"
  mkdir -m 700 "${work}/check"
  gpg --batch --quiet --import "$1"
  [[ "$(secret_kinds)" == "$2" ]] || { echo "$(basename "$1") is incomplete; 1Password is unchanged" >&2; exit 1; }
}
export GNUPGHOME="${work}/check"
check "${work}/master.asc" "${all}"
check "${work}/subkeys.asc" "$(sed '1s/+$/#/' <<<"${all}")"

echo "Saving to 1Password"
saving=1
replace "${MASTER}" "${work}/master.asc"
replace "${subkeys_id}" "${work}/subkeys.asc"
saving=""

sed "s/^\( *rotated: \).*/\1\"$(date +%F)\"/" "${DATA}" >"${work}/gpg.yaml"
cat "${work}/gpg.yaml" >"${DATA}"

gpg --batch --list-keys "${fingerprint}"
cat <<EOF
Rotated. Next:

1. Install on this machine:
     chezmoi apply
2. Publish:
     gpg --export-filter 'drop-subkey=key_algo = 8' --export ${fingerprint} | curl -T - https://keys.openpgp.org
3. Commit and push home/.chezmoidata/gpg.yaml, then run on each other machine:
     chezmoi update
4. Send the Kyber key to anyone who uses it:
     gpg --armor --export ${fingerprint}
EOF
