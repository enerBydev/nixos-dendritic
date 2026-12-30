{ config, ... }:
let
  hostName = "enerbyserver";
  hostModule = { pkgs, ... }: {
    imports = [
      ../_hardware/enerbyserver.nix
    ]
    ++ (with config.flake.modules.nixos; [
      base
      tailscale
      openssh
      server-monitoring
      server-nas
      server-cache
      server-ci
      secrets-sops
      server-secrets
      user-enerby
    ]);

    networking.hostName = hostName;
    networking.useDHCP = true;
    time.timeZone = "UTC";

    # Cero puertos a internet: sólo tailscale0 (trusted por el aspecto tailscale)
    # y la interfaz LAN lógica "lan0" (ajustar al nombre real de la NIC).
    networking.firewall = {
      allowedTCPPorts = [ ];
      allowedUDPPorts = [ ];
      interfaces.lan0.allowedTCPPorts = [
        22 # SSH por llave
        3000 # Forgejo
        3001 # Grafana
        5000 # Harmonia
        9090 # Prometheus
        139 # Samba
        445 # Samba
        111 # rpcbind/NFS
        2049 # NFS
        20048 # mountd
        32765 # statd
        32769 # lockd
      ];
      interfaces.lan0.allowedUDPPorts = [
        137 # NetBIOS
        138 # NetBIOS
        111
        2049
        20048
        32765
        32769
      ];
    };

    environment.systemPackages = [
      (import ../_lib/mk-ssh-welcome.nix {
        inherit pkgs;
        hostName = "enerbyserver";
        profile = "Servidor Base Interno (Homelab / Infra)";
        role = "Monitoreo, NAS, caché binaria y CI local";
        network = "LAN / VPN Tailscale — sin puertos a internet";
        greeting = "Bienvenido al servidor interno";
      })
    ];
  };
in
{
  flake.modules.nixos."host-${hostName}" = hostModule;
  dendritic.hosts.${hostName} = hostModule;
}
