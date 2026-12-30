{ config, ... }:
let
  hostName = "enerbyservice";
  hostModule = { pkgs, ... }: {
    imports = [
      ../_hardware/enerbyservice.nix
    ]
    ++ (with config.flake.modules.nixos; [
      base
      tailscale
      openssh
      edge-dokploy
      hardening-edge
      secrets-sops
      service-secrets
      user-enerby
    ]);

    networking.hostName = hostName;
    networking.useDHCP = true;
    time.timeZone = "UTC";

    environment.systemPackages = [
      (import ../_lib/mk-ssh-welcome.nix {
        inherit pkgs;
        hostName = "enerbyservice";
        profile = "VPS / Edge Público";
        role = "Productos, APIs y sitios web en producción (Dokploy + Traefik)";
        network = "IP pública — firewall 22/80/443 + Tailscale";
        greeting = "Acceso al edge público — sesión registrada";
      })
    ];
  };
in
{
  flake.modules.nixos."host-${hostName}" = hostModule;
  dendritic.hosts.${hostName} = hostModule;
}
