{ config, ... }:
# Baseline de hardening: fail2ban, AppArmor, auditd, sysctl y endurecimiento SSH.
# Importa el aspecto `openssh` porque configura `services.openssh.settings`;
# los hosts que usan este aspecto no necesitan importar `openssh` aparte.
{
  flake.modules.nixos.hardening-common = { pkgs, ... }: {
    imports = [ config.flake.modules.nixos.openssh ];

    services.fail2ban.enable = true;

    security.apparmor = {
      enable = true;
      packages = [ pkgs.apparmor-profiles ];
    };

    security.auditd.enable = true;

    services.openssh.settings = {
      MaxAuthTries = 3;
      LoginGraceTime = 30;
      ClientAliveInterval = 300;
      ClientAliveCountMax = 2;
    };

    boot.kernel.sysctl = {
      "kernel.kptr_restrict" = 2;
      "kernel.dmesg_restrict" = 1;
      "kernel.unprivileged_bpf_disabled" = 1;
      "kernel.yama.ptrace_scope" = 1;
      "kernel.randomize_va_space" = 2;
      "fs.protected_hardlinks" = 1;
      "fs.protected_symlinks" = 1;
      "fs.suid_dumpable" = 0;
      "net.ipv4.tcp_syncookies" = 1;
      "net.ipv4.conf.all.rp_filter" = 1;
      "net.ipv4.conf.default.rp_filter" = 1;
      "net.ipv4.conf.all.accept_redirects" = 0;
      "net.ipv4.conf.default.accept_redirects" = 0;
      "net.ipv4.conf.all.send_redirects" = 0;
      "net.ipv4.conf.all.accept_source_route" = 0;
      "net.ipv4.conf.all.log_martians" = 1;
      "net.ipv6.conf.all.accept_redirects" = 0;
      "net.ipv6.conf.all.accept_source_route" = 0;
    };
  };
}
