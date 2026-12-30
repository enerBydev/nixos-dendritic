{ config, ... }:
let
  hostName = "enerbywork";
  inherit (config.dendritic) userName;
  hostModule = { pkgs, ... }: {
    imports = [
      ../_hardware/enerbywork.nix
    ]
    ++ (with config.flake.modules.nixos; [
      base
      network-manager
      tailscale
      desktop-cosmic
      audio-pipewire
      printing
      openssh
      work-browser
      thunderbird
      hardening-workstation
      secrets-sops
      work-secrets
      user-enerby
    ]);

    networking.hostName = hostName;
    # Firewall cerrado: sin puertos abiertos a LAN/WAN; SSH sólo por tailscale0
    # (trustedInterfaces lo aporta el aspecto tailscale).

    home-manager.users.${userName}.imports = with config.flake.modules.homeManager; [
      gui-apps
      work-apps
    ];

    environment.systemPackages = [
      (import ../_lib/mk-ssh-welcome.nix {
        inherit pkgs;
        hostName = "enerbywork";
        profile = "Workstation de Producción / Cliente";
        role = "Trabajo y productividad IT, código corporativo/de clientes";
        network = "LAN / VPN estricta (SSH sólo por Tailscale)";
        greeting = "Entorno de trabajo — uso profesional";
      })
    ];
  };
in
{
  flake.modules.nixos."host-${hostName}" = hostModule;
  dendritic.hosts.${hostName} = hostModule;
}
