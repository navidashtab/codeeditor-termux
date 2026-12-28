#!/data/data/com.termux/files/usr/bin/bash
set -euo pipefail
if [[ -z ${PREFIX:-} || ! -x $PREFIX/bin/pkg ]]; then
  printf '%s\n' 'Run this installer in native Termux (not in proot).' >&2
  exit 1
fi
"$PREFIX/bin/pkg" install openssh tmux
umask 077
state="$HOME/.config/codeeditor-termux-key"
mkdir -p "$state" "$HOME/.local/bin"
chmod 700 "$state"
if [[ ! -s "$state/host_ecdsa" ]]; then
  ssh-keygen -q -t ecdsa -b 256 -N '' -f "$state/host_ecdsa"
fi
if [[ ! -s "$state/client_ecdsa" ]]; then
  ssh-keygen -q -m PEM -t ecdsa -b 256 -N '' -f "$state/client_ecdsa"
fi
ssh-keygen -y -f "$state/client_ecdsa" > "$state/authorized_keys"
cat > "$state/sshd_config" <<EOF
Port 18223
ListenAddress 127.0.0.1
HostKey "$state/host_ecdsa"
PidFile "$state/sshd.pid"
PasswordAuthentication no
KbdInteractiveAuthentication no
PubkeyAuthentication yes
AuthorizedKeysFile "$state/authorized_keys"
AuthenticationMethods publickey
PermitEmptyPasswords no
AllowUsers $(whoami)
AllowTcpForwarding no
AllowStreamLocalForwarding no
AllowAgentForwarding no
GatewayPorts no
X11Forwarding no
PermitTunnel no
PermitUserEnvironment no
MaxAuthTries 3
ForceCommand tmux new-session -A -s codeeditor
EOF
cat > "$HOME/.local/bin/codeeditor-termux" <<'EOF'
#!/data/data/com.termux/files/usr/bin/bash
set -euo pipefail
state="$HOME/.config/codeeditor-termux-key"
active(){
  [[ -s "$state/sshd.pid" ]] || return 1
  read -r pid < "$state/sshd.pid"
  [[ $pid =~ ^[1-9][0-9]*$ && -r /proc/$pid/cmdline ]] || return 1
  tr '\0' ' ' < "/proc/$pid/cmdline" | grep -F -- "$state/sshd_config" >/dev/null
}
case ${1:-} in
  start)
    if ! active; then
      "$PREFIX/bin/sshd" -t -f "$state/sshd_config"
      "$PREFIX/bin/sshd" -f "$state/sshd_config"
    fi
    pin=$(ssh-keygen -E sha256 -lf "$state/host_ecdsa.pub" | awk '{print $2}')
    key=$(base64 < "$state/client_ecdsa" | tr -d '\n\r')
    am start --user current -f 0x24000000 -n com.navid.ceditor/.MainActivity \
      -a com.navid.ceditor.PAIR_TERMUX --es user "$(whoami)" --es pin "$pin" --es key "$key"
    printf '%s\n' 'Server: 127.0.0.1:18223. Open the Termux tab in Code Editor.'
    ;;
  stop)
    if active; then kill "$pid"; fi
    printf '%s\n' 'Stopped accepting new connections. Existing clients and tmux are not killed.'
    ;;
  *) printf '%s\n' 'Usage: codeeditor-termux start|stop'; exit 2 ;;
esac
EOF
chmod 700 "$HOME/.local/bin/codeeditor-termux"
printf '\n%s\n' 'Next: ~/.local/bin/codeeditor-termux start'
