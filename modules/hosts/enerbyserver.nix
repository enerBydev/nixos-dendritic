{ config, ... }:
let
  hostName = "enerbyserver";
  hostModule = { pkgs, ... }: {
    imports = [
      ../_hardware/enerbyserver.nix
    ]
    ++ (with config.flake.modules.nixos; [
      base
      filesystem-btrfs
      power-hibernation
      tailscale
      openssh
      server-monitoring
      server-nas
      server-cache
      server-ci
      server-secrets
      user-enerby
    ]);

    time.timeZone = "UTC";

    # Cero puertos a internet: sólo tailscale0 (trusted por el aspecto tailscale)
    # y la interfaz LAN lógica "lan0" (ajustar al nombre real de la NIC).
    # Cada aspecto de servicio abre sus propios puertos en lan0; aquí sólo SSH.
    networking = {
      inherit hostName;
      useDHCP = true;
      firewall = {
        enable = true;
        allowedTCPPorts = [ ];
        allowedUDPPorts = [ ];
        logRefusedConnections = true;
        interfaces.lan0.allowedTCPPorts = [ 22 ];
      };
    };

    environment.systemPackages = [
      (import ../_lib/mk-ssh-welcome.nix {
        inherit pkgs;
        inherit hostName;
        profile = "Servidor Base Interno (Homelab / Infra)";
        role = "Monitoreo, NAS, caché binaria y CI local";
        network = "LAN / VPN Tailscale — sin puertos a internet";
        greeting = "Bienvenido al servidor interno";
      })
    ];
  };
in
{
  dendritic.hosts.${hostName} = hostModule;
}
