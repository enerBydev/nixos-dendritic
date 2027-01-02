{ config, ... }:
let
  hostName = "enerbydev";
  inherit (config.dendritic) userName;
  hostModule = { pkgs, ... }: {
    imports = [
      ../_hardware/enerbydev.nix
    ]
    ++ (with config.flake.modules.nixos; [
      base
      filesystem-btrfs
      power-hibernation
      network-manager
      tailscale
      desktop-cosmic
      audio-pipewire
      firefox
      printing
      openssh
      hardening-common
      firewall-ssh-lan
      dev-rust
      dev-node
      dev-dotnet
      dev-java
      dev-python
      dev-c
      dev-infra
      dev-infra-packages
      dev-databases
      dev-architecture
      user-enerby
    ]);

    networking.hostName = hostName;

    # Perfil dev (LAN doméstica/VPN): abre sólo UDP 41641 de Tailscale para
    # conexiones directas entrantes; el resto de hosts mantienen el default
    # cerrado (ver modules/aspects/tailscale.nix).
    services.tailscale.openFirewall = true;

    home-manager.users.${userName}.imports = with config.flake.modules.homeManager; [
      gui-apps
      dev-design-apps
      dev-cli
      dev-github
    ];

    environment.systemPackages = [
      (import ../_lib/mk-ssh-welcome.nix {
        inherit pkgs;
        inherit hostName;
        profile = "Dev Lab / Daily Hybrid";
        role = "I+D, diseño, programación, arquitectura e ingeniería IT";
        network = "LAN / VPN Tailscale";
        greeting = "Bienvenido a tu laboratorio de desarrollo";
      })
    ];
  };
in
{
  dendritic.hosts.${hostName} = hostModule;
}
