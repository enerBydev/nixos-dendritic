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
      network-manager
      tailscale
      desktop-cosmic
      audio-pipewire
      firefox
      printing
      openssh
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
    networking.firewall.allowedTCPPorts = [ 22 ];

    home-manager.users.${userName}.imports = with config.flake.modules.homeManager; [
      gui-apps
      dev-design-apps
      dev-cli
    ];

    environment.systemPackages = [
      (import ../_lib/mk-ssh-welcome.nix {
        inherit pkgs;
        hostName = "enerbydev";
        profile = "Dev Lab / Daily Hybrid";
        role = "I+D, diseño, programación, arquitectura e ingeniería IT";
        network = "LAN / VPN Tailscale";
        greeting = "Bienvenido a tu laboratorio de desarrollo";
      })
    ];
  };
in
{
  flake.modules.nixos."host-${hostName}" = hostModule;
  dendritic.hosts.${hostName} = hostModule;
}
