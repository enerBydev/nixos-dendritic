{
  pkgs,
  hostName,
  role,
  profile,
  network,
  greeting ? "Sesión SSH iniciada",
}:
pkgs.writeShellApplication {
  name = "ssh-welcome";
  runtimeInputs = [
    pkgs.coreutils
    pkgs.procps
  ];
  text = ''
    if [ -z "''${SSH_CONNECTION:-}" ]; then
      exit 0
    fi

    read -r client_ip _client_port _server_ip _server_port <<< "$SSH_CONNECTION"
    user="''${USER:-$(id -un)}"
    time_str="$(date '+%Y-%m-%d %H:%M:%S %Z')"
    uptime_str="$(uptime -p 2>/dev/null || uptime)"
    load_str="$(cut -d' ' -f1-3 /proc/loadavg)"

    if [ -t 1 ]; then
      c_title=$'\033[1;36m'
      c_key=$'\033[0;34m'
      c_reset=$'\033[0m'
    else
      c_title=""
      c_key=""
      c_reset=""
    fi

    printf '\n%s┌──────────────────────────────────────────────────────────────┐%s\n' "$c_title" "$c_reset"
    printf '%s│%s  %-58s %s│%s\n' "$c_title" "$c_reset" "${greeting} — ${hostName}" "$c_title" "$c_reset"
    printf '%s└──────────────────────────────────────────────────────────────┘%s\n' "$c_title" "$c_reset"
    printf '  %sUsuario:%s  %s\n' "$c_key" "$c_reset" "$user"
    printf '  %sHost:%s     %s (%s)\n' "$c_key" "$c_reset" "${hostName}" "${profile}"
    printf '  %sRol:%s      %s\n' "$c_key" "$c_reset" "${role}"
    printf '  %sRed:%s      %s\n' "$c_key" "$c_reset" "${network}"
    printf '  %sOrigen:%s   %s\n' "$c_key" "$c_reset" "$client_ip"
    printf '  %sHora:%s     %s\n' "$c_key" "$c_reset" "$time_str"
    printf '  %sUptime:%s   %s\n' "$c_key" "$c_reset" "$uptime_str"
    printf '  %sCarga:%s    %s\n' "$c_key" "$c_reset" "$load_str"
    printf '  %sTip:%s      export SSH_WELCOME_SHOWN=1 evita repetirla; usa ssh-welcome para mostrarla de nuevo.\n\n' "$c_key" "$c_reset"
  '';
}
