# Open a root shell on a lab host. If root does not yet accept key auth, log in
# as `service`, `su` to root (prompts for the root password), and append a
# public key to root's authorized_keys.
# Globals:
#   LAB_SSH_PUBKEY: Public key file to authorize. Defaults to the SSH agent's keys.
# Arguments:
#   Host name.
# Returns:
#   2 for a usage error, 1 if key setup fails, otherwise the SSH status.
lab() {
  emulate -L zsh
  if (($# != 1)) || [[ -z $1 || $1 == -* ]]; then
    print -u2 "usage: lab <host>"
    return 2
  fi
  local host="$1" pubkey label root_script
  local -a keys labels

  if ssh -o BatchMode=yes -o ConnectTimeout=10 "root@$host" true 2> /dev/null; then
    ssh "root@$host"
    return
  fi

  if [[ -n ${LAB_SSH_PUBKEY:-} ]]; then
    if [[ ! -r $LAB_SSH_PUBKEY ]]; then
      print -u2 "lab: cannot read LAB_SSH_PUBKEY ($LAB_SSH_PUBKEY)"
      return 1
    fi
    keys=("${(@f)$(< "$LAB_SSH_PUBKEY")}")
  else
    keys=("${(@f)$(ssh-add -L 2> /dev/null)}")
  fi
  keys=("${(@M)keys:#(ssh-|ecdsa-|sk-)*}")
  if ((${#keys} == 0)); then
    print -u2 "lab: no SSH public key found; unlock the Bitwarden SSH agent or set LAB_SSH_PUBKEY"
    return 1
  elif ((${#keys} == 1)); then
    pubkey="${keys[1]}"
  else
    for pubkey in "${keys[@]}"; do
      labels+=("${pubkey[(w)1]} ${pubkey[(w)3,-1]}")
    done
    pubkey=""
    local PS3="Key to authorize for root@$host: "
    select label in "${labels[@]}"; do
      [[ -n $label ]] && {
        pubkey="${keys[REPLY]}"
        break
      }
    done
    [[ -n $pubkey ]] || return 1
  fi

  root_script='set -e
f=/root/.ssh/authorized_keys
umask 077
mkdir -p /root/.ssh
chmod 700 /root/.ssh
touch "$f"
chmod 600 "$f"
if [ -s "$f" ] && [ -n "$(tail -c 1 "$f")" ]; then echo >> "$f"; fi
if grep -qxF -- "$key" "$f"; then
  echo "lab: key already authorized for root"
else
  printf "%s\n" "$key" >> "$f"
  echo "lab: key authorized for root"
fi'
  root_script="key=${(qq)pubkey}"$'\n'"$root_script"

  print -u2 "lab: setting up root key auth on $host via service (enter the root password)"
  ssh -t "service@$host" "su -c ${(qq)root_script}" || {
    print -u2 "lab: key setup on $host failed"
    return 1
  }
  # Give OpenSSH the selected public key to match against agent identities.
  ssh -o IdentitiesOnly=yes -i =(print -r -- "$pubkey") "root@$host"
}
