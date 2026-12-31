{ config, ... }:
let
  hostName = "enerbyserver";
  inherit (config.dendritic) lanInterface lanSubnet;
  hostModule = { pkgs, lib, ... }: {
    imports = [
      ../_hardware/enerbyserver.nix
    ]
    ++ (with config.flake.modules.nixos; [
      base
      filesystem-btrfs
      power-hibernation
      tailscale
      openssh
      hardening-common
      server-monitoring
      server-nas
      server-cache
      server-ci
      server-secrets
      user-enerby
    ]);

    time.timeZone = "UTC";

    # Cero puertos a internet: sólo tailscale0 (trusted por el aspecto tailscale)
    # y la interfaz LAN configurada en `dendritic.lanInterface` (placeholder
    # "lan0" hasta fijar el nombre real de la NIC al provisionar).
    # Cada aspecto de servicio abre sus propios puertos en esa interfaz; aquí
    # sólo SSH.
    networking = {
      inherit hostName;
      useDHCP = true;
      firewall = {
        enable = true;
        allowedTCPPorts = [ ];
        allowedUDPPorts = [ ];
        logRefusedConnections = true;
        interfaces.${lanInterface}.allowedTCPPorts = [ 22 ];
      };
    };

    warnings =
      lib.optional (lanInterface == "lan0")
        "enerbyserver: dendritic.lanInterface usa el placeholder lógico \"lan0\", que no crea ni renombra ninguna interfaz de red. Fija el nombre real de la NIC (p. ej. \"enp1s0\") en modules/hosts/enerbyserver.nix al provisionar; hasta entonces las reglas de firewall LAN no serán efectivas."
      ++
        lib.optional (lanSubnet == "192.168.1.0/24")
          "enerbyserver: dendritic.lanSubnet usa el placeholder \"192.168.1.0/24\". Ajusta la subred LAN real (CIDR) en modules/hosts/enerbyserver.nix al provisionar; se usa como clave del export NFS de /srv/nas.";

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
